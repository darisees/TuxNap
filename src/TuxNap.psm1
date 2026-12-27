# TuxNap: puts WSL to sleep while a game or a heavy app is running, and wakes it afterwards.
# Runs on Windows PowerShell 5.1. It only reads the process list. It never touches another
# program's memory, and it never needs administrator rights.

$env:WSL_UTF8 = 1

# Helpers that live in game folders but are not games themselves.
$script:NotAGame = 'wallpaper|anticheat|install|setup|redist|crash|unins|overlay|launcher|patcher|webhelper|cleanup|touchup|vconsole|^settings$|^steam'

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
    }
    $saved = Read-JsonFile (Join-Path (Get-TuxNapHome) 'config.json')
    if ($saved) {
        foreach ($p in $saved.PSObject.Properties) {
            if ($config.PSObject.Properties[$p.Name]) { $config.($p.Name) = $p.Value }
        }
    }
    $config.gameFolders = @($config.gameFolders | Where-Object { $_ })
    $config.apps = @($config.apps | Where-Object { $_ })
    $config
}

function Save-TuxNapConfig($Config) { Write-JsonFile (Join-Path (Get-TuxNapHome) 'config.json') $Config }

function Get-TuxNapCatalog { Read-JsonFile (Join-Path $PSScriptRoot 'catalog.json') }

