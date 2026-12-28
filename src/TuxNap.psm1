# TuxNap: puts WSL to sleep while a game or a heavy app is running, and wakes it afterwards.
# Runs on Windows PowerShell 5.1. It only reads the process list. It never touches another
# program's memory, and it never needs administrator rights.

$env:WSL_UTF8 = 1
$script:Version = '0.4.0-beta'

# A failed question to Windows must never look like the answer "nothing is running".
$ErrorActionPreference = 'Stop'

# Helpers that live in game folders but are not games themselves.
$script:NotAGame = 'wallpaper|anticheat|install|setup|redist|crash_?(handler|report|pad|sender|dump|msg)|unins|overlay|launcher|patcher|webhelper|cleanup|touchup|vconsole|^settings$|^steam|^unrealeditor|^blender$'

function Get-TuxNapVersion { $script:Version }

# Steam puts these next to the games. Their small helpers can run all day.
$script:NotAGameFolder = '\\(wallpaper_engine|Steamworks Shared|SteamVR|Steam Controller Configs)\\'

# --- Settings -----------------------------------------------------------------------------

function Get-TuxNapHome {
    if ($env:TUXNAP_HOME) { return $env:TUXNAP_HOME }
    Join-Path $env:LOCALAPPDATA 'TuxNap'
}

# The watcher, the window, and the commands use the same files. While one of them replaces a file, it is missing for
# a moment, and another one would read that as "no settings". So only one of them reads or writes at a time.
function Enter-FileLock {
    $mutex = New-Object Threading.Mutex($false, 'Local\TuxNapFiles')
    try { if ($mutex.WaitOne(10000)) { return $mutex } }
    catch { if ($_.Exception.GetBaseException() -is [Threading.AbandonedMutexException]) { return $mutex }; throw }
    $mutex.Dispose(); throw 'The files of TuxNap are in use. Try it again'
}
function Exit-FileLock($Mutex) { $Mutex.ReleaseMutex(); $Mutex.Dispose() }

function Read-JsonFile([string] $Path) {
    $lock = Enter-FileLock
    try { if ([IO.File]::Exists($Path)) { $text = [IO.File]::ReadAllText($Path) } else { return $null } }
    finally { Exit-FileLock $lock }
    # A power cut can also leave an empty file behind.
    if (-not $text.Trim()) { throw [ArgumentException] 'The file is empty' }
    ConvertFrom-Json $text
}

# For the files that TuxNap writes itself. A damaged one, for example after a power cut, is put aside, because
# reading it again would fail forever. A file that is only in use by another program stays where it is.
function Read-OwnFile([string] $Path, [string] $What) {
    try { Read-JsonFile $Path }
    catch {
        if ($_.Exception.GetBaseException() -isnot [ArgumentException]) { throw }
        Move-Item -LiteralPath $Path -Destination "$Path.broken" -Force
        Write-TuxNapLog "The $What damaged and is now in $Path.broken"
    }
}

