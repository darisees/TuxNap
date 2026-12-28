<#
.SYNOPSIS
Your PC needs the memory. WSL takes a nap. Run it without a command for the list.
#>
param([Parameter(Position = 0)] [string] $Command = 'help', [Parameter(Position = 1, ValueFromRemainingArguments)] [string[]] $Rest)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'src\TuxNap.psm1') -Force -DisableNameChecking
$value = ($Rest -join ' ').Trim()
trap { Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red; exit 1 }

$Help = @'
The window
  tuxnap open               see and change everything with the mouse

Look
  tuxnap status             is TuxNap on, and is WSL napping
  tuxnap log                the last things TuxNap did, with the time
  tuxnap check              memory, WSL, and Docker on this computer
  tuxnap list               every game folder and app TuxNap reacts to
  tuxnap report             copy all of this, to send test results or a bug

Choose what TuxNap reacts to
  tuxnap scan               find installed heavy apps and choose from them
  tuxnap add                choose from the programs that are open now
  tuxnap add blender.exe    or give the file name yourself
  tuxnap add-folder         find or add the folders where your games are
  tuxnap ignore tool.exe    never react to this program
  tuxnap remove NAME        undo add, add-folder, or ignore

Turn on and off
  tuxnap enable             really stop and start WSL
  tuxnap simulate           only report what would happen, stop nothing
  tuxnap nap                stop WSL now, until you wake it
  tuxnap wake               wake WSL now, without waiting for the game to close
  tuxnap stop               end TuxNap until you sign in again
  tuxnap start              start it again
  tuxnap discord            also send the notifications to a Discord channel
  tuxnap discord off        stop sending them
  tuxnap uninstall          remove TuxNap from this computer
'@

function Show-Status {
    $mode = (Get-TuxNapConfig).mode
    $state = Get-NapState
    $meaning = if ($mode -eq 'active') { 'stops WSL when a game or a chosen app opens' } else { 'only reports, stops nothing' }
    Write-Host "TuxNap $(Get-TuxNapVersion)"
    Write-Host "Mode: $mode ($meaning)"
    # The task can be missing when someone runs the script from the unpacked folder.
    if (-not (Test-WatcherRunning)) { Write-Host 'TuxNap is not watching for games right now. Start it with: tuxnap start' -ForegroundColor Yellow }
    if ($state) { Write-Host "WSL has been napping since $($state.since), $(if ($state.because -eq 'you') { 'because you asked for it' } else { "because of $($state.because)" })" } else { Write-Host 'WSL is not napping' }
}

# Returns the chosen items. Enter chooses nothing, so nothing is added by accident.
# "all" is only offered where every item is a sensible choice.
function Read-Choice([object[]] $Items, [string] $Question, [switch] $All) {
    for ($i = 0; $i -lt $Items.Count; $i++) { Write-Host ('  {0,2}. {1}' -f ($i + 1), $Items[$i].label) }
    $hint = if ($All) { 'numbers separated by commas, "all" for all of them, Enter for none' } else { 'numbers separated by commas, Enter for none' }
    foreach ($number in @(ConvertFrom-Choice (Read-Host "$Question ($hint)") $Items.Count -All:$All)) { $Items[$number - 1] }
}

