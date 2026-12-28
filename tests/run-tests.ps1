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
    $global:Fake = @{ calls = @(); running = @('Ubuntu'); containers = @('aaa', 'bbb'); connected = @(); stopCode = 0; shutdownCode = 0; startCode = 0; installed = $true; notices = @() }
}
& $module {
    function script:Invoke-Wsl([string[]] $Arguments) {
        $text = $Arguments -join ' '
        $global:Fake.calls += $text
        $code = 0; $lines = @()
        if ($text -like '--list*') { if ($global:Fake.running) { $lines = $global:Fake.running } else { $code = 1 } }
        elseif ($text -eq '--shutdown') { $code = $global:Fake.shutdownCode; if ($code -eq 0) { $global:Fake.running = @() } }
        elseif ($text -like '*docker ps*') { $lines = $global:Fake.containers }
        elseif ($text -like '*docker stop*') { $code = $global:Fake.stopCode }
        elseif ($text -like '*docker start*') { $code = $global:Fake.startCode }
        elseif ($text -like '*/bin/true') { $global:Fake.running = @('Ubuntu') }
        [pscustomobject]@{ code = $code; lines = @($lines) }
    }
    function script:Get-WslConnection { $global:Fake.connected }
    function script:Test-WslInstalled { $global:Fake.installed }
    function script:Send-TuxNapNotice([string] $Title, [string] $Text) { $global:Fake.notices += "$Title. $Text" }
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
    Equal 'False' $w.napping; Equal 0 (Called '*/bin/true')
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
    Step-Watcher $w $null (Active) $t.AddMinutes(6); Equal 'False' $w.napping; Equal 1 (Called '*/bin/true'); Equal 0 (Called '*docker start*')
}
Test 'containers that do not start are tried again later' {
    $global:Fake.startCode = 1; $w = New-Watcher; Step-Watcher $w $game (Active) $t
    Step-Watcher $w $null (Active) $t.AddMinutes(6); Equal 'True' $w.napping
    $global:Fake.startCode = 0; Step-Watcher $w $null (Active) $t.AddMinutes(12); Equal 'False' $w.napping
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
