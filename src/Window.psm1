# The window of TuxNap. It runs in a process of its own, so its memory is free again after closing it.
# It only changes the settings. Stopping and waking WSL is done by the same commands as in the terminal.

$ErrorActionPreference = 'Stop'
$script:ui = @{}          # every named element of Window.xaml
$script:handlers = @{}
$script:jobs = @()
$script:guide = @{
    en = 'https://github.com/darisees/TuxNap/blob/main/docs/testing.md#part-3-discord-notifications-optional'
    id = 'https://github.com/darisees/TuxNap/blob/main/docs/uji-coba.md#bagian-3-notifikasi-discord-opsional'
}

function New-TuxNapWindow {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
    # These simple pages do not need the graphics card, and its driver would take more memory than the window itself.
    [Windows.Media.RenderOptions]::ProcessRenderMode = 'SoftwareOnly'
    $xaml = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Window.xaml'))
    $window = [Windows.Markup.XamlReader]::Parse($xaml)
    $script:ui = @{ Window = $window }; $script:handlers = @{}; $script:jobs = @(); $script:command = $null
    $script:counted = ''; $script:folders = @(); $script:messageUntil = [datetime]::MinValue; $script:ticks = 0
    foreach ($m in [regex]::Matches($xaml, '(?<!<Setter[^>]*)\sx:Name="(\w+)"')) {
        $element = $window.FindName($m.Groups[1].Value)
        if ($element) { $script:ui[$m.Groups[1].Value] = $element }
    }
    $icon = New-Object Windows.Media.Imaging.BitmapImage
    $icon.BeginInit(); $icon.CacheOption = 'OnLoad'; $icon.UriSource = [Uri](Join-Path $PSScriptRoot 'nap.ico'); $icon.EndInit()
    $window.Icon = $icon; $ui.Logo.Source = $icon
    $ui.Version.Text = "TuxNap $(Get-TuxNapVersion)"
    $script:labels = @(Get-Label $window)
    foreach ($code in 'EN', 'ID') { Add-Handler $ui["Lang$code"] 'Click' { param($s) Set-TuxNapSetting 'language' $s.Tag; Set-WindowLanguage $s.Tag; Show-Page $script:page } }
    Set-WindowLanguage (Get-TuxNapConfig).language

    Add-Handler $ui.Close 'Click' { $ui.Window.Close() }
    Add-Handler $ui.Minimize 'Click' { $ui.Window.WindowState = 'Minimized' }
    foreach ($page in 'Home', 'Games', 'Apps', 'Discord', 'History') { Add-Handler $ui["Nav$page"] 'Checked' { param($s) Show-Page $s.Tag } }

    Add-Handler $ui.Start 'Click' { Start-ScheduledTask -TaskName 'TuxNap'; Show-Message 'TuxNap is starting.' }
    Add-Handler $ui.Mode 'Click' { param($s) Set-TuxNapSetting 'mode' $(if ($s.IsChecked) { 'active' } else { 'simulate' }); Update-Home }
    Add-Handler $ui.Custom 'KeyDown' { param($s, $e) if ($e.Key -eq 'Return') { Set-CustomMinutes } }
    Add-Handler $ui.Custom 'LostFocus' { Set-CustomMinutes }
    Add-Handler $ui.Wake 'Click' { Start-Command 'wake' 'WSL is waking up. This can take a minute.' }
    Add-Handler $ui.Nap 'Click' { $ui.Actions.Visibility = 'Collapsed'; $ui.Confirm.Visibility = 'Visible'; [void]$ui.ConfirmNo.Focus() }
    Add-Handler $ui.ConfirmNo 'Click' { Hide-Confirm }
    Add-Handler $ui.ConfirmYes 'Click' { Hide-Confirm; Start-Command 'nap' 'The containers and WSL are stopping.' }
    Add-Handler $ui.Report 'Click' {
        $ui.Report.IsEnabled = $false; Show-Message 'Making the report ...'
        Start-Question 'try { Get-TestReport } catch { "" }' '' { param($report) $ui.Report.IsEnabled = $true; Copy-Report $report }
    }

    Add-Handler $ui.AddFolder 'Click' {
        Add-Type -AssemblyName System.Windows.Forms
        $dialog = New-Object Windows.Forms.FolderBrowserDialog
        $dialog.Description = T 'Choose a folder that only holds games'; $dialog.ShowNewFolderButton = $false
        try { if ($dialog.ShowDialog() -eq 'OK') { Add-Folder $dialog.SelectedPath } } finally { $dialog.Dispose() }
    }
    Add-Handler $ui.AddApp 'Click' { Show-OpenApp }
    Add-Handler $ui.AddFile 'Click' {
        $dialog = New-Object Microsoft.Win32.OpenFileDialog
        $dialog.Filter = 'Programs (*.exe)|*.exe'; $dialog.Title = T 'Choose the program'
        if ($dialog.ShowDialog($ui.Window)) { $file = [IO.Path]::GetFileName($dialog.FileName); Set-App ($file -replace '\.exe$') @($file) $true; Show-Page 'Apps' }
    }

    Add-Handler $ui.Connect 'Click' {
        $ui.Connect.IsEnabled = $false; Show-Message 'Sending a test message ...'
        Start-Question 'Connect-Discord $value' $ui.Url.Password.Trim() {
            param($problem)
            $ui.Connect.IsEnabled = $true; $ui.Url.Clear(); Update-Discord
            Show-Message $(if ($problem) { "$problem" } else { 'Connected. "TuxNap is connected" is in your channel now.' })
        }
    }
    Add-Handler $ui.Disconnect 'Click' { Set-TuxNapSetting 'discord' ''; Update-Discord; Show-Message 'Discord is off.' }
    Add-Handler $ui.SendTest 'Click' {
        Start-Question 'Send-DiscordMessage "This is a test" "TuxNap can reach this channel."' '' {
            param($problem) Show-Message $(if ($problem) { "Discord did not accept it: $problem" } else { 'Sent. It is in your channel now.' })
        }
    }
    Add-Handler $ui.Guide 'Click' { Start-Process $script:guide[$script:language] }
    $ui.NavHome.IsChecked = $true
    $window
}

