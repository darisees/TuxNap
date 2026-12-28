# The icon next to the clock. Start-Tray runs this in a thread of its own.
param([string] $Source, $Shared, [switch] $NoLoop)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$moon = New-Object Drawing.Icon (Join-Path $Source 'nap.ico'), ([Windows.Forms.SystemInformation]::SmallIconSize)
$sun = New-Object Drawing.Icon (Join-Path $Source 'awake.ico'), ([Windows.Forms.SystemInformation]::SmallIconSize)
$tray = New-Object Windows.Forms.NotifyIcon
$menu = New-Object Windows.Forms.ContextMenuStrip
$menu.RenderMode = 'System'; $menu.ShowImageMargin = $false; $menu.ShowCheckMargin = $true
$menu.Font = New-Object Drawing.Font 'Segoe UI', 9.75

$title = $menu.Items.Add('TuxNap'); $title.Font = New-Object Drawing.Font $menu.Font, 'Bold'
$reason = $menu.Items.Add(''); $title.Enabled = $reason.Enabled = $false
[void]$menu.Items.Add('-')
$open = $menu.Items.Add('Open TuxNap')
$switch = $menu.Items.Add('Nap now')
$simulate = $menu.Items.Add('Only simulate')
[void]$menu.Items.Add('-')
$exit = $menu.Items.Add('Exit')
$tray.ContextMenuStrip = $menu

$script:task = $null

# TuxNap itself puts what the icon shows in $Shared every few seconds. A second copy of the program for this
# thread takes about 15 MB, so it is only loaded when somebody uses the menu.
function Update-Tray([switch] $Fresh) {
    if ($Fresh) { Use-Program; $Shared.view = Get-TuxNapView }
    $view = $Shared.view
    if (-not $view) { return }
    $title.Text = $view.title; $reason.Text = $view.short
    $tray.Icon = if ($view.running) { $sun } else { $moon }
    $text = "TuxNap: $($view.title)"
    # Windows does not accept more than 63 characters here.
    $tray.Text = $text.Substring(0, [math]::Min(63, $text.Length))
    $open.Text = $view.menu['Open TuxNap']; $simulate.Text = $view.menu['Only simulate']
    $exit.Text = $view.menu[$(if ($exit.Enabled) { 'Exit' } else { 'Stopping ...' })]
    $switch.Text = $view.menu[$(if ($script:task) { 'Working on it ...' } elseif ($view.napping) { 'Wake WSL now' } else { 'Nap now' })]
    $switch.Enabled = -not $script:task -and ($view.napping -or $view.running)
    $simulate.Checked = $view.mode -ne 'active'
}

function Use-Program { if (-not (Get-Module TuxNap)) { Import-Module (Join-Path $Source 'TuxNap.psm1') -DisableNameChecking } }

$open.add_Click({ Use-Program; Start-TuxNapCommand 'open' | Out-Null })
$tray.add_MouseClick({ if ($_.Button -eq 'Left') { Use-Program; Start-TuxNapCommand 'open' | Out-Null } })
$switch.add_Click({
    Use-Program
    $wake = (Get-TuxNapView).napping
    if (-not $wake) {
        $answer = [Windows.Forms.MessageBox]::Show((Get-TuxNapText 'Everything in WSL stops, and it does not wake up by itself. Click "Wake WSL now" when you want it back. Save your work first. Stop WSL now?'), 'TuxNap', 'YesNo', 'Warning', 'Button2')
        if ($answer -ne 'Yes') { return }
    }
    $script:task = Start-TuxNapCommand $(if ($wake) { 'wake' } else { 'nap' })
    Update-Tray
})
$simulate.add_Click({
    Use-Program
    $config = Get-TuxNapConfig
    $config.mode = if ($config.mode -eq 'active') { 'simulate' } else { 'active' }
    Save-TuxNapConfig $config
    Update-Tray -Fresh
})
$exit.add_Click({ Use-Program; Stop-Watcher | Out-Null; $exit.Enabled = $false; Update-Tray })
$menu.add_Opening({ try { Update-Tray } catch { Write-Verbose "$_" } })

$timer = New-Object Windows.Forms.Timer
$timer.Interval = 1000
$timer.add_Tick({
    if ($Shared.quit) { $timer.Stop(); $tray.Visible = $false; [Windows.Forms.Application]::ExitThread(); return }
    try {
        if ($script:task -and $script:task.HasExited) {
            $said = $script:task.StandardOutput.ReadToEnd()
            $failed = $script:task.ExitCode -ne 0
            $script:task.Dispose(); $script:task = $null; Update-Tray -Fresh
            if ($failed) { Send-TuxNapNotice 'That did not work' (Get-CommandError $said) -LocalOnly }
        }
        Update-Tray
    }
    catch { Write-Verbose "$_" }
})

if ($NoLoop) { return }
Update-Tray
$tray.Visible = $true
$timer.Start()
[Windows.Forms.Application]::Run()
$timer.Dispose(); $tray.Dispose(); $menu.Dispose()