function Add-GameFolder($Config, [string] $Path) {
    $folder = (Resolve-Path -LiteralPath $Path).ProviderPath.TrimEnd('\')
    $Config.gameFolders = @(@($Config.gameFolders) + $folder | Where-Object { $_ } | Sort-Object -Unique)
    Save-TuxNapConfig $Config
    Write-Host "Added folder $folder"
}

function Add-App($Config, [string] $Name, [string[]] $Processes) {
    $Config.apps = @($Config.apps | Where-Object { $_.name -ne $Name }) + [pscustomobject]@{ name = $Name; processes = @($Processes) }
    Save-TuxNapConfig $Config
    Write-Host "Added $Name ($($Processes -join ', '))"
}

# Accepts blender, blender.exe, and a full path.
function Get-FileName([string] $Text) { ($Text.Trim('"') -replace '^.*[\\/]' -replace '\.exe$') + '.exe' }

switch ($Command.ToLowerInvariant()) {
    'check' {
        $c = Get-ComputerCheck
        $wsl = 'not installed'
        if ($c.wslInstalled) { $wsl = if ($c.runningDistros) { "running: $($c.runningDistros -join ', ')" } else { 'installed, not running' } }
        $limit = if ($c.wslLimit) { $c.wslLimit } else { 'not set in .wslconfig' }
        Write-Host "Memory        $($c.totalGB) GB total, $($c.freeGB) GB free"
        Write-Host "WSL           $wsl"
        Write-Host "WSL memory    $($c.wslGB) GB in use, limit $limit"
        Write-Host "Docker        $($c.docker)"
        Write-Host "Game folders  $((Get-GameFolder (Get-TuxNapConfig)) -join ', ')"
    }
    'scan' {
        $config = Get-TuxNapConfig
        $found = @(Find-HeavyApp (Get-InstalledName) (Get-TuxNapCatalog) | Where-Object { $config.apps.name -notcontains $_.name })
        if (-not $found) { Write-Host 'No new heavy apps from the known list. Use "tuxnap add" for anything that is missing.'; break }
        Write-Host 'Installed apps that are known to be heavy:'
        $items = @($found | ForEach-Object { [pscustomobject]@{ label = $_.name; app = $_ } })
        Write-Host 'Do not choose an app that you use together with WSL, because WSL would stop while it is open.'
        foreach ($choice in @(Read-Choice $items 'Which ones should make WSL nap?' -All)) { Add-App $config $choice.app.name $choice.app.processes }
    }
    'add' {
        $config = Get-TuxNapConfig
        if ($value) {
            $file = Get-FileName $value
            Add-App $config ($file -replace '\.exe$') @($file)
            break
        }
        $items = @(Get-OpenApp | ForEach-Object { [pscustomobject]@{ label = "$($_.name) ($($_.mb) MB)"; name = $_.name } })
        if (-not $items) { Write-Host 'Open the app first, then run "tuxnap add" again.'; break }
        foreach ($choice in @(Read-Choice $items 'Which ones should make WSL nap?')) { Add-App $config $choice.name @("$($choice.name).exe") }
    }
    'add-folder' {
        $config = Get-TuxNapConfig
        if ($value) {
            $problem = Get-FolderProblem $value
            if ($problem) { throw $problem }
            Add-GameFolder $config $value
            break
        }
        Write-Host 'Every program in these folders counts as a game already:'
        $folders = @(Get-GameFolder $config)
        if ($folders) { $folders | ForEach-Object { Write-Host "  $_" } } else { Write-Host '  none yet' }
        $found = @(Find-GameFolder $config)
        if ($found) {
            Write-Host 'These folders may hold games too:'
            $items = @($found | ForEach-Object { [pscustomobject]@{ label = $_ } })
            foreach ($choice in @(Read-Choice $items 'Which ones should count?' -All)) { Add-GameFolder $config $choice.label }
        }
        while ($true) {
            $answer = "$(Read-Host 'Games in another folder? Paste its path, or press Enter to go on')".Trim().Trim('"')
            if (-not $answer) { break }
            $problem = Get-FolderProblem $answer
            if ($problem) { Write-Host $problem -ForegroundColor Yellow } else { Add-GameFolder $config $answer }
        }
    }
    'ignore' {
        if (-not $value) { throw 'Give the file name of a program, such as tool.exe. "tuxnap log" shows what TuxNap reacted to.' }
        $config = Get-TuxNapConfig
        $file = Get-FileName $value
        $config.ignore = @(@($config.ignore) + $file | Sort-Object -Unique)
        Save-TuxNapConfig $config
        Write-Host "Ignoring $file. Undo it with: tuxnap remove $file"
    }
    'remove' {
        if (-not $value) { throw 'Give the name of an app or a folder. "tuxnap list" shows them.' }
        $config = Get-TuxNapConfig
        $before = $config.apps.Count + $config.gameFolders.Count + $config.ignore.Count
        $config.apps = @($config.apps | Where-Object { $_.name -ne $value })
        $config.gameFolders = @($config.gameFolders | Where-Object { $_ -ne $value.TrimEnd('\') })
        $config.ignore = @($config.ignore | Where-Object { $_ -ne $value })
        if ($config.apps.Count + $config.gameFolders.Count + $config.ignore.Count -eq $before) { Write-Host "Not in the list: $value" }
        else { Save-TuxNapConfig $config; Write-Host "Removed $value" }
    }
    'list' {
        $config = Get-TuxNapConfig
        Write-Host 'Game folders'; Get-GameFolder $config | ForEach-Object { Write-Host "  $_" }
        Write-Host 'Games known by name'; (Get-TuxNapCatalog).games | ForEach-Object { Write-Host "  $($_.name)" }
        Write-Host 'Heavy apps you chose'
        if ($config.apps) { $config.apps | ForEach-Object { Write-Host "  $($_.name) ($($_.processes -join ', '))" } } else { Write-Host '  none' }
        if ($config.ignore) { Write-Host 'Ignored programs'; $config.ignore | ForEach-Object { Write-Host "  $_" } }
    }
    { $_ -in 'simulate', 'enable' } {
        $mode = if ($Command -eq 'enable') { 'active' } else { 'simulate' }
        Set-TuxNapSetting 'mode' $mode
        Write-Host "Mode: $mode"
        if ($mode -eq 'active') { Write-Host 'WSL will now stop when a game or a chosen app starts. Unsaved work in WSL can be lost.' }
    }
    'status' { Show-Status }
    'wake' {
        if (-not (Get-NapState)) { Write-Host 'WSL is not napping'; break }
        $problem = Stop-NapNow
        if ($problem) { throw $problem }
        Write-Host 'WSL and its containers are back'
    }
    'nap' {
        $problem = Start-ManualNap
        if ($problem) { throw $problem }
        Write-Host 'WSL is napping until you wake it with: tuxnap wake'
    }
    'open' {
        Import-Module (Join-Path $PSScriptRoot 'src\Window.psm1') -Force -DisableNameChecking
        # Started without a terminal, so a problem would otherwise not be seen by anyone.
        try { Show-TuxNapWindow }
        catch {
            Add-Type -AssemblyName System.Windows.Forms
            [void][Windows.Forms.MessageBox]::Show("The window could not be opened: $($_.Exception.Message)", 'TuxNap', 'OK', 'Error')
            throw
        }
    }
    'stop' {
        if (-not (Stop-Watcher)) { Write-Host 'TuxNap is not running'; break }
        # It first finishes what it is doing.
        for ($i = 0; $i -lt 30 -and (Test-WatcherRunning); $i++) { Start-Sleep -Milliseconds 500 }
        Write-Host 'TuxNap stops. It starts again when you sign in, or with: tuxnap start'
    }
    'start' {
        if (Test-WatcherRunning) { Write-Host 'TuxNap is already running'; break }
        Start-ScheduledTask -TaskName 'TuxNap'
        Write-Host 'TuxNap is running'
    }
    'log' {
        $log = Join-Path (Get-TuxNapHome) 'tuxnap.log'
        if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Tail 30 -Encoding UTF8 } else { Write-Host 'Nothing yet' }
    }
    'report' {
        $report = Get-TestReport
        Write-Host $report
        Write-Host ''
        try { Set-Clipboard -Value $report; Write-Host 'Copied. Paste it in the form or your email with Ctrl + V.' -ForegroundColor Green }
        catch { Write-Host 'It could not be copied. Select the text above and copy it yourself.' -ForegroundColor Yellow }
        Write-Host 'Nothing was sent. Read it first, because it shows which games you played and when.'
    }
    'discord' {
        $config = Get-TuxNapConfig
        if ($value -eq 'off') { Set-TuxNapSetting 'discord' ''; Write-Host 'Discord is off'; break }
        if ($value) { throw 'Type only "tuxnap discord". It asks for the address, so the address does not stay in the history of your terminal.' }
        Write-Host 'TuxNap can also send its notifications to a channel in Discord.'
        Write-Host 'Everyone in that channel can then see the names of your games and apps, and when you use them.'
        Write-Host ''
        Write-Host 'Leave this window open, and do this in Discord:'
        Write-Host '  1. Click the name of your server, and choose Server Settings'
        Write-Host '  2. Open Integrations, then Webhooks, and click New Webhook'
        Write-Host '  3. Click the new webhook, choose a channel, and click Copy Webhook URL'
        Write-Host '  4. Come back here, right-click once to paste, and press Enter'
        Write-Host ''
        Write-Host 'With more explanation: https://github.com/darisees/TuxNap/blob/main/docs/testing.md'
        Write-Host ''
        $url = (New-Object Management.Automation.PSCredential 'x', (Read-Host 'Webhook address (it stays hidden)' -AsSecureString)).GetNetworkCredential().Password.Trim()
        $problem = Connect-Discord $url
        if ($problem) { throw $problem }
        Write-Host 'Done. "TuxNap is connected" is in your channel now.'
        if ($config.mode -ne 'active') { Write-Host 'TuxNap only simulates now, and that is not sent to Discord. Turn it on with: tuxnap enable' }
        else { Write-Host 'The next message comes when a game or a chosen app opens.' }
    }
    'uninstall' {
        $script = Join-Path $PSScriptRoot 'uninstall.ps1'
        & $script
    }
    'run' { Start-Watcher }
    { $_ -in 'help', '-h', '--help', '/?' } {
        Show-Status
        Write-Host ''
        Write-Host $Help
    }
    default { throw "Unknown command: $Command. Type tuxnap for the list." }
}