# --- Language -----------------------------------------------------------------------------

function T([string] $Text) { Get-TuxNapText $Text $script:language }

# Every fixed text of Window.xaml, so it can be replaced as often as the language changes.
function Get-Label($Element) {
    if ($Element -is [Windows.Controls.TextBlock] -and $Element.Text) { [pscustomobject]@{ element = $Element; property = [Windows.Controls.TextBlock]::TextProperty; text = $Element.Text } }
    if ($Element -is [Windows.Controls.ContentControl] -and $Element.Content -is [string]) { [pscustomobject]@{ element = $Element; property = [Windows.Controls.ContentControl]::ContentProperty; text = $Element.Content } }
    if ($Element.ToolTip -is [string]) { [pscustomobject]@{ element = $Element; property = [Windows.FrameworkElement]::ToolTipProperty; text = $Element.ToolTip } }
    $name = [Windows.Automation.AutomationProperties]::GetName($Element)
    if ($name) { [pscustomobject]@{ element = $Element; property = [Windows.Automation.AutomationProperties]::NameProperty; text = $name } }
    foreach ($child in [Windows.LogicalTreeHelper]::GetChildren($Element)) { if ($child -is [Windows.FrameworkElement]) { Get-Label $child } }
}

function Set-WindowLanguage([string] $Language) {
    $script:language = $Language
    foreach ($label in $script:labels) { $label.element.SetValue($label.property, (T $label.text)) }
    $ui.LangEN.IsChecked = $Language -ne 'id'; $ui.LangID.IsChecked = $Language -eq 'id'
    $ui.Minutes.Tag = $null; $script:counted = ''; $ui.Message.Visibility = 'Collapsed'
}

# --- Small helpers ------------------------------------------------------------------------