function Write-TuxNapLog([string] $Message) {
    $line = '{0:yyyy-MM-dd HH:mm:ss} {1}' -f (Get-Date), $Message
    Write-Host $line
    $path = Join-Path (Get-TuxNapHome) 'tuxnap.log'
    $folder = Split-Path $path -Parent
    if (-not (Test-Path -LiteralPath $folder)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
    if ((Test-Path -LiteralPath $path) -and (Get-Item -LiteralPath $path).Length -gt 1MB) {
        Move-Item -LiteralPath $path -Destination "$path.old" -Force
    }
    Add-Content -LiteralPath $path -Value $line -Encoding UTF8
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
        Join-Path ($m.Groups[1].Value -replace '\\\\', '\') 'steamapps\common'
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
    $all = @(Get-SteamFolder) + @(Get-EpicFolder) + @(Get-RiotFolder) + @($Config.gameFolders)
    $all | Where-Object { $_ -and (Test-Path -LiteralPath $_) } |
        ForEach-Object { $_.TrimEnd('\') + '\' } | Sort-Object -Unique
}

function Get-GameFileName([string[]] $Folders) {
    # Windows hides the path of some protected games, so their file names are the fallback.
    if (-not $Folders) { return }
    Get-ChildItem -LiteralPath $Folders -Recurse -Depth 6 -Filter *.exe -ErrorAction SilentlyContinue |
        Where-Object { $_.BaseName -notmatch $script:NotAGame } | Select-Object -ExpandProperty Name -Unique
}

function Get-InstalledName {
    $keys = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
    Get-ItemProperty $keys -ErrorAction SilentlyContinue | Where-Object DisplayName |
        Select-Object -ExpandProperty DisplayName -Unique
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
        $base = $p.Name -replace '\.exe$'
        foreach ($entry in $Catalog.games) {
            if ($entry.processes -contains $p.Name) { return [pscustomobject]@{ kind = 'game'; name = $entry.name; process = $p.Name } }
        }
        foreach ($entry in $Config.apps) {
            if ($entry.processes -contains $p.Name) { return [pscustomobject]@{ kind = 'app'; name = $entry.name; process = $p.Name } }
        }
        if ($base -match $script:NotAGame) { continue }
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

function Test-WslInstalled { [bool](Get-Command wsl.exe -ErrorAction SilentlyContinue) }

function Get-RunningDistro {
    $r = Invoke-Wsl @('--list', '--running', '--quiet')
    if ($r.code -eq 0) { $r.lines }
}

# Terminals and VS Code keep a wsl.exe process open on the Windows side for as long as they are
# connected. Looking inside Linux is not reliable, because WSL keeps a login shell of its own there.
function Get-WslConnection {
    $all = Get-CimInstance Win32_Process -Property Name, ProcessId, ParentProcessId
    Get-ConnectionOwner @($all | Where-Object { $_.Name -ne 'bash.exe' -or (Test-WslBash $_.ProcessId) })
}

# Names the program behind each connection. wsl.exe starts a second wsl.exe, so that one is skipped.
function Get-ConnectionOwner($Processes) {
    $clients = 'wsl.exe', 'ubuntu.exe', 'bash.exe'
    $byId = @{}
    foreach ($p in $Processes) { $byId[[int]$p.ProcessId] = $p }
    $owners = foreach ($p in $Processes) {
        if ($clients -notcontains $p.Name) { continue }
        $parent = $byId[[int]$p.ParentProcessId]
        if ($parent -and $clients -contains $parent.Name) { continue }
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

function Get-RunningContainer([string] $Distro) {
    # Exit code 0 with no lines means Docker is there but idle. Any other code means no usable Docker.
    $r = Invoke-Wsl @('-d', $Distro, '--exec', 'docker', 'ps', '--quiet', '--no-trunc')
    if ($r.code -eq 0) { $r.lines }
}

# --- Nap and wake -------------------------------------------------------------------------

function Get-NapState { Read-JsonFile (Join-Path (Get-TuxNapHome) 'nap.json') }
function Clear-NapState { Remove-Item -LiteralPath (Join-Path (Get-TuxNapHome) 'nap.json') -Force -ErrorAction SilentlyContinue }

# Decides what to do before anything is stopped: 'nap', 'busy', 'unsupported', or 'off'.
function Get-NapPlan {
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

function Start-Nap($Plan, [string] $Because) {
    $saved = @(foreach ($d in $Plan.distros) { [pscustomobject]@{ name = $d; containers = @(Get-RunningContainer $d) } })
    # Saved before anything stops, so the containers can be started again even after a crash.
    Write-JsonFile (Join-Path (Get-TuxNapHome) 'nap.json') ([pscustomobject]@{ since = (Get-Date).ToString('s'); because = $Because; distros = $saved })

    foreach ($d in $saved) {
        if (-not $d.containers) { continue }
        $r = Invoke-Wsl (@('-d', $d.name, '--exec', 'docker', 'stop') + $d.containers)
        if ($r.code -ne 0) {
            Write-TuxNapLog "Containers in $($d.name) did not stop cleanly, so WSL stays on"
            Stop-Nap | Out-Null
            return $false
        }
    }
    # Someone may have opened a terminal while the containers were stopping.
    $connected = @(Get-WslConnection)
    if ($connected) {
        Write-TuxNapLog "WSL is now in use by: $($connected -join ', '), so it stays on"
        Stop-Nap | Out-Null
        return $false
    }
    if ((Invoke-Wsl @('--shutdown')).code -eq 0) { return $true }
    Write-TuxNapLog 'WSL did not shut down, so its containers are started again'
    Stop-Nap | Out-Null
    $false
}

# Starts the distros and exactly the containers that were running before the nap.
function Stop-Nap {
    $state = Get-NapState
    if (-not $state) { return $true }
    $ok = $true
    foreach ($d in $state.distros) {
        if ((Invoke-Wsl @('-d', $d.name, '--exec', '/bin/true')).code -ne 0) { $ok = $false; continue }
        $containers = @($d.containers | Where-Object { $_ })
        if (-not $containers) { continue }
        $started = $false
        foreach ($try in 1..12) {
            # Docker needs a few seconds after the distro starts.
            if ((Invoke-Wsl (@('-d', $d.name, '--exec', 'docker', 'start') + $containers)).code -eq 0) { $started = $true; break }
            Start-Sleep -Seconds 5
        }
        if (-not $started) { $ok = $false }
    }
    if ($ok) { Clear-NapState }
    $ok
}

# --- The watcher --------------------------------------------------------------------------

function New-Watcher {
    [pscustomobject]@{ napping = [bool](Get-NapState); lastSeen = Get-Date; handled = $null }
}

# One check. The time and the running program are passed in, so the tests do not have to wait.
function Step-Watcher($Watcher, $Trigger, $Config, [datetime] $Now) {
    if ($Trigger) {
        $Watcher.lastSeen = $Now
        # After a failed nap, wait until the program is closed. Trying again and again would
        # stop and start the containers in a loop.
        if ($Watcher.napping -or $Watcher.handled -eq 'failed') { return }
        $plan = Get-NapPlan
        # The same situation is reported once, not on every check.
        $situation = "$($Trigger.name)|$($plan.action)|$($plan.reason)"
        $repeated = $Watcher.handled -eq $situation
        $Watcher.handled = $situation

        if ($plan.action -ne 'nap') {
            if (-not $repeated) { Write-TuxNapLog "$($Trigger.name) is running. Nothing was stopped: $($plan.reason)" }
            return
        }
        if ($Config.mode -ne 'active') {
            if (-not $repeated) { Write-TuxNapLog "[simulation] $($Trigger.name) is running. WSL ($($plan.distros -join ', ')) would nap now" }
            return
        }
        Write-TuxNapLog "$($Trigger.name) is running. WSL takes a nap"
        if (Start-Nap $plan $Trigger.name) { $Watcher.napping = $true; Write-TuxNapLog 'WSL is asleep' }
        else { $Watcher.handled = 'failed' }
        return
    }

    if ($Watcher.napping) {
        if (($Now - $Watcher.lastSeen).TotalMinutes -lt $Config.wakeAfterMinutes) { return }
        Write-TuxNapLog 'Nothing heavy is running. WSL wakes up'
        if (Stop-Nap) { $Watcher.napping = $false; $Watcher.handled = $null; Write-TuxNapLog 'WSL and its containers are back' }
        else { $Watcher.lastSeen = $Now; Write-TuxNapLog 'WSL did not wake up completely, trying again later' }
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
        Write-TuxNapLog "TuxNap started in $((Get-TuxNapConfig).mode) mode"
        while ($true) {
            try {
                # Read again every time, so changes made with the commands work without a restart.
                $config = Get-TuxNapConfig
                if (((Get-Date) - $scanned).TotalHours -ge 6) {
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
            $r = Invoke-Wsl @('-d', $d, '--exec', 'docker', 'ps', '--quiet')
            if ($r.code -eq 0) { $docker = "in $d, $($r.lines.Count) containers running" }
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

Export-ModuleMember -Function *
