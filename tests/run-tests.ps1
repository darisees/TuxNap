# Tests without extra modules. wsl.exe is replaced, so nothing on this computer is stopped.
$ErrorActionPreference = 'Stop'
$env:TUXNAP_HOME = Join-Path ([IO.Path]::GetTempPath()) "tuxnap-test-$PID"
$module = Import-Module (Join-Path $PSScriptRoot '..\src\TuxNap.psm1') -Force -PassThru -DisableNameChecking
$script:failed = 0; $script:passed = 0

function Test([string] $Name, [scriptblock] $Body) {
    Remove-Item $env:TUXNAP_HOME -Recurse -Force -ErrorAction SilentlyContinue
    Reset-FakeWsl
    try { & $Body; $script:passed++; Write-Host "ok    $Name" }
    catch { $script:failed++; Write-Host "FAIL  $Name`n      $_" -ForegroundColor Red }
}
function Equal($Expected, $Actual) {
    if ("$Expected" -ne "$Actual") { throw "expected '$Expected', got '$Actual'" }
}

# The fake keeps the state of WSL and records every command.
function Reset-FakeWsl {
    $global:Fake = @{ calls = @(); running = @('Ubuntu'); containers = @('aaa', 'bbb'); connected = @(); stopCode = 0; shutdownCode = 0; startCode = 0; installed = $true; notices = @(); dockerUser = ''; dockerd = 0; autoRemove = 'false'; existing = $null; discord = @(); discordError = ''; sent = 0 }
}
& $module {
    function script:Invoke-Wsl([string[]] $Arguments) {
        $text = $Arguments -join ' '
        $global:Fake.calls += $text
        $code = 0; $lines = @()
        if ($text -like '--list*') { if ($global:Fake.running) { $lines = $global:Fake.running } else { $code = 1 } }
        elseif ($text -eq '--shutdown') { $code = $global:Fake.shutdownCode; if ($code -eq 0) { $global:Fake.running = @() } }
        elseif ($text -like '*pgrep*') { $code = $global:Fake.dockerd }
        # Docker that only answers root, or nobody at all.
        elseif ($text -like '*docker*' -and $global:Fake.dockerUser -and $text -notlike "*-u $($global:Fake.dockerUser) *") { $code = 1 }
        elseif ($text -like '*docker inspect*') { $lines = $global:Fake.containers | ForEach-Object { "$($global:Fake.autoRemove) /$_" } }
        elseif ($text -like '*docker ps --all*') { $lines = if ($null -ne $global:Fake.existing) { $global:Fake.existing } else { $global:Fake.containers } }
        elseif ($text -like '*docker ps*') { $lines = $global:Fake.containers }
        elseif ($text -like '*docker stop*') { $code = $global:Fake.stopCode }
        elseif ($text -like '*docker start*') { $code = $global:Fake.startCode }
        elseif ($text -like '*/bin/sh*') { $global:Fake.running = @('Ubuntu') }
        [pscustomobject]@{ code = $code; lines = @($lines) }
    }
    function script:Get-WslConnection { $global:Fake.connected }
    function script:Test-WslInstalled { $global:Fake.installed }
    function script:Invoke-RestMethod($Uri, $Method, $ContentType, $Body, $TimeoutSec) {
        if ($global:Fake.discordError) { throw $global:Fake.discordError }
        $global:Fake.discord += "$Uri $([Text.Encoding]::UTF8.GetString($Body))"
    }
    function script:Send-TuxNapNotice([string] $Title, [string] $Text, [switch] $LocalOnly) { if (-not $LocalOnly) { $global:Fake.sent++ }; $global:Fake.notices += "$Title. $Text" }
    function script:Get-WslProcess { if ($global:Fake.running) { [pscustomobject]@{ WorkingSet64 = 1GB } } }
    function script:Start-Sleep { }
    function script:Write-Host { }
}