# An error in a handler becomes a message in the window. Without this it would close the window.
function Add-Handler($Element, [string] $Event, [scriptblock] $Body) {
    $script:handlers["$($Element.Name).$Event"] = $Body
    $Element."add_$Event"({ param($s, $e) Invoke-Handler $s $e.RoutedEvent.Name $e })
}
function Invoke-Handler($Element, [string] $Event, $Details) {
    try { & $script:handlers["$($Element.Name).$Event"] $Element $Details } catch { Show-Message "That did not work: $($_.Exception.Message)" }
}

function Show-Message([string] $Text) {
    $Text = T $Text
    $ui.MessageText.Text = $Text; $ui.Message.Visibility = 'Visible'
    $script:messageUntil = (Get-Date).AddSeconds([math]::Max(5, $Text.Length / 14))
}

function Copy-Report([string] $Report) {
    if (-not $Report) { throw 'The report could not be made. Try it again' }
    [Windows.Clipboard]::SetText($Report)
    Show-Message 'Copied. Paste it with Ctrl + V. Read it before you send it, because it shows which games you played and when.'
}

function Hide-Confirm { $ui.Confirm.Visibility = 'Collapsed'; $ui.Actions.Visibility = 'Visible' }

# Questions that take a while run on another thread. $value is the only thing they get.
function Start-Question([string] $Code, [string] $Value, [scriptblock] $Done) {
    $shell = [powershell]::Create()
    [void]$shell.AddScript("param(`$source, `$value) `$ErrorActionPreference = 'Stop'; Import-Module (Join-Path `$source 'TuxNap.psm1') -DisableNameChecking; $Code").AddArgument($PSScriptRoot).AddArgument($Value)
    $script:jobs += [pscustomobject]@{ shell = $shell; handle = $shell.BeginInvoke(); done = $Done }
}

function Start-Command([string] $Name, [string] $Text) {
    if ($script:command) { return }
    $script:command = Start-TuxNapCommand $Name
    Show-Message $Text; Update-Home
}

# Runs twice a second.
function Update-Window {
    foreach ($job in @($script:jobs | Where-Object { $_.handle.IsCompleted })) {
        $script:jobs = @($script:jobs | Where-Object { $_ -ne $job })
        try { & $job.done ($job.shell.EndInvoke($job.handle) | Select-Object -Last 1) } catch { Show-Message "That did not work: $($_.Exception.GetBaseException().Message)" }
        $job.shell.Dispose()
    }
    if ($script:command -and $script:command.HasExited) {
        $said = $script:command.StandardOutput.ReadToEnd(); $failed = $script:command.ExitCode -ne 0
        $script:command.Dispose(); $script:command = $null
        Show-Message $(if ($failed) { Get-CommandError $said } else { 'Done.' })
        $script:counted = ''; Update-Home
    }
    if ($ui.Message.Visibility -eq 'Visible' -and (Get-Date) -gt $script:messageUntil) { $ui.Message.Visibility = 'Collapsed' }
    if ($script:ticks++ % 6 -eq 0 -and $ui.Home.Visibility -eq 'Visible' -and $ui.Window.WindowState -ne 'Minimized') { Update-Home }
}

function New-Text([string] $Text, [string] $Style) {
    $t = New-Object Windows.Controls.TextBlock
    $t.Text = T $Text; $t.TextWrapping = 'Wrap'; $t.VerticalAlignment = 'Center'
    if ($Style) { $t.Style = $ui.Window.FindResource($Style) }
    $t
}

