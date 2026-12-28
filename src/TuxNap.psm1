# TuxNap: puts WSL to sleep while a game or a heavy app is running, and wakes it afterwards.
# Runs on Windows PowerShell 5.1. It only reads the process list. It never touches another
# program's memory, and it never needs administrator rights.

$env:WSL_UTF8 = 1
$script:Version = '0.3.0-beta'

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

function Read-JsonFile([string] $Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
}

function Write-JsonFile([string] $Path, $Value) {
    $folder = Split-Path $Path -Parent
    if (-not (Test-Path -LiteralPath $folder)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
    # Written next to the target and then moved, so a crash cannot leave half a file.
    $temp = "$Path.tmp"
    [IO.File]::WriteAllText($temp, (ConvertTo-Json -InputObject $Value -Depth 6))
    Move-Item -LiteralPath $temp -Destination $Path -Force
}

function Get-TuxNapConfig {
    $config = [pscustomobject]@{
        mode = 'simulate'        # simulate: only report. active: really stop and start WSL.
        wakeAfterMinutes = 5
        checkSeconds = 30
        gameFolders = @()        # extra folders, next to Steam, Epic Games, and Riot Games
        apps = @()               # heavy apps chosen by the user: name + processes
        ignore = @()             # programs that never count, even in a game folder
        discord = ''             # webhook address, encrypted for this Windows user
    }
    $saved = Read-JsonFile (Join-Path (Get-TuxNapHome) 'config.json')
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
        $xml.LoadXml((ConvertTo-ToastXml $Title $Text))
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
        $body = @{ embeds = @(@{ title = $Title; description = $Text; color = 0xFFC163 }); allowed_mentions = @{ parse = @() } } | ConvertTo-Json -Depth 5
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        Invoke-RestMethod (Unprotect-Text $saved) -Method Post -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body)) -TimeoutSec 10 | Out-Null
    }
    catch { $_.Exception.Message }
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

# --- Nap and wake -------------------------------------------------------------------------

function Get-NapState {
    $path = Join-Path (Get-TuxNapHome) 'nap.json'
    try { Read-JsonFile $path }
    catch {
        # Damaged, for example by a power cut. Reading it again would fail forever.
        Move-Item -LiteralPath $path -Destination "$path.broken" -Force
        Write-TuxNapLog "The list of stopped containers was damaged and is now in $path.broken"
    }
}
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

function Start-Nap($Work, [string] $Because) {
    $saved = @($Work | Select-Object name, user, containers)
    # Saved before anything stops, so the containers can be started again even after a crash.
    Write-JsonFile (Join-Path (Get-TuxNapHome) 'nap.json') ([pscustomobject]@{ since = (Get-Date).ToString('s'); because = $Because; distros = $saved })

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
    [pscustomobject]@{ napping = [bool](Get-NapState); lastSeen = Get-Date; handled = $null; wakeFailures = 0 }
}

# One check. The time and the running program are passed in, so the tests do not have to wait.
function Step-Watcher($Watcher, $Trigger, $Config, [datetime] $Now) {
    $state = Get-NapState
    # "tuxnap wake" was used. WSL then stays on until the program is closed.
    if ($Watcher.napping -and -not $state) { $Watcher.napping = $false; $Watcher.handled = 'failed' }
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
        elseif (++$Watcher.wakeFailures -lt 3) { $Watcher.lastSeen = $Now; Send-TuxNapNotice 'WSL did not wake up completely' "TuxNap tries again in $($Config.wakeAfterMinutes) minutes." }
        else {
            # Trying forever would block every later nap.
            foreach ($d in (Get-NapState).distros) { Write-TuxNapLog "Not everything started in $($d.name): $($d.containers -join ' ')" }
            Clear-NapState
            $Watcher.napping = $false; $Watcher.handled = $null; $Watcher.wakeFailures = 0
            Send-TuxNapNotice 'WSL did not wake up completely' 'TuxNap stops trying. "tuxnap log" shows the containers.'
        }
    }
    elseif ($Watcher.handled -and ($Now - $Watcher.lastSeen).TotalMinutes -ge $Config.wakeAfterMinutes) {
        if ($Config.mode -ne 'active' -and $Watcher.handled -match '\|nap\|') { Write-TuxNapLog '[simulation] WSL would wake up now' }
        $Watcher.handled = $null
    }
}

function Start-Watcher {
    $created = $false
    $mutex = New-Object Threading.Mutex($true, 'Local\TuxNap', [ref] $created)
    if (-not $created) { Write-TuxNapLog 'TuxNap is already running'; return }
    try {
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
                Step-Watcher $watcher $trigger $config (Get-Date)
            }
            catch { Write-TuxNapLog "Check failed: $_" }
            Start-Sleep -Seconds ([math]::Max(5, $config.checkSeconds))
        }
    }
    finally { $mutex.ReleaseMutex(); $mutex.Dispose() }
}

# --- Checking the computer ----------------------------------------------------------------

function Get-WslSetting([string] $Text, [string] $Name) {
    if ($Text -match "(?im)^\s*$Name\s*=\s*([^\s#]+)") { $Matches[1] }
}

function Get-ComputerCheck {
    $os = Get-CimInstance Win32_OperatingSystem
    $vm = @(Get-Process vmmemWSL, vmmem -ErrorAction SilentlyContinue)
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