function Write-JsonFile([string] $Path, $Value) {
    $folder = Split-Path $Path -Parent
    if (-not (Test-Path -LiteralPath $folder)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
    # Written next to the target and then moved, so a crash cannot leave half a file.
    $temp = "$Path.tmp"
    $lock = Enter-FileLock
    try {
        [IO.File]::WriteAllText($temp, (ConvertTo-Json -InputObject $Value -Depth 6))
        foreach ($try in 1..10) {
            try {
                if ([IO.File]::Exists($Path)) { [IO.File]::Replace($temp, $Path, [NullString]::Value) } else { [IO.File]::Move($temp, $Path) }
                return
            }
            # An antivirus may be looking at it.
            catch { if ($try -eq 10) { throw }; Start-Sleep -Milliseconds 50 }
        }
    }
    finally { Exit-FileLock $lock }
}

function Get-TuxNapConfig {
    $config = [pscustomobject]@{
        mode = 'simulate'        # simulate: only report. active: really stop and start WSL.
        wakeAfterMinutes = 5
        checkSeconds = 30
        gameFolders = @()        # extra folders, next to Steam, Epic Games, and Riot Games
        apps = @()               # heavy apps chosen by the user: name + processes
        ignore = @()             # programs that never count, even in a game folder
        language = 'en'          # en or id, for the window, the icon, and the notifications
        discord = ''             # webhook address, encrypted for this Windows user
    }
    $saved = Read-OwnFile (Join-Path (Get-TuxNapHome) 'config.json') 'file with the settings was'
    if ($saved) {
        foreach ($p in $saved.PSObject.Properties) {
            if ($config.PSObject.Properties[$p.Name]) { $config.($p.Name) = $p.Value }
        }
    }
    $config.gameFolders = @($config.gameFolders | Where-Object { $_ })
    $config.apps = @($config.apps | Where-Object { $_ })
    $config.ignore = @($config.ignore | Where-Object { $_ })
    $config
}

function Save-TuxNapConfig($Config) { Write-JsonFile (Join-Path (Get-TuxNapHome) 'config.json') $Config }

# Changes one setting and keeps everything that was changed elsewhere in the meantime.
function Set-TuxNapSetting([string] $Name, $Value) {
    $lock = Enter-FileLock
    try { $config = Get-TuxNapConfig; $config.$Name = $Value; Save-TuxNapConfig $config } finally { Exit-FileLock $lock }
}

# --- Language -----------------------------------------------------------------------------
# The program speaks English inside, also in the log and in the terminal. id.json holds the same sentences in
# Indonesian, and {0} stands for a name or a number. A sentence that is not in the file stays English.

$script:Exact = $null
function Initialize-Translation {
    $script:Exact = New-Object 'Collections.Generic.Dictionary[string,string]'
    $script:Patterns = @()
    foreach ($p in (Read-JsonFile (Join-Path $PSScriptRoot 'id.json')).PSObject.Properties) {
        if ($p.Name -notmatch '\{\d\}') { $script:Exact[$p.Name] = $p.Value; continue }
        $regex = '^' + ([regex]::Escape($p.Name) -replace '\\\{(\d)}', '(?<a$1>.+?)') + '$'
        $script:Patterns += [pscustomobject]@{ length = $p.Name.Length; regex = New-Object regex $regex, 'Singleline'; text = $p.Value }
    }
    # The most precise one first.
    $script:Patterns = @($script:Patterns | Sort-Object length -Descending)
}

# Returns nothing for a sentence that is not known.
function Find-Translation([string] $Text) {
    if ($script:Exact.ContainsKey($Text)) { return $script:Exact[$Text] }
    foreach ($p in $script:Patterns) {
        $m = $p.regex.Match($Text)
        if (-not $m.Success) { continue }
        # What was filled in can be a sentence too, such as a reason.
        return [regex]::Replace($p.text, '\{(\d)\}', { param($n) $v = $m.Groups["a$($n.Groups[1].Value)"].Value; if ($v.Contains(' ')) { Get-TuxNapText $v 'id' } else { $v } })
    }
}

function Get-TuxNapText([string] $Text, [string] $Language = (Get-TuxNapConfig).language) {
    if ($Language -ne 'id' -or -not $Text) { return $Text }
    if (-not $script:Exact) { Initialize-Translation }
    if ($script:Exact.ContainsKey($Text)) { return $script:Exact[$Text] }
    # A line of the log starts with a title. The rest is looked up on its own.
    for ($i = $Text.IndexOf('. '); $i -gt 0; $i = $Text.IndexOf('. ', $i + 1)) {
        $first = Find-Translation $Text.Substring(0, $i)
        if ($first) { return "$first. " + (Get-TuxNapText $Text.Substring($i + 2) 'id') }
    }
    $found = Find-Translation $Text
    if (-not $found -and $Text.EndsWith('.')) { $found = Find-Translation $Text.TrimEnd('.'); if ($found) { $found += '.' } }
    if ($found) { $found } else { $Text }
}

function Get-TuxNapCatalog { Read-JsonFile (Join-Path $PSScriptRoot 'catalog.json') }

function Write-TuxNapLog([string] $Message) {
    $line = '{0:yyyy-MM-dd HH:mm:ss} {1}' -f (Get-Date), $Message
    Write-Host $line
    $path = Join-Path (Get-TuxNapHome) 'tuxnap.log'
    $folder = Split-Path $path -Parent
    # A log that is locked for a moment is no reason to stop.
    try {
        if (-not (Test-Path -LiteralPath $folder)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
        if ((Test-Path -LiteralPath $path) -and (Get-Item -LiteralPath $path).Length -gt 1MB) {
            Move-Item -LiteralPath $path -Destination "$path.old" -Force
        }
        Add-Content -LiteralPath $path -Value $line -Encoding UTF8
    }
    catch { Write-Host "Not written to the log: $($_.Exception.Message)" }
}

# A Windows notification next to the log line. Notifications are a courtesy: if Windows refuses
# one, for example because of Do Not Disturb, the log still has it.
function Send-TuxNapNotice([string] $Title, [string] $Text, [switch] $LocalOnly) {
    Write-TuxNapLog "$Title. $Text"
    if (-not $LocalOnly) {
        $problem = Send-DiscordMessage $Title $Text
        if ($problem) { Write-TuxNapLog "Discord message not sent: $problem" }
    }
    try {
        # The installer registers the name TuxNap. Without it, the notification comes from PowerShell.
        $id = 'TuxNap'
        if (-not (Test-Path "HKCU:\Software\Classes\AppUserModelId\$id")) {
            $id = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
        }
        [void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
        [void][Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]
        $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
        $xml.LoadXml((ConvertTo-ToastXml (Get-TuxNapText $Title) (Get-TuxNapText $Text)))
        $toast = New-Object Windows.UI.Notifications.ToastNotification $xml
        [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($id).Show($toast)
    }
    catch { Write-TuxNapLog "Notification not shown: $($_.Exception.Message)" }
}

# --- Discord, only when the user sets it up -------------------------------------------------

function Test-DiscordWebhook([string] $Url) { $Url -match '^https://((ptb|canary)\.)?discord(app)?\.com/api/webhooks/\d+/[\w-]+$' }

# Anyone with the address can post in the channel, so it is not kept as plain text. Windows can only
# decrypt it for the same user on the same computer.
function Protect-Text([string] $Text) { ConvertTo-SecureString $Text -AsPlainText -Force | ConvertFrom-SecureString }
function Unprotect-Text([string] $Text) { (New-Object Management.Automation.PSCredential 'x', (ConvertTo-SecureString $Text)).GetNetworkCredential().Password }

# Returns nothing when it worked or is not set up, and otherwise what went wrong.
function Send-DiscordMessage([string] $Title, [string] $Text) {
    try {
        $saved = (Get-TuxNapConfig).discord
        if (-not $saved) { return }
        $body = @{ embeds = @(@{ title = (Get-TuxNapText $Title); description = (Get-TuxNapText $Text); color = 0xFFC163 }); allowed_mentions = @{ parse = @() } } | ConvertTo-Json -Depth 5
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        Invoke-RestMethod (Unprotect-Text $saved) -Method Post -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body)) -TimeoutSec 10 | Out-Null
    }
    catch { $_.Exception.Message }
}

# Saves the address only when Discord accepts a test message. Returns nothing when it worked, and otherwise the reason.
function Connect-Discord([string] $Url) {
    if (-not (Test-DiscordWebhook $Url)) { return 'That is not the address of a Discord webhook. Nothing was changed.' }
    $before = (Get-TuxNapConfig).discord
    Set-TuxNapSetting 'discord' (Protect-Text $Url)
    $problem = Send-DiscordMessage 'TuxNap is connected' 'You get a message here when WSL naps, wakes up, or has to stay on. Until then it stays quiet.'
    if ($problem) { Set-TuxNapSetting 'discord' $before; "Discord did not accept the test message: $problem Nothing was changed." }
}

function ConvertTo-ToastXml([string] $Title, [string] $Text) {
    $t = [Security.SecurityElement]::Escape($Title); $b = [Security.SecurityElement]::Escape($Text)
    "<toast><visual><binding template='ToastGeneric'><text>$t</text><text>$b</text></binding></visual><audio silent='true'/></toast>"
}

# --- Finding games and apps ---------------------------------------------------------------

function Get-SteamFolder {
    $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
    if (-not $steam) { return }
    $file = Join-Path $steam 'steamapps\libraryfolders.vdf'
    if (-not (Test-Path -LiteralPath $file)) { return }
    ConvertFrom-SteamLibrary (Get-Content -LiteralPath $file -Raw)
}

function ConvertFrom-SteamLibrary([string] $Text) {
    foreach ($m in [regex]::Matches($Text, '"path"\s+"([^"]+)"')) {
        # Join-Path would fail on a drive that is not connected.
        ($m.Groups[1].Value -replace '\\\\', '\').TrimEnd('\') + '\steamapps\common'
    }
}

function Get-EpicFolder {
    $manifests = Join-Path $env:ProgramData 'Epic\EpicGamesLauncher\Data\Manifests\*.item'
    foreach ($file in Get-ChildItem $manifests -ErrorAction SilentlyContinue) {
        try { (Read-JsonFile $file.FullName).InstallLocation } catch { Write-Verbose "Skipped $file" }
    }
}

function Get-RiotFolder {
    try { $riot = Read-JsonFile (Join-Path $env:ProgramData 'Riot Games\RiotClientInstalls.json') } catch { return }
    if ($riot -and $riot.associated_client) {
        $riot.associated_client.PSObject.Properties.Name | ForEach-Object { $_ -replace '/', '\' }
    }
}

function Get-GameFolder($Config) {
    $all = @($Config.gameFolders) + @(foreach ($store in 'Steam', 'Epic', 'Riot') {
        try { & "Get-${store}Folder" } catch { Write-TuxNapLog "The $store games could not be read: $($_.Exception.Message)" }
    })
    $all | Where-Object { $_ -and (Test-Path -LiteralPath $_) } |
        ForEach-Object { $_.TrimEnd('\') + '\' } | Sort-Object -Unique
}

# Says why a folder should not count as a game folder, or nothing when it is fine.
function Get-FolderProblem([string] $Path) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Container)) { return "Folder not found: $Path" }
    $folder = (Resolve-Path -LiteralPath $Path).ProviderPath.TrimEnd('\')
    # These hold far more than games, so almost every program would count as one.
    $broad = $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, $env:USERPROFILE, $env:LOCALAPPDATA, $env:APPDATA
    if ($folder -match '^[A-Za-z]:$' -or $broad -contains $folder -or "$folder\".StartsWith("$env:SystemRoot\", 'OrdinalIgnoreCase')) { "Choose a folder that only holds games, not $folder" }
}

function Get-FixedDrive { [IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady } | ForEach-Object { $_.RootDirectory.FullName } }

# Folders that people and other stores (Xbox, EA, GOG, Ubisoft) often use for games. They are only suggested, never added by themselves.
function Find-GameFolder($Config, [string[]] $Roots = (@(Get-FixedDrive) + $env:ProgramFiles + ${env:ProgramFiles(x86)} + "${env:ProgramFiles(x86)}\GOG Galaxy" + "${env:ProgramFiles(x86)}\Ubisoft\Ubisoft Game Launcher")) {
    $known = @(Get-GameFolder $Config)
    foreach ($root in $Roots) {
        Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '^((my|pc|ea|gog|xbox)[ _-]?)?games?$' -and $known -notcontains "$($_.FullName)\" } |
            ForEach-Object FullName
    }
}

function Get-GameFileName([string[]] $Folders) {
    # Windows hides the path of some protected games, so their file names are the fallback.
    if (-not $Folders) { return }
    Get-ChildItem -LiteralPath $Folders -Recurse -Depth 6 -Filter *.exe -ErrorAction SilentlyContinue |
        Where-Object { $_.BaseName -notmatch $script:NotAGame -and $_.FullName -notmatch $script:NotAGameFolder } | Select-Object -ExpandProperty Name -Unique
}

function Get-InstalledName {
    $keys = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
    Get-ItemProperty $keys -ErrorAction SilentlyContinue | Where-Object DisplayName |
        Select-Object -ExpandProperty DisplayName -Unique
}

# Turns an answer such as "1,3" or "all" into item numbers. Anything unknown is left out.
function ConvertFrom-Choice([string] $Answer, [int] $Count, [switch] $All) {
    if ($All -and $Answer.Trim() -eq 'all') { return 1..$Count }
    $number = 0
    $Answer -split '[,\s]+' | Where-Object { [int]::TryParse($_, [ref] $number) -and $number -ge 1 -and $number -le $Count } | ForEach-Object { [int] $_ } | Select-Object -Unique
}

function Find-HeavyApp([string[]] $InstalledNames, $Catalog) {
    foreach ($app in $Catalog.apps) {
        if ($InstalledNames -match $app.installed) {
            [pscustomobject]@{ name = $app.name; processes = @($app.processes) }
        }
    }
}

# Programs with a window, the biggest first. Without the parts of Windows itself, so the list stays short.
function Get-OpenApp {
    Get-Process | Where-Object { $_.MainWindowHandle -ne 0 -and $_.ProcessName -notin 'explorer', 'ApplicationFrameHost', 'TextInputHost', 'SystemSettings', 'powershell' } | Group-Object ProcessName |
        ForEach-Object { [pscustomobject]@{ name = $_.Name; mb = [int](($_.Group | Measure-Object WorkingSet64 -Sum).Sum / 1MB) } } | Sort-Object mb -Descending
}

function Get-ProcessList { Get-CimInstance Win32_Process -Property Name, ExecutablePath }

# Returns the first running game or chosen app, or nothing.
function Find-Trigger($Processes, [string[]] $GameFolders, [string[]] $GameFiles, $Config, $Catalog) {
    foreach ($p in $Processes) {
        if ($Config.ignore -contains $p.Name) { continue }
        $base = $p.Name -replace '\.exe$'
        foreach ($entry in $Catalog.games) {
            if ($entry.processes -contains $p.Name) { return [pscustomobject]@{ kind = 'game'; name = $entry.name; process = $p.Name } }
        }
        foreach ($entry in $Config.apps) {
            if ($entry.processes -contains $p.Name) { return [pscustomobject]@{ kind = 'app'; name = $entry.name; process = $p.Name } }
        }
        if ($base -match $script:NotAGame) { continue }
        if ($p.ExecutablePath -match $script:NotAGameFolder) { continue }
        if ($p.ExecutablePath) {
            foreach ($folder in $GameFolders) {
                if ($p.ExecutablePath.StartsWith($folder, 'OrdinalIgnoreCase')) {
                    return [pscustomobject]@{ kind = 'game'; name = $base; process = $p.Name }
                }
            }
        }
        elseif ($GameFiles -contains $p.Name) { return [pscustomobject]@{ kind = 'game'; name = $base; process = $p.Name } }
    }
}

# --- WSL ----------------------------------------------------------------------------------

function Invoke-Wsl([string[]] $Arguments) {
    # Every call to wsl.exe goes through here, so the tests can replace it.
    $ErrorActionPreference = 'Continue'
    $output = & wsl.exe @Arguments 2>$null
    [pscustomobject]@{ code = $LASTEXITCODE; lines = @($output | ForEach-Object { "$_".Trim() } | Where-Object { $_ }) }
}

# Looks for a distro in the registry. Asking wsl.exe is no option, because Windows has a wsl.exe
# even without WSL, and that one can wait for a key press to start an installation.
function Test-WslInstalled {
    [bool](Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss' -ErrorAction SilentlyContinue)
}

# The virtual machine of WSL. Looking for it is cheap, and does not start or touch WSL.
function Get-WslProcess { Get-Process vmmemWSL, vmmem -ErrorAction SilentlyContinue }

# Only one part of TuxNap stops or starts WSL at a time: the watcher, a command, or the window.
# Returns nothing when another part is still busy after the waiting time.
function Enter-WslWork([int] $WaitSeconds = 0) {
    $mutex = New-Object Threading.Mutex($false, 'Local\TuxNapWork')
    try { $mine = $mutex.WaitOne($WaitSeconds * 1000) }
    catch {
        # The other part was ended while it was busy. The list of containers was saved before it began.
        if ($_.Exception.GetBaseException() -isnot [Threading.AbandonedMutexException]) { throw }
        $mine = $true
    }
    if ($mine) { return $mutex }
    $mutex.Dispose()
}
function Exit-WslWork($Mutex) { if ($Mutex) { $Mutex.ReleaseMutex(); $Mutex.Dispose() } }

function Get-RunningDistro {
    $r = Invoke-Wsl @('--list', '--running', '--quiet')
    if ($r.code -eq 0) { $r.lines }
}

# Terminals and VS Code keep a wsl.exe process open on the Windows side for as long as they are
# connected. Looking inside Linux is not reliable, because WSL keeps a login shell of its own there.
function Get-WslConnection {
    $all = Get-CimInstance Win32_Process -Property Name, ProcessId, ParentProcessId, ExecutablePath
    Get-ConnectionOwner @($all | Where-Object { $_.Name -ne 'bash.exe' -or (Test-WslBash $_.ProcessId) }) @(Get-DistroPackage)
}

# Distros from the Microsoft Store have a program of their own, such as ubuntu2204.exe or debian.exe.
# It stays open with the terminal. Returns the start of their folder names.
function Get-DistroPackage {
    Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss' -ErrorAction SilentlyContinue |
        ForEach-Object { $_.GetValue('PackageFamilyName') } | Where-Object { $_ } | ForEach-Object { '\WindowsApps\' + ($_ -replace '_[^_]*$') + '_' }
}

function Test-WslClient($Process, [string[]] $Packages) {
    if ($Process.Name -match '^(wsl|wslg|bash|ubuntu[\d.]*|debian|kali)\.exe$') { return $true }
    foreach ($package in $Packages) {
        if ($Process.ExecutablePath -and $Process.ExecutablePath.IndexOf($package, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
    }
    $false
}

# Names the program behind each connection. wsl.exe starts a second wsl.exe, so that one is skipped.
function Get-ConnectionOwner($Processes, [string[]] $Packages) {
    $byId = @{}
    foreach ($p in $Processes) { $byId[[int]$p.ProcessId] = $p }
    $owners = foreach ($p in $Processes) {
        if (-not (Test-WslClient $p $Packages)) { continue }
        $parent = $byId[[int]$p.ParentProcessId]
        if ($parent -and (Test-WslClient $parent $Packages)) { continue }
        $owner = if ($parent) { $parent.Name } else { $p.Name }
        $owner -replace '\.exe$'
    }
    $owners | Sort-Object -Unique
}

# bash.exe is also the name of Git Bash. Only the one in the Windows folder belongs to WSL.
function Test-WslBash([int] $Id) {
    $path = (Get-Process -Id $Id -ErrorAction SilentlyContinue).Path
    $path -and $path.StartsWith($env:SystemRoot, 'OrdinalIgnoreCase')
}

function Invoke-Docker([string] $Distro, [string] $User, [string[]] $Arguments) {
    $as = if ($User) { @('-u', $User) } else { @() }
    Invoke-Wsl (@('-d', $Distro) + $as + @('--exec', 'docker') + $Arguments)
}

# What runs in a distro, and whether TuxNap can stop it and bring it back. "problem" is empty if so.
function Get-DistroWork([string] $Distro) {
    $work = [pscustomobject]@{ name = $Distro; user = ''; docker = $false; containers = @(); problem = '' }
    # Without the docker group, Docker only answers root.
    foreach ($user in '', 'root') {
        $r = Invoke-Docker $Distro $user @('ps', '--quiet', '--no-trunc')
        if ($r.code -eq 0) { $work.docker = $true; $work.user = $user; $work.containers = @($r.lines); break }
    }
    if (-not $work.docker) {
        if ((Invoke-Wsl @('-d', $Distro, '--exec', 'pgrep', '-x', 'dockerd')).code -eq 0) { $work.problem = "Docker in $Distro is running but does not answer" }
        return $work
    }
    if ($work.containers) {
        # Docker deletes a container that was started with --rm as soon as it stops.
        $r = Invoke-Docker $Distro $work.user (@('inspect', '--format', '{{.HostConfig.AutoRemove}} {{.Name}}') + $work.containers)
        $lost = @($r.lines | Where-Object { $_ -match '^true ' } | ForEach-Object { $_ -replace '^true /?' })
        if ($r.code -ne 0) { $work.problem = "The containers in $Distro could not be checked" }
        elseif ($lost) { $work.problem = "Docker would delete these containers when they stop (--rm): $($lost -join ', ')" }
    }
    $work
}

# Returns nothing when there is no Docker.
function Get-ContainerCount {
    $mutex = Enter-WslWork 20
    if (-not $mutex) { return }
    try {
        $work = @(Get-RunningDistro | Where-Object { $_ -notmatch '^docker-desktop' } | ForEach-Object { Get-DistroWork $_ } | Where-Object docker)
        if ($work) { @($work.containers | Where-Object { $_ }).Count }
    }
    finally { Exit-WslWork $mutex }
}

# --- Nap and wake -------------------------------------------------------------------------

function Get-NapState { Read-OwnFile (Join-Path (Get-TuxNapHome) 'nap.json') 'list of stopped containers was' }
function Clear-NapState { Remove-Item -LiteralPath (Join-Path (Get-TuxNapHome) 'nap.json') -Force -ErrorAction SilentlyContinue }

# Decides what to do before anything is stopped: 'nap', 'busy', 'unsupported', or 'off'.
function Get-NapPlan {
    if (-not (Test-WslInstalled)) { return [pscustomobject]@{ action = 'off'; reason = 'WSL is not installed'; distros = @() } }
    $distros = @(Get-RunningDistro)
    if (-not $distros) { return [pscustomobject]@{ action = 'off'; reason = 'WSL is not running'; distros = @() } }
    if ($distros -match '^docker-desktop') {
        return [pscustomobject]@{ action = 'unsupported'; reason = 'Docker Desktop is running, which TuxNap does not support yet'; distros = $distros }
    }
    $connected = @(Get-WslConnection)
    if ($connected) {
        return [pscustomobject]@{ action = 'busy'; reason = "WSL is in use by: $($connected -join ', ')"; distros = $distros }
    }
    [pscustomobject]@{ action = 'nap'; reason = ''; distros = $distros }
}

function Start-Nap($Work, [string] $Because, [switch] $Manual) {
    $saved = @($Work | Select-Object name, user, containers)
    # Saved before anything stops, so the containers can be started again even after a crash.
    Write-JsonFile (Join-Path (Get-TuxNapHome) 'nap.json') ([pscustomobject]@{ since = (Get-Date).ToString('s'); because = $Because; manual = [bool]$Manual; distros = $saved })

    foreach ($d in $saved) {
        if (-not $d.containers) { continue }
        $r = Invoke-Docker $d.name $d.user (@('stop') + $d.containers)
        if ($r.code -ne 0) {
            Send-TuxNapNotice 'WSL stays on' "The containers in $($d.name) did not stop cleanly."
            Stop-Nap | Out-Null
            return $false
        }
    }
    # Someone may have opened a terminal while the containers were stopping.
    $connected = @(Get-WslConnection)
    if ($connected) {
        Send-TuxNapNotice 'WSL stays on' "It is now in use by: $($connected -join ', ')."
        Stop-Nap | Out-Null
        return $false
    }
    if ((Invoke-Wsl @('--shutdown')).code -eq 0) { return $true }
    Send-TuxNapNotice 'WSL stays on' 'It did not shut down, so its containers are started again.'
    Stop-Nap | Out-Null
    $false
}

# A nap without a game. It lasts until the user wants WSL back. Returns nothing when it worked, and otherwise the reason.
function Start-ManualNap {
    $work = Enter-WslWork 60
    if (-not $work) { return 'TuxNap is busy with WSL. Try again in a minute' }
    try {
        if (Get-NapState) { return 'WSL is already napping' }
        $plan = Get-NapPlan
        if ($plan.action -ne 'nap') { return $plan.reason }
        $distros = @($plan.distros | ForEach-Object { Get-DistroWork $_ })
        $problem = @($distros.problem | Where-Object { $_ })
        if ($problem) { return $problem -join '. ' }
        Write-TuxNapLog 'You asked for a nap'
        $asleep = $false
        try { $asleep = Start-Nap $distros 'you' -Manual }
        catch { Stop-Nap | Out-Null; return "WSL stays on. Something went wrong: $($_.Exception.Message)" }
        if (-not $asleep) { return 'WSL stays on. "tuxnap log" shows why' }
        Send-TuxNapNotice 'WSL is napping' 'You asked for it, so it does not wake up by itself. Click "Wake WSL now" in TuxNap when you want it back.'
    }
    finally { Exit-WslWork $work }
}

# Ends a nap now. Returns nothing when it worked, and otherwise the reason.
function Stop-NapNow {
    $work = Enter-WslWork 90
    if (-not $work) { return 'TuxNap is busy with WSL. Try again in a minute' }
    try {
        if (-not (Get-NapState)) { return 'WSL is not napping' }
        Write-TuxNapLog 'You woke WSL'
        if (-not (Stop-Nap)) { return 'WSL did not wake up completely. Try it again' }
        Send-TuxNapNotice 'WSL is awake' 'Everything that was running before is starting again.'
    }
    finally { Exit-WslWork $work }
}

# Starts the distros and exactly the containers that were running before the nap.
function Stop-Nap {
    $state = Get-NapState
    if (-not $state) { return $true }
    $ok = $true
    foreach ($d in $state.distros) {
        if ((Invoke-Wsl @('-d', $d.name, '--exec', '/bin/sh', '-c', 'true')).code -ne 0) { $ok = $false; continue }
        $containers = @($d.containers | Where-Object { $_ })
        if (-not $containers) { continue }
        $started = $false
        foreach ($try in 1..12) {
            # Docker needs a few seconds after the distro starts.
            $r = Invoke-Docker $d.name $d.user @('ps', '--all', '--quiet', '--no-trunc')
            if ($r.code -eq 0) {
                # Someone may have removed a container in the meantime.
                $left = @($containers | Where-Object { $r.lines -contains $_ })
                if (-not $left -or (Invoke-Docker $d.name $d.user (@('start') + $left)).code -eq 0) { $started = $true; break }
            }
            Start-Sleep -Seconds 5
        }
        if (-not $started) { $ok = $false }
    }
    if ($ok) { Clear-NapState }
    $ok
}

# --- The watcher --------------------------------------------------------------------------

function New-Watcher {
    # TuxNap starts when you sign in. A nap from before that ends like any other one.
    $state = Get-NapState
    if ($state -and $state.manual) { $state.manual = $false; Write-JsonFile (Join-Path (Get-TuxNapHome) 'nap.json') $state }
    [pscustomobject]@{ napping = [bool](Get-NapState); lastSeen = Get-Date; handled = $null; wakeFailures = 0 }
}

# One check. The time and the running program are passed in, so the tests do not have to wait.
function Step-Watcher($Watcher, $Trigger, $Config, [datetime] $Now) {
    $state = Get-NapState
    # The waiting time can be as long as a day. After a problem, TuxNap does not wait that long.
    $retry = [math]::Min(5, $Config.wakeAfterMinutes)
    # "tuxnap wake" was used. WSL then stays on until the program is closed.
    if ($Watcher.napping -and -not $state) { $Watcher.napping = $false; $Watcher.handled = if ($Trigger) { 'failed' } }
    # A nap the user asked for lasts until the user wants WSL back, by waking it or by opening it.
    if ($state -and $state.manual) {
        $opened = (Get-WslProcess) -and (Get-RunningDistro)
        $Watcher.napping = $true
        $Watcher.lastSeen = if ($opened) { $Now.AddMinutes(-$Config.wakeAfterMinutes) } else { $Now }
        if (-not $opened) { return }
    }
    # Something is still waiting to be started, so it must not be overwritten by a new nap.
    if (-not $Watcher.napping -and $state) { $Watcher.napping = $true }
    if ($Trigger) {
        $Watcher.lastSeen = $Now
        # After a failed nap, wait until the program is closed. Trying again and again would
        # stop and start the containers in a loop.
        if ($Watcher.napping -or $Watcher.handled -eq 'failed') { return }
        $simulated = $Config.mode -ne 'active'
        $plan = Get-NapPlan
        # The same situation is reported once, not on every check.
        $situation = "$($Trigger.name)|$($plan.action)|$($plan.reason)"
        $repeated = $Watcher.handled -eq $situation
        $Watcher.handled = $situation

        if ($plan.action -ne 'nap') {
            if ($repeated) { return }
            # WSL that is off anyway is not worth a notification.
            if ($plan.action -eq 'off') { Write-TuxNapLog "$($Trigger.name) is running. Nothing to stop: $($plan.reason)" }
            else { Send-TuxNapNotice "$($Trigger.name) is running, WSL stays on" "$($plan.reason)." -LocalOnly:$simulated }
            return
        }
        if ($repeated) { return }
        $work = @($plan.distros | ForEach-Object { Get-DistroWork $_ })
        $problem = @($work.problem | Where-Object { $_ })
        if ($problem) {
            Send-TuxNapNotice "$($Trigger.name) is running, WSL stays on" "$($problem -join '. ')." -LocalOnly:$simulated
            $Watcher.handled = 'failed'
            return
        }
        if ($simulated) {
            Send-TuxNapNotice "Simulation: $($Trigger.name) is running" "WSL ($($plan.distros -join ', ')) would nap now. Nothing was stopped." -LocalOnly
            return
        }
        Write-TuxNapLog "$($Trigger.name) is running. WSL takes a nap"
        $asleep = $false
        try { $asleep = Start-Nap $work $Trigger.name }
        catch { Send-TuxNapNotice 'WSL stays on' "Something went wrong: $($_.Exception.Message)"; Stop-Nap | Out-Null }
        if ($asleep) { $Watcher.napping = $true; Send-TuxNapNotice 'WSL is napping' "$($Trigger.name) has its memory now. WSL wakes up $($Config.wakeAfterMinutes) minutes after you close it." }
        else {
            $Watcher.handled = 'failed'
            # Containers that did not start again are tried once more after the program is closed.
            $Watcher.napping = [bool](Get-NapState)
        }
        return
    }

    if ($Watcher.napping) {
        if (($Now - $Watcher.lastSeen).TotalMinutes -lt $Config.wakeAfterMinutes) { return }
        Write-TuxNapLog 'Nothing heavy is running. WSL wakes up'
        if (Stop-Nap) { $Watcher.napping = $false; $Watcher.handled = $null; $Watcher.wakeFailures = 0; Send-TuxNapNotice 'WSL is awake' 'Everything that was running before is starting again.' }
        elseif (++$Watcher.wakeFailures -lt 3) { $Watcher.lastSeen = $Now.AddMinutes($retry - $Config.wakeAfterMinutes); Send-TuxNapNotice 'WSL did not wake up completely' "TuxNap tries again in $retry minutes." }
        else {
            # Trying forever would block every later nap.
            foreach ($d in (Get-NapState).distros) { Write-TuxNapLog "Not everything started in $($d.name): $($d.containers -join ' ')" }
            Clear-NapState
            $Watcher.napping = $false; $Watcher.handled = $null; $Watcher.wakeFailures = 0
            Send-TuxNapNotice 'WSL did not wake up completely' 'TuxNap stops trying. "tuxnap log" shows the containers.'
        }
    }
    elseif ($Watcher.handled -and ($Now - $Watcher.lastSeen).TotalMinutes -ge $(if ($Watcher.handled -match '\|nap\|') { $Config.wakeAfterMinutes } else { $retry })) {
        if ($Config.mode -ne 'active' -and $Watcher.handled -match '\|nap\|') { Write-TuxNapLog '[simulation] WSL would wake up now' }
        $Watcher.handled = $null
    }
}

function Test-WatcherRunning { try { [Threading.Mutex]::OpenExisting('Local\TuxNap').Dispose(); $true } catch { $false } }

# Asks the watcher to end after what it is doing now. Returns whether there was one.
function Stop-Watcher { try { $stop = [Threading.EventWaitHandle]::OpenExisting('Local\TuxNapStop'); [void]$stop.Set(); $stop.Dispose(); $true } catch { $false } }

# Runs a TuxNap command in a process of its own, without a window. The caller stays responsive, and closing it stops nothing halfway.
function Start-TuxNapCommand([string] $Command) {
    $info = New-Object Diagnostics.ProcessStartInfo 'powershell.exe', "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path (Split-Path $PSScriptRoot -Parent) 'tuxnap.ps1')`" $Command"
    $info.UseShellExecute = $false; $info.CreateNoWindow = $true; $info.RedirectStandardOutput = $Command -ne 'open'
    [Diagnostics.Process]::Start($info)
}

# What the icon and the window say about WSL right now. It never calls wsl.exe, because that would count as using WSL.
function Get-TuxNapView {
    $config = Get-TuxNapConfig
    $state = Get-NapState
    $running = [bool](Get-WslProcess)
    $view = [pscustomobject]@{
        title = 'WSL is off'; short = 'It was not stopped by TuxNap'; text = 'It was not stopped by TuxNap, so it stays off until you open it.'
        napping = [bool]$state; running = $running; mode = $config.mode; watching = Test-WatcherRunning
        language = $config.language; menu = $null
        waiting = @($state.distros.containers | Where-Object { $_ }).Count
    }
    if ($state) {
        $since = ([datetime]$state.since).ToString('HH:mm')
        $asked = $state.because -eq 'you'
        $view.title = if ($running) { 'WSL is on, its containers wait' } else { 'WSL is napping' }
        $view.short = if ($asked) { "since $since, because you asked for it" } else { "since $since, because of $($state.because)" }
        $view.text = if ($state.manual) { "You asked for it at $since. It does not wake up by itself. Click Wake WSL now when you want it back." }
            else { "$(if ($asked) { 'You asked for it' } else { "Because of $($state.because)" }), since $since. WSL wakes up $($config.wakeAfterMinutes) minutes after the last game or heavy app is closed." }
    }
    elseif (-not (Test-WslInstalled)) { $view.title = 'WSL is not installed'; $view.short = 'There is nothing to stop'; $view.text = 'There is nothing to stop. TuxNap only writes down which games it notices.' }
    elseif ($running) { $view.title = 'WSL is running'; $view.short = 'No nap right now'; $view.text = 'TuxNap is watching for games and the heavy apps you chose.' }
    if (-not $view.watching) { $view.short = 'TuxNap is not watching for games' }
    foreach ($name in 'title', 'short', 'text') { $view.$name = Get-TuxNapText $view.$name $config.language }
    $view.menu = @{}
    foreach ($label in 'Open TuxNap', 'Nap now', 'Wake WSL now', 'Working on it ...', 'Only simulate', 'Exit', 'Stopping ...') { $view.menu[$label] = Get-TuxNapText $label $config.language }
    $view
}

# The reason a command gave, without the lines before it.
function Get-CommandError([string] $Output) {
    $m = [regex]::Matches($Output, '(?m)^Error: (.+?)\s*$')
    if ($m.Count) { $m[$m.Count - 1].Groups[1].Value } else { '"tuxnap log" may show more.' }
}

# The icon next to the clock. It has a thread of its own, so its menu also answers while WSL is stopping.
function Start-Tray {
    $space = [runspacefactory]::CreateRunspace()
    $space.ApartmentState = 'STA'; $space.ThreadOptions = 'ReuseThread'; $space.Open()
    $shared = [hashtable]::Synchronized(@{ quit = $false; view = Get-TuxNapView })
    $shell = [powershell]::Create(); $shell.Runspace = $space
    [void]$shell.AddScript([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Tray.ps1'))).AddArgument($PSScriptRoot).AddArgument($shared)
    [pscustomobject]@{ shell = $shell; done = $shell.BeginInvoke(); shared = $shared }
}

function Stop-Tray($Tray) {
    if (-not $Tray) { return }
    $Tray.shared.quit = $true
    # Without this the icon stays visible until the mouse moves over it.
    if ($Tray.done.AsyncWaitHandle.WaitOne(4000)) { $Tray.shell.Runspace.Dispose(); $Tray.shell.Dispose() }
}

function Start-Watcher {
    $created = $false
    $mutex = New-Object Threading.Mutex($true, 'Local\TuxNap', [ref] $created)
    if (-not $created) { Write-TuxNapLog 'TuxNap is already running'; return }
    $stop = New-Object Threading.EventWaitHandle($false, 'ManualReset', 'Local\TuxNapStop')
    [void]$stop.Reset()
    $tray = $null
    try {
        # The icon is a courtesy too. TuxNap works the same without it.
        try { $tray = Start-Tray } catch { Write-TuxNapLog "The icon could not be shown: $($_.Exception.Message)" }
        $catalog = Get-TuxNapCatalog
        $watcher = New-Watcher
        $scanned = [datetime]::MinValue
        $known = ''
        Write-TuxNapLog "TuxNap $script:Version started in $((Get-TuxNapConfig).mode) mode"
        while ($true) {
            try {
                # Read again every time, so changes made with the commands work without a restart.
                $config = Get-TuxNapConfig
                $wanted = $config.gameFolders -join '|'
                if (((Get-Date) - $scanned).TotalHours -ge 6 -or $wanted -ne $known) {
                    $known = $wanted
                    $folders = @(Get-GameFolder $config); $files = @(Get-GameFileName $folders); $scanned = Get-Date
                }
                $trigger = Find-Trigger (Get-ProcessList) $folders $files $config $catalog
                # While a command or the window works on WSL, this check is skipped.
                $work = Enter-WslWork
                if ($work) { try { Step-Watcher $watcher $trigger $config (Get-Date) } finally { Exit-WslWork $work } }
                if ($tray -and $tray.done.IsCompleted) {
                    Write-TuxNapLog "The icon is gone: $(@($tray.shell.Streams.Error.ReadAll())[0])"
                    $tray = $null
                }
            }
            catch { Write-TuxNapLog "Check failed: $_" }
            # The icon is refreshed more often than the games are checked.
            $next = (Get-Date).AddSeconds([math]::Max(5, $config.checkSeconds))
            do {
                try { if ($tray) { $tray.shared.view = Get-TuxNapView } } catch { Write-Verbose "$_" }
                $asked = $stop.WaitOne(5000)
            } until ($asked -or (Get-Date) -ge $next)
            if ($asked) { break }
        }
        Write-TuxNapLog 'TuxNap stopped'
        if (Get-NapState) { Send-TuxNapNotice 'TuxNap stopped, WSL is still off' 'Open TuxNap or run "tuxnap wake" to wake it.' }
    }
    finally { Stop-Tray $tray; $stop.Dispose(); $mutex.ReleaseMutex(); $mutex.Dispose() }
}

# --- Checking the computer ----------------------------------------------------------------

function Get-WslSetting([string] $Text, [string] $Name) {
    if ($Text -match "(?im)^\s*$Name\s*=\s*([^\s#]+)") { $Matches[1] }
}

function Get-ComputerCheck {
    # The watcher would take these questions for someone who is using WSL.
    $busy = Enter-WslWork 20
    try { Get-ComputerFact } finally { Exit-WslWork $busy }
}

function Get-ComputerFact {
    $os = Get-CimInstance Win32_OperatingSystem
    $vm = @(Get-WslProcess)
    $wslconfig = Join-Path $env:USERPROFILE '.wslconfig'
    $text = if (Test-Path -LiteralPath $wslconfig) { Get-Content -LiteralPath $wslconfig -Raw } else { '' }
    $installed = Test-WslInstalled
    $distros = @(if ($installed) { Get-RunningDistro })
    $docker = 'not found in a running distro'
    if ($distros -match '^docker-desktop') { $docker = 'Docker Desktop (not supported yet)' }
    else {
        foreach ($d in $distros) {
            $work = Get-DistroWork $d
            if ($work.docker) { $docker = "in $d, $($work.containers.Count) containers running" }
            if ($work.problem) { $docker = $work.problem }
        }
    }
    [pscustomobject]@{
        totalGB = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
        freeGB = [math]::Round($os.FreePhysicalMemory / 1MB, 1)
        wslGB = [math]::Round((($vm | Measure-Object WorkingSet64 -Sum).Sum) / 1GB, 1)
        wslInstalled = $installed
        runningDistros = $distros
        wslLimit = Get-WslSetting $text 'memory'
        docker = $docker
    }
}

# Everything a tester has to send, as one text. The name of the Windows user is left out.
function Get-TestReport {
    $config = Get-TuxNapConfig
    $check = Get-ComputerCheck
    $os = Get-CimInstance Win32_OperatingSystem
    $antivirus = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction SilentlyContinue | ForEach-Object displayName | Sort-Object -Unique)
    $log = Join-Path (Get-TuxNapHome) 'tuxnap.log'
    $lines = @(
        "TuxNap $script:Version, mode $($config.mode), Discord $(if ($config.discord) { 'on' } else { 'off' })"
        "Windows: $($os.Caption) $($os.Version)"
        "Memory: $($check.totalGB) GB total, $($check.freeGB) GB free, $($check.wslGB) GB used by WSL"
        "WSL: $(if (-not $check.wslInstalled) { 'not installed' } elseif ($check.runningDistros) { "running: $($check.runningDistros -join ', ')" } else { 'installed, not running' })"
        "Docker: $($check.docker)"
        "Antivirus: $(if ($antivirus) { $antivirus -join ', ' } else { 'unknown' })"
        "Game folders: $(@(Get-GameFolder $config) -join ', ')"
        "Heavy apps: $(@($config.apps | ForEach-Object name) -join ', ')"
        "Ignored: $($config.ignore -join ', ')"
        ''
        'Log:'
        if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Tail 40 -Encoding UTF8 } else { 'empty' }
    )
    Hide-UserName ($lines -join "`r`n") $env:USERPROFILE $env:USERNAME
}

function Hide-UserName([string] $Text, [string] $ProfilePath, [string] $Name) {
    $Text = $Text -replace [regex]::Escape($ProfilePath), '%USERPROFILE%'
    # Short names such as "al" would also hit parts of other words.
    if ($Name) { $Text = $Text -replace "(?<!\w)$([regex]::Escape($Name))(?!\w)", '<user>' }
    $Text
}

Export-ModuleMember -Function *