# One line in a card: something on the left, and optionally a label or a button on the right.
function Add-Row($Panel, $Left, $Right, [int] $Space = 3) {
    $row = New-Object Windows.Controls.DockPanel
    $row.MinHeight = 34; $row.Margin = "0,$Space"
    if ($Right -is [string] -and $Right) {
        $tag = New-Object Windows.Controls.Border
        $tag.Background = '#33276F'; $tag.CornerRadius = 9; $tag.Padding = '9,2'; $tag.Margin = '10,0,0,0'; $tag.VerticalAlignment = 'Center'
        $tag.Child = New-Text $Right 'Small'; $Right = $tag
    }
    if ($Right) { [Windows.Controls.DockPanel]::SetDock($Right, 'Right'); [void]$row.Children.Add($Right) }
    [void]$row.Children.Add($Left)
    if ($Panel.Children.Count) {
        $line = New-Object Windows.Controls.Border
        $line.BorderBrush = '#2F2563'; $line.BorderThickness = '0,1,0,0'; $line.Child = $row; $row = $line
    }
    [void]$Panel.Children.Add($row)
}

function New-Choice([string] $Kind, [string] $Text, [bool] $Checked, $Tag, [scriptblock] $Body) {
    $box = New-Object Windows.Controls.CheckBox
    $box.Name = $Kind; $box.Content = New-Text $Text; $box.IsChecked = $Checked; $box.Tag = $Tag
    [Windows.Automation.AutomationProperties]::SetName($box, $Text)
    Add-Handler $box 'Click' $Body
    $box
}

# --- Pages --------------------------------------------------------------------------------

function Show-Page([string] $Name) {
    foreach ($page in 'Home', 'Games', 'Apps', 'Discord', 'History') { $ui[$page].Visibility = if ($page -eq $Name) { 'Visible' } else { 'Collapsed' } }
    $script:page = $Name
    $ui.Scroll.ScrollToTop()
    & "Update-$Name"
}

function Set-CustomMinutes {
    $text = $ui.Custom.Text.Trim(); $minutes = 0
    if (-not $text -or $text -eq "$((Get-TuxNapConfig).wakeAfterMinutes)") { return }
    if ([int]::TryParse($text, [ref] $minutes) -and $minutes -ge 1 -and $minutes -le 1440) {
        Set-TuxNapSetting 'wakeAfterMinutes' $minutes; Show-Message "Saved. WSL wakes up $minutes minutes after you close the game or app."
    }
    else { Show-Message 'Type a whole number of minutes, from 1 to 1440 (1 day).'; $ui.Minutes.Tag = $null }
    Update-Home
}

function Update-Home {
    $view = Get-TuxNapView
    $busy = [bool]$script:command
    $ui.Title.Text = $view.title; $ui.Text.Text = $view.text
    $ui.Stopped.Visibility = if ($view.watching) { 'Collapsed' } else { 'Visible' }
    $culture = [Globalization.CultureInfo]::InvariantCulture
    $ui.Free.Text = ((Get-CimInstance Win32_OperatingSystem -Property FreePhysicalMemory).FreePhysicalMemory / 1MB).ToString('0.0', $culture) + ' GB'
    $ui.Uses.Text = ((Get-WslProcess | ForEach-Object WorkingSet64 | Measure-Object -Sum).Sum / 1GB).ToString('0.0', $culture) + ' GB'

    $ui.CountLabel.Text = T $(if ($view.napping) { 'Containers waiting' } else { 'Containers running' })
    if ($view.napping -or -not $view.running) { $ui.Count.Text = "$($view.waiting)"; $script:counted = '' }
    elseif ($script:counted -ne $view.title -and -not $busy) {
        # Asked once, not on every refresh, because each question starts wsl.exe.
        $script:counted = $view.title
        Start-Question 'Get-ContainerCount' '' { param($count) if (-not (Get-TuxNapView).napping) { $ui.Count.Text = if ($null -eq $count) { '-' } else { "$count" } } }
    }
    $ui.Mode.IsChecked = $view.mode -eq 'active'
    $ui.ModeText.Text = T $(if ($view.mode -eq 'active') { 'WSL stops when a game or a chosen app opens. Save your work in WSL first.' } else { 'Off, so nothing is stopped yet. Check Games and Heavy apps first, and then switch this on.' })
    $ui.Wake.Visibility = if ($view.napping) { 'Visible' } else { 'Collapsed' }
    $ui.Nap.Visibility = if (-not $view.napping -and $view.running) { 'Visible' } else { 'Collapsed' }
    $ui.NapHint.Visibility = $ui.Nap.Visibility
    $ui.Wake.IsEnabled = $ui.Nap.IsEnabled = -not $busy
    if ($view.napping -or $busy) { Hide-Confirm }

    $minutes = [int](Get-TuxNapConfig).wakeAfterMinutes
    if ($ui.Minutes.Tag -ne $minutes) {
        $ui.Minutes.Tag = $minutes; $ui.Minutes.Children.Clear()
        foreach ($m in 2, 5, 10, 30) {
            $pill = New-Object Windows.Controls.RadioButton
            $pill.Name = 'Minute'; $pill.GroupName = 'minutes'; $pill.Content = "$m"; $pill.Tag = $m; $pill.Style = $ui.Window.FindResource('Pill'); $pill.IsChecked = $m -eq $minutes
            [Windows.Automation.AutomationProperties]::SetName($pill, (T "$m minutes"))
            Add-Handler $pill 'Click' { param($s) Set-TuxNapSetting 'wakeAfterMinutes' $s.Tag; Update-Home }
            [void]$ui.Minutes.Children.Add($pill)
        }
        $other = $minutes -notin 2, 5, 10, 30
        $ui.Custom.Text = if ($other) { "$minutes" } else { '' }
        $ui.CustomBox.BorderBrush = if ($other) { '#FFC163' } else { '#372B70' }
    }
}