$catalog = Get-TuxNapCatalog
$game = [pscustomobject]@{ kind = 'game'; name = 'Portal'; process = 'portal.exe' }
function Proc($Name, $Path) { [pscustomobject]@{ Name = $Name; ExecutablePath = $Path } }
function Active { $c = Get-TuxNapConfig; $c.mode = 'active'; $c }
function Called($Pattern) { @($global:Fake.calls | Where-Object { $_ -like $Pattern }).Count }
$t = [datetime]'2026-01-01 20:00'

Test 'a program in a game folder counts as a game' {
    Equal 'portal' (Find-Trigger @(Proc 'portal.exe' 'D:\Steam\steamapps\common\Portal\portal.exe') @('d:\steam\steamapps\common\') @() (Get-TuxNapConfig) $catalog).name
}
Test 'helpers in a game folder do not count' {
    foreach ($n in 'wallpaper64.exe', 'UnityCrashHandler64.exe', 'EasyAntiCheat_Setup.exe', 'steamwebhelper.exe') {
        Equal '' (Find-Trigger @(Proc $n "D:\Games\X\$n") @('D:\Games\') @($n) (Get-TuxNapConfig) $catalog).name
    }
}
Test 'tools that Steam puts next to games do not count' {
    Equal '' (Find-Trigger @(Proc 'winrtutil64.exe' 'D:\Steam\steamapps\common\wallpaper_engine\bin\winrtutil64.exe') @('D:\Steam\steamapps\common\') @() (Get-TuxNapConfig) $catalog).name
}
Test 'a folder with a similar name does not count' {
    Equal '' (Find-Trigger @(Proc 'a.exe' 'D:\GamesTools\a.exe') @('D:\Games\') @() (Get-TuxNapConfig) $catalog).name
}
Test 'a game with a hidden path is found by file name' {
    Equal 'cs2' (Find-Trigger @(Proc 'cs2.exe' $null) @('D:\Games\') @('cs2.exe') (Get-TuxNapConfig) $catalog).name
}
Test 'a game outside the folders is found by its known name' {
    Equal 'Roblox' (Find-Trigger @(Proc 'RobloxPlayerBeta.exe' 'C:\Users\x\AppData\a.exe') @() @() (Get-TuxNapConfig) $catalog).name
}
Test 'a heavy app counts only after the user chose it' {
    $c = Get-TuxNapConfig
    Equal '' (Find-Trigger @(Proc 'Fusion360.exe' 'C:\f\Fusion360.exe') @() @() $c $catalog).name
    $c.apps = @([pscustomobject]@{ name = 'Autodesk Fusion'; processes = @('Fusion360.exe') })
    Save-TuxNapConfig $c
    Equal 'app' (Find-Trigger @(Proc 'Fusion360.exe' 'C:\f\Fusion360.exe') @() @() (Get-TuxNapConfig) $catalog).kind
}
Test 'the scan finds installed heavy apps and nothing else' {
    $found = Find-HeavyApp @('Autodesk Fusion', 'MATLAB R2026a', 'Brave', 'Discord', 'AMD Adaptive SoC and FPGA Tools Vivado Design Suite 2026.1', 'Unity Hub') $catalog
    Equal 'Autodesk Fusion,MATLAB,AMD Vivado' ($found.name -join ',')
}
Test 'a choice accepts numbers, and "all" only where it is offered' {
    Equal '1,3' ((ConvertFrom-Choice '1, 3,3,9,x' 4) -join ',')
    Equal '1,2,3,4' ((ConvertFrom-Choice ' All ' 4 -All) -join ',')
    Equal 0 @(ConvertFrom-Choice 'all' 4).Length
    Equal 0 @(ConvertFrom-Choice '' 4 -All).Length
}
Test 'Steam libraries are read from the Steam file' {
    Equal 'D:\SteamLibrary\steamapps\common' (ConvertFrom-SteamLibrary "`"0`" { `"path`"  `"D:\\SteamLibrary`" }")
}
Test 'a Steam library on a drive that is gone does not hide the others' {
    Equal 'Q:\Gone\steamapps\common,D:\Lib\steamapps\common' (@(ConvertFrom-SteamLibrary '"path" "Q:\\Gone" "path" "D:\\Lib"') -join ',')
    $c = Get-TuxNapConfig; $c.gameFolders = @('Q:\Gone', $env:TEMP); Equal 'True' (@(Get-GameFolder $c) -contains ($env:TEMP.TrimEnd('\') + '\'))
}
Test 'the memory limit is read from .wslconfig, comments are ignored' {
    Equal '4GB' (Get-WslSetting "[wsl2]`r`n# memory=8GB`r`nmemory = 4GB # half`r`n" 'memory')
}
Test 'connections are named after the program that opened them' {
    $list = foreach ($x in @(1, 0, 'WindowsTerminal.exe'), @(2, 1, 'wsl.exe'), @(3, 2, 'wsl.exe'), @(4, 0, 'Code.exe'), @(5, 4, 'wsl.exe'), @(6, 99, 'ubuntu.exe'), @(7, 1, 'notepad.exe')) {
        [pscustomobject]@{ ProcessId = $x[0]; ParentProcessId = $x[1]; Name = $x[2] }
    }
    Equal 'Code,ubuntu,WindowsTerminal' ((Get-ConnectionOwner $list) -join ',')
    Equal '' (Get-ConnectionOwner @($list[0], $list[6]))
}
Test 'a new installation only simulates' {
    Equal 'simulate' (Get-TuxNapConfig).mode
    Step-Watcher (New-Watcher) $game (Get-TuxNapConfig) $t
    Equal 0 (Called '--shutdown'); Equal 0 (Called '*docker stop*')
}
Test 'nap: containers stop before WSL does' {
    $w = New-Watcher; Step-Watcher $w $game (Active) $t
    Equal 'True' $w.napping
    Equal '-d Ubuntu --exec docker stop aaa bbb' $global:Fake.calls[-2]; Equal '--shutdown' $global:Fake.calls[-1]
}
Test 'wake: only after the waiting time, with the same containers' {
    $w = New-Watcher; Step-Watcher $w $game (Active) $t
    Step-Watcher $w $null (Active) $t.AddMinutes(4); Equal 'True' $w.napping
    Step-Watcher $w $game (Active) $t.AddMinutes(4.5)
    Step-Watcher $w $null (Active) $t.AddMinutes(9); Equal 'True' $w.napping
    Step-Watcher $w $null (Active) $t.AddMinutes(9.6); Equal 'False' $w.napping
    Equal 1 (Called '*docker start aaa bbb'); Equal '' (Get-NapState)
}
Test 'WSL that was already off stays off' {
    $global:Fake.running = @(); $w = New-Watcher
    Step-Watcher $w $game (Active) $t; Step-Watcher $w $null (Active) $t.AddMinutes(10)
    Equal 'False' $w.napping; Equal 0 (Called '*/bin/sh*')
}
Test 'an open terminal keeps WSL on until it is closed' {
    $global:Fake.connected = @('WindowsTerminal'); $w = New-Watcher
    Step-Watcher $w $game (Active) $t; Equal 0 (Called '--shutdown'); Equal 0 (Called '*docker stop*')
    $global:Fake.connected = @(); Step-Watcher $w $game (Active) $t.AddMinutes(1); Equal 1 (Called '--shutdown')
}
Test 'Docker Desktop is left alone' {
    $global:Fake.running = @('Ubuntu', 'docker-desktop')
    Step-Watcher (New-Watcher) $game (Active) $t; Equal 0 (Called '--shutdown'); Equal 0 (Called '*docker stop*')
}
Test 'containers that do not stop keep WSL on, without a loop' {
    $global:Fake.stopCode = 1; $w = New-Watcher
    Step-Watcher $w $game (Active) $t; Step-Watcher $w $game (Active) $t.AddMinutes(1)
    Equal 0 (Called '--shutdown'); Equal 1 (Called '*docker stop*'); Equal 1 (Called '*docker start*'); Equal '' (Get-NapState)
}
Test 'a failed shutdown starts the containers again' {
    $global:Fake.shutdownCode = 1; $w = New-Watcher; Step-Watcher $w $game (Active) $t
    Equal 'False' $w.napping; Equal 1 (Called '*docker start*'); Equal '' (Get-NapState)
}
Test 'a nap survives a restart of TuxNap' {
    Step-Watcher (New-Watcher) $game (Active) $t
    $w = New-Watcher; Equal 'True' $w.napping
    Step-Watcher $w $null (Active) (Get-Date).AddMinutes(6); Equal 'False' $w.napping; Equal 1 (Called '*docker start*')
}
Test 'WSL without Docker naps and wakes too' {
    $global:Fake.containers = @(); $w = New-Watcher; Step-Watcher $w $game (Active) $t
    Equal 'True' $w.napping; Equal 0 (Called '*docker stop*')
    Step-Watcher $w $null (Active) $t.AddMinutes(6); Equal 'False' $w.napping; Equal 1 (Called '*/bin/sh*'); Equal 0 (Called '*docker start*')
}
Test 'containers that do not start are tried again later' {
    $global:Fake.startCode = 1; $w = New-Watcher; Step-Watcher $w $game (Active) $t
    Step-Watcher $w $null (Active) $t.AddMinutes(6); Equal 'True' $w.napping
    $global:Fake.startCode = 0; Step-Watcher $w $null (Active) $t.AddMinutes(12); Equal 'False' $w.napping
}
Test 'after three failed wake-ups TuxNap stops trying, and later naps work' {
    $global:Fake.startCode = 1; $w = New-Watcher; Step-Watcher $w $game (Active) $t
    6, 12 | ForEach-Object { Step-Watcher $w $null (Active) $t.AddMinutes($_); Equal 'True' $w.napping }
    Step-Watcher $w $null (Active) $t.AddMinutes(18); Equal 'False' $w.napping; Equal '' (Get-NapState)
    Step-Watcher $w $game (Active) $t.AddMinutes(30); Equal 'True' $w.napping
}
Test 'a container that was removed during the nap is skipped' {
    $w = New-Watcher; Step-Watcher $w $game (Active) $t
    $global:Fake.existing = @('bbb', 'ccc'); Step-Watcher $w $null (Active) $t.AddMinutes(6)
    Equal 'False' $w.napping; Equal 1 (Called '*docker start bbb')
}
Test 'containers that Docker would delete keep WSL on' {
    $global:Fake.autoRemove = 'true'; $w = New-Watcher
    0..3 | ForEach-Object { Step-Watcher $w $game (Active) $t.AddMinutes($_) }
    Equal 0 (Called '*docker stop*'); Equal 0 (Called '--shutdown'); Equal 1 $global:Fake.notices.Count
}
Test 'Docker that only answers root is stopped and started as root' {
    $global:Fake.dockerUser = 'root'; $w = New-Watcher; Step-Watcher $w $game (Active) $t
    Equal 1 (Called '-d Ubuntu -u root --exec docker stop aaa bbb'); Step-Watcher $w $null (Active) $t.AddMinutes(6)
    Equal 1 (Called '-d Ubuntu -u root --exec docker start aaa bbb'); Equal 'False' $w.napping
}
Test 'Docker that answers nobody keeps WSL on' {
    $global:Fake.dockerUser = 'nobody'; $w = New-Watcher; Step-Watcher $w $game (Active) $t
    Equal 0 (Called '--shutdown'); Equal 'False' $w.napping
}
Test 'containers that stay down after a failed nap are tried again, not forgotten' {
    $global:Fake.shutdownCode = 1; $global:Fake.startCode = 1; $w = New-Watcher; Step-Watcher $w $game (Active) $t
    Equal 'True' $w.napping; $global:Fake.startCode = 0
    Step-Watcher $w $null (Active) $t.AddMinutes(6); Equal 'False' $w.napping; Equal '' (Get-NapState)
}
Test 'an error halfway through a nap starts the containers again' {
    $global:Fake.connected = $null; $w = New-Watcher
    & $module { $script:RealPlan = ${function:Get-NapPlan}; function script:Get-NapPlan { [pscustomobject]@{ action = 'nap'; reason = ''; distros = @('Ubuntu') } }
        function script:Get-WslConnection { throw 'Windows did not answer' } }
    try { Step-Watcher $w $game (Active) $t }
    finally { & $module { Set-Item function:script:Get-NapPlan $script:RealPlan; function script:Get-WslConnection { $global:Fake.connected } } }
    Equal 1 (Called '*docker stop*'); Equal 0 (Called '--shutdown'); Equal 1 (Called '*docker start aaa bbb'); Equal 'False' $w.napping
}
Test 'after "tuxnap wake" WSL stays on until the game is closed' {
    $w = New-Watcher; Step-Watcher $w $game (Active) $t; Equal 'True' (Stop-Nap)
    Step-Watcher $w $game (Active) $t.AddMinutes(1); Equal 1 (Called '--shutdown'); Equal 'False' $w.napping
    Step-Watcher $w $null (Active) $t.AddMinutes(7); Step-Watcher $w $game (Active) $t.AddMinutes(8); Equal 2 (Called '--list*')
}
Test 'a nap you ask for lasts until you wake it, also when a game comes and goes' {
    Equal '' (Start-ManualNap); Equal '' "$($global:Fake.running)"; Equal 'True' (Get-NapState).manual
    $w = [pscustomobject]@{ napping = $false; lastSeen = $t; handled = $null; wakeFailures = 0 }
    Step-Watcher $w $null (Active) $t.AddHours(1); Step-Watcher $w $game (Active) $t.AddHours(2); Step-Watcher $w $null (Active) $t.AddHours(9)
    Equal 0 (Called '*docker start*'); Equal 1 (Called '--shutdown')
    Equal 'WSL is already napping' (Start-ManualNap)
    Equal '' (Stop-NapNow); Equal 1 (Called '*docker start aaa bbb'); Equal 'WSL is not napping' (Stop-NapNow)
    # A game that starts right after that makes WSL nap again.
    Step-Watcher $w $null (Active) $t.AddHours(9.1); Step-Watcher $w $game (Active) $t.AddHours(9.2); Equal 2 (Called '--shutdown')
}
Test 'opening WSL during a nap you asked for brings the containers back' {
    $null = Start-ManualNap; $w = [pscustomobject]@{ napping = $false; lastSeen = $t; handled = $null; wakeFailures = 0 }
    Step-Watcher $w $null (Active) $t; $global:Fake.running = @('Ubuntu')
    Step-Watcher $w $game (Active) $t.AddMinutes(1); Equal 0 (Called '*docker start*')
    Step-Watcher $w $null (Active) $t.AddMinutes(2); Equal 1 (Called '*docker start aaa bbb'); Equal '' (Get-NapState)
}
Test 'a nap you asked for ends like any other after you sign in again' {
    $null = Start-ManualNap; $w = New-Watcher; Equal 'False' (Get-NapState).manual
    Step-Watcher $w $null (Active) (Get-Date).AddMinutes(6); Equal 1 (Called '*docker start aaa bbb')
}
Test 'a nap you ask for is refused for the same reasons as any other' {
    $global:Fake.connected = @('Code'); Equal 'True' ((Start-ManualNap) -match 'in use by: Code')
    $global:Fake.connected = @(); $global:Fake.autoRemove = 'true'; Equal 'True' ((Start-ManualNap) -match '--rm')
    $global:Fake.autoRemove = 'false'; $global:Fake.stopCode = 1; Equal 'True' ((Start-ManualNap) -match 'stays on')
    Equal 0 (Called '--shutdown'); Equal '' (Get-NapState)
    $global:Fake.running = @(); Equal 'WSL is not running' (Start-ManualNap)
}
Test 'a long waiting time does not keep TuxNap from trying again after a problem' {
    $c = Active; $c.wakeAfterMinutes = 1440; $w = New-Watcher
    Step-Watcher $w $game $c $t; Equal 'True' (Stop-Nap); Step-Watcher $w $game $c $t.AddMinutes(1); Equal 'False' $w.napping
    Step-Watcher $w $null $c $t.AddMinutes(7); Step-Watcher $w $game $c $t.AddMinutes(8); Equal 'True' $w.napping
    Step-Watcher $w $null $c $t.AddMinutes(1400); Equal 'True' $w.napping
    Step-Watcher $w $null $c $t.AddMinutes(1449); Equal 'False' $w.napping
}
Test 'damaged settings are put aside, and TuxNap only simulates then' {
    Save-TuxNapConfig (Active); $file = Join-Path $env:TUXNAP_HOME 'config.json'
    [IO.File]::WriteAllText($file, '{ "mode": "act'); Equal 'simulate' (Get-TuxNapConfig).mode; Equal 'True' (Test-Path "$file.broken")
    [IO.File]::WriteAllText((Join-Path $env:TUXNAP_HOME 'nap.json'), ''); Equal '' (Get-NapState); Equal 'True' (Test-Path (Join-Path $env:TUXNAP_HOME 'nap.json.broken'))
}
Test 'settings that are read while another part writes them are never missing' {
    Save-TuxNapConfig (Active)
    $writer = [powershell]::Create()
    [void]$writer.AddScript('param($module) Import-Module $module -DisableNameChecking; foreach ($i in 1..150) { Set-TuxNapSetting wakeAfterMinutes $i }').AddArgument((Join-Path (Split-Path $PSScriptRoot -Parent) 'src\TuxNap.psm1'))
    $run = $writer.BeginInvoke(); $wrong = 0; $reads = 0
    while (-not $run.IsCompleted) { $reads++; if ((Get-TuxNapConfig).mode -ne 'active') { $wrong++ } }
    $writer.EndInvoke($run); $writer.Dispose()
    Equal 0 $wrong; Equal 'True' ($reads -gt 20); Equal 150 (Get-TuxNapConfig).wakeAfterMinutes
}
Test 'only one part of TuxNap works on WSL at a time' {
    $other = [powershell]::Create().AddScript({ $m = New-Object Threading.Mutex($false, 'Local\TuxNapWork'); [void]$m.WaitOne(); [Threading.Thread]::Sleep(1500); $m.ReleaseMutex() })
    $running = $other.BeginInvoke(); [Threading.Thread]::Sleep(500)
    Equal '' (Enter-WslWork); $mine = Enter-WslWork 10; Equal 'True' ($null -ne $mine); Exit-WslWork $mine
    $null = $other.EndInvoke($running); $other.Dispose()
}

Test 'a damaged list of containers does not stop TuxNap' {
    New-Item -ItemType Directory $env:TUXNAP_HOME -Force | Out-Null
    Set-Content (Join-Path $env:TUXNAP_HOME 'nap.json') '{ "since'
    Equal 'False' (New-Watcher).napping; Equal 'True' (Test-Path (Join-Path $env:TUXNAP_HOME 'nap.json.broken'))
}
Test 'an ignored program never counts, and a game with Crash in its name does' {
    $c = Get-TuxNapConfig; $c.ignore = @('tool.exe')
    Equal '' (Find-Trigger @(Proc 'Tool.exe' 'D:\Games\tool.exe') @('D:\Games\') @() $c $catalog).name
    Equal 'CrashBandicoot' (Find-Trigger @(Proc 'CrashBandicoot.exe' 'D:\Games\CrashBandicoot.exe') @('D:\Games\') @() $c $catalog).name
}
Test 'programs of Store distros count as open terminals' {
    $list = foreach ($x in @(1, 'ubuntu2204.exe', ''), @(2, 'alpine.exe', 'C:\Program Files\WindowsApps\Some.Alpine_1.0_x64__abc\alpine.exe'), @(3, 'other.exe', 'C:\x\other.exe')) {
        [pscustomobject]@{ ProcessId = $x[0]; ParentProcessId = 0; Name = $x[1]; ExecutablePath = $x[2] }
    }
    Equal 'alpine,ubuntu2204' ((Get-ConnectionOwner $list @('\WindowsApps\Some.Alpine_')) -join ',')
}
Test 'Discord gets a message only when it is set up, and the address is not stored as text' {
    $url = 'https://discord.com/api/webhooks/123/abc-DEF_4'
    Equal '' (Send-DiscordMessage 'a' 'b'); Equal 0 $global:Fake.discord.Count
    $c = Get-TuxNapConfig; $c.discord = Protect-Text $url; Save-TuxNapConfig $c
    Equal 'False' ((Get-Content (Join-Path $env:TUXNAP_HOME 'config.json') -Raw) -match 'abc-DEF_4')
    Equal '' (Send-DiscordMessage 'WSL is napping' 'Portal has its memory now.'); Equal 1 $global:Fake.discord.Count
    Equal 'True' ($global:Fake.discord[0].StartsWith("$url {") -and $global:Fake.discord[0] -match 'WSL is napping')
    $global:Fake.discordError = 'no network'; Equal 'no network' (Send-DiscordMessage 'a' 'b')
}
Test 'a simulation sends nothing to Discord, a real nap does' {
    Step-Watcher (New-Watcher) $game (Get-TuxNapConfig) $t
    $global:Fake.connected = @('Code'); Step-Watcher (New-Watcher) $game (Get-TuxNapConfig) $t
    $global:Fake.connected = @(); $global:Fake.autoRemove = 'true'; Step-Watcher (New-Watcher) $game (Get-TuxNapConfig) $t
    Equal 3 $global:Fake.notices.Count; Equal 0 $global:Fake.sent
    $global:Fake.autoRemove = 'false'; Step-Watcher (New-Watcher) $game (Active) $t; Equal 1 $global:Fake.sent
}
Test 'only the address of a Discord webhook is accepted' {
    Equal 'True' (Test-DiscordWebhook 'https://discord.com/api/webhooks/123/abc')
    foreach ($bad in '', 'http://discord.com/api/webhooks/1/a', 'https://discord.com.evil.example/api/webhooks/1/a', 'https://example.com/api/webhooks/1/a') { Equal 'False' (Test-DiscordWebhook $bad) }
}
Test 'Indonesian keeps names and numbers, and also translates the reason inside a sentence' {
    foreach ($pair in @(
        ,@('WSL is napping. Portal 2 has its memory now. WSL wakes up 5 minutes after you close it.', 'WSL dimatikan sementara. RAM-nya sekarang bisa dipakai Portal 2. WSL nyala lagi 5 menit setelah kamu menutupnya.')
        ,@('Portal is running, WSL stays on. WSL is in use by: Code, WindowsTerminal.', 'Portal terbuka, WSL tetap nyala. WSL sedang dipakai oleh: Code, WindowsTerminal.')
        ,@('WSL is in use by: Code.', 'WSL sedang dipakai oleh: Code.')
        ,@('Portal is running. Nothing to stop: WSL is not running', 'Portal terbuka. Tidak ada yang perlu dimatikan: WSL sedang mati')
        ,@('Simulation: Portal is running. WSL (Ubuntu) would nap now. Nothing was stopped.', 'Simulasi: Portal terbuka. WSL (Ubuntu) seharusnya dimatikan sekarang. Tidak ada yang dimatikan karena ini simulasi.')
        ,@('A sentence nobody translated.', 'A sentence nobody translated.')
    )) { Equal $pair[1] (Get-TuxNapText $pair[0] 'id'); Equal $pair[0] (Get-TuxNapText $pair[0] 'en') }
}
Test 'Discord gets the chosen language, the log stays English' {
    $c = Active; $c.discord = Protect-Text 'https://discord.com/api/webhooks/123/abc'; $c.language = 'id'; Save-TuxNapConfig $c
    Send-DiscordMessage 'WSL is awake' 'Everything that was running before is starting again.' | Out-Null
    Equal 'True' ($global:Fake.discord[-1] -match 'WSL sudah nyala lagi')
    Write-TuxNapLog 'You woke WSL'; Equal 'True' ((Get-Content (Join-Path $env:TUXNAP_HOME 'tuxnap.log') -Raw) -match 'You woke WSL')
}
Test 'a report has the log, but not the user name or the Discord address' {
    $c = Get-TuxNapConfig; $c.discord = Protect-Text 'https://discord.com/api/webhooks/123/abc'; $c.gameFolders = @($env:USERPROFILE); Save-TuxNapConfig $c
    & $module { Write-TuxNapLog 'Portal is running' }
    $report = Get-TestReport
    Equal 'True' ($report -match 'Portal is running' -and $report -match 'Discord on' -and $report -match '%USERPROFILE%')
    Equal 'False' ($report -match [regex]::Escape($env:USERPROFILE) -or $report -match 'webhooks' -or $report.Contains($c.discord))
    Equal '%USERPROFILE%\x <user> also' (Hide-UserName 'C:\Users\al\x al also' 'C:\Users\al' 'al')
}

Test 'folders with games are suggested on every drive, but not the known ones' {
    $root = Join-Path $env:TUXNAP_HOME 'drives'
    foreach ($d in 'one\Games', 'one\Windows', 'one\GameDev', 'two\XboxGames', 'two\My Games', 'two\Work') { New-Item -ItemType Directory (Join-Path $root $d) -Force | Out-Null }
    $c = Get-TuxNapConfig; $roots = "$root\one", "$root\two", "$root\gone"
    Equal 'Games,My Games,XboxGames' (@(Find-GameFolder $c $roots | Split-Path -Leaf | Sort-Object) -join ',')
    $c.gameFolders = @("$root\one\Games"); Equal 'My Games,XboxGames' (@(Find-GameFolder $c $roots | Split-Path -Leaf | Sort-Object) -join ',')
    Equal '' (Get-FolderProblem "$root\one\Games"); Equal 'True' ((Get-FolderProblem 'C:\') -match 'only holds games' -and (Get-FolderProblem "$root\none") -match 'not found' -and (Get-FolderProblem '') -match 'not found')
}

Test 'a computer without WSL never calls wsl.exe' {
    $global:Fake.installed = $false
    Step-Watcher (New-Watcher) $game (Active) $t; Equal 0 $global:Fake.calls.Count
}
Test 'every situation gives one notification, not one per check' {
    $w = New-Watcher; $c = Get-TuxNapConfig
    0..5 | ForEach-Object { Step-Watcher $w $game $c $t.AddMinutes($_) }
    Equal 1 $global:Fake.notices.Count; Equal 0 (Called '--shutdown')
}
Test 'a name with special characters is safe in a notification' {
    Equal 'Tom & <Jerry>' ([xml](ConvertTo-ToastXml 'Tom & <Jerry>' 'x')).toast.visual.binding.text[0]
}

Remove-Item $env:TUXNAP_HOME -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "`n$script:passed passed, $script:failed failed"
exit $script:failed