function Update-Games {
    $config = Get-TuxNapConfig
    $ui.Stores.Children.Clear(); $ui.Folders.Children.Clear()
    foreach ($store in @{ name = 'Steam'; find = 'Get-SteamFolder' }, @{ name = 'Epic Games'; find = 'Get-EpicFolder' }, @{ name = 'Riot Games'; find = 'Get-RiotFolder' }) {
        $found = @(try { & $store.find } catch { Write-Verbose "$_" }) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }
        foreach ($folder in $found) { Add-Row $ui.Stores (New-Text $folder.TrimEnd('\')) $store.name }
    }
    if (-not $ui.Stores.Children.Count) { Add-Row $ui.Stores (New-Text 'No games from Steam, Epic Games, or Riot Games were found.' 'Small') }
    # A folder that was just switched off stays in the list, so a wrong click can be undone.
    $suggested = @(Find-GameFolder $config)
    $script:folders = @($script:folders + $config.gameFolders + $suggested | Sort-Object -Unique)
    foreach ($folder in $script:folders) {
        $box = New-Choice 'Folder' $folder ($config.gameFolders -contains $folder) $folder {
            param($s)
            if ($s.IsChecked) { Add-Folder $s.Tag } else { Set-TuxNapSetting 'gameFolders' @((Get-TuxNapConfig).gameFolders | Where-Object { $_ -ne $s.Tag }) }
        }
        Add-Row $ui.Folders $box $(if ($config.gameFolders -notcontains $folder) { 'suggested' })
    }
    if (-not $script:folders) { Add-Row $ui.Folders (New-Text 'None yet. Games in another place are only noticed after you choose their folder.' 'Small') }
    $ui.Known.Text = T "Noticed in any folder: $((Get-TuxNapCatalog).games.name -join ', ')."
}

function Add-Folder([string] $Path) {
    $problem = Get-FolderProblem $Path
    if ($problem) { Show-Message $problem }
    else { Set-TuxNapSetting 'gameFolders' @(@((Get-TuxNapConfig).gameFolders) + $Path.TrimEnd('\') | Sort-Object -Unique) }
    Update-Games
}

function Set-App([string] $Name, [string[]] $Processes, [bool] $Chosen) {
    $apps = @((Get-TuxNapConfig).apps | Where-Object { $_.name -ne $Name })
    if ($Chosen) { $apps += [pscustomobject]@{ name = $Name; processes = @($Processes) } }
    Set-TuxNapSetting 'apps' $apps
}

function Update-Apps {
    $chosen = @((Get-TuxNapConfig).apps)
    $ui.AppList.Children.Clear(); $ui.OpenApps.Visibility = 'Collapsed'; $ui.AddApp.Visibility = 'Visible'
    $installed = @(Find-HeavyApp (Get-InstalledName) (Get-TuxNapCatalog) | Where-Object { $chosen.name -notcontains $_.name })
    foreach ($app in $chosen + $installed) {
        $box = New-Choice 'App' $app.name ($chosen.name -contains $app.name) $app { param($s) Set-App $s.Tag.name $s.Tag.processes $s.IsChecked }
        Add-Row $ui.AppList $box "$($app.processes -join ', ')"
    }
    if (-not $ui.AppList.Children.Count) { Add-Row $ui.AppList (New-Text 'No heavy apps from the known list were found. You can add any other app.' 'Small') }
}

function Show-OpenApp {
    $chosen = @((Get-TuxNapConfig).apps.processes)
    $ui.OpenList.Children.Clear(); $ui.OpenApps.Visibility = 'Visible'; $ui.AddApp.Visibility = 'Collapsed'
    foreach ($app in @(Get-OpenApp | Where-Object { $chosen -notcontains "$($_.name).exe" })) {
        $box = New-Choice 'OpenApp' $app.name $false $app.name { param($s) Set-App $s.Tag @("$($s.Tag).exe") $s.IsChecked }
        Add-Row $ui.OpenList $box "$($app.mb) MB"
    }
}

function Update-Discord {
    $on = [bool](Get-TuxNapConfig).discord
    $ui.DiscordText.Text = T $(if ($on) { 'Connected. The notifications also go to your channel.' } else { 'Optional. Get the notifications on your phone too.' })
    foreach ($name in 'DiscordInput', 'Connect', 'Guide') { $ui[$name].Visibility = if ($on) { 'Collapsed' } else { 'Visible' } }
    foreach ($name in 'Disconnect', 'SendTest') { $ui[$name].Visibility = if ($on) { 'Visible' } else { 'Collapsed' } }
}

function Update-History {
    $ui.Lines.Children.Clear()
    $path = Join-Path (Get-TuxNapHome) 'tuxnap.log'
    $lines = @(if (Test-Path -LiteralPath $path) { Get-Content -LiteralPath $path -Tail 40 -Encoding UTF8 })
    [array]::Reverse($lines)
    foreach ($line in $lines) {
        if ($line -match '^(\d{4}-\d\d-\d\d) (\d\d:\d\d):\d\d (.+)$') { Add-Row $ui.Lines (New-Text $Matches[3]) "$($Matches[1]) $($Matches[2])" 10 }
    }
    if (-not $ui.Lines.Children.Count) { Add-Row $ui.Lines (New-Text 'Nothing yet.' 'Small') }
}

# --- Opening it ---------------------------------------------------------------------------

function Show-TuxNapWindow {
    # A second start brings the open window to the front.
    $first = $false
    $show = New-Object Threading.EventWaitHandle($false, 'AutoReset', 'Local\TuxNapWindow', [ref] $first)
    if (-not $first) { [void]$show.Set(); $show.Dispose(); return }
    try {
        $window = New-TuxNapWindow
        $script:show = $show
        $timer = New-Object Windows.Threading.DispatcherTimer
        $timer.Interval = [TimeSpan]::FromMilliseconds(500)
        $timer.add_Tick({
            try {
                if ($script:show.WaitOne(0)) { $ui.Window.WindowState = 'Normal'; Show-InFront }
                Update-Window
            }
            catch { Show-Message "That did not work: $($_.Exception.Message)" }
        })
        $window.add_Loaded({ Show-InFront })
        $timer.Start()
        [void]$window.ShowDialog()
        $timer.Stop()
    }
    finally { $show.Dispose() }
}

function Show-InFront { $ui.Window.Topmost = $true; [void]$ui.Window.Activate(); $ui.Window.Topmost = $false }

Export-ModuleMember -Function *
