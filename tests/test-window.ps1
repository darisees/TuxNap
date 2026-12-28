# Opens the window and the menu of the icon for real, outside the visible screen, and clicks through them.
# WSL is not touched, and the settings live in a temporary folder.
param([string] $Pictures)   # a folder for a picture of every page

$ErrorActionPreference = 'Stop'
$env:TUXNAP_HOME = Join-Path ([IO.Path]::GetTempPath()) "tuxnap-window-$PID"
$source = Join-Path (Split-Path $PSScriptRoot -Parent) 'src'
Import-Module "$source\TuxNap.psm1" -Force -DisableNameChecking
Import-Module "$source\Window.psm1" -Force -DisableNameChecking
$script:failed = 0
function Check([string] $Name, [bool] $Ok) { if ($Ok) { Write-Host "ok    $Name" } else { $script:failed++; Write-Host "FAIL  $Name" -ForegroundColor Red } }
function Item([string] $Name) { $window.FindName($Name) }
function Click($Element) {
    if ($Element -is [Windows.Controls.Primitives.ToggleButton]) { $Element.IsChecked = -not $Element.IsChecked }
    $Element.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
}
function Wait([double] $Seconds) {
    $script:frame = New-Object Windows.Threading.DispatcherFrame; $script:end = (Get-Date).AddSeconds($Seconds)
    $timer = New-Object Windows.Threading.DispatcherTimer; $timer.Interval = [TimeSpan]::FromMilliseconds(100)
    $timer.add_Tick({ Update-Window; if ((Get-Date) -gt $script:end) { $script:frame.Continue = $false } })
    $timer.Start(); [Windows.Threading.Dispatcher]::PushFrame($script:frame); $timer.Stop()
}
function Find-Box($Panel, [string] $Tag) {
    foreach ($row in $Panel.Children) {
        $line = if ($row -is [Windows.Controls.Border]) { $row.Child } else { $row }
        foreach ($c in $line.Children) { if ($c -is [Windows.Controls.CheckBox] -and ("$($c.Tag)" -eq $Tag -or $c.Tag.name -eq $Tag)) { return $c } }
    }
}
function Picture([string] $Name) {
    if (-not $Pictures) { return }
    Wait 0.3
    $bitmap = New-Object Windows.Media.Imaging.RenderTargetBitmap 1200, 870, 144, 144, ([Windows.Media.PixelFormats]::Pbgra32)
    $bitmap.Render($window)
    $encoder = New-Object Windows.Media.Imaging.PngBitmapEncoder
    $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $file = [IO.File]::Create((Join-Path $Pictures "$Name.png")); $encoder.Save($file); $file.Close()
}

$games = Join-Path $env:TUXNAP_HOME 'My Games'; New-Item -ItemType Directory $games -Force | Out-Null
$c = Get-TuxNapConfig; $c.gameFolders = @($games); $c.apps = @([pscustomobject]@{ name = 'Blender'; processes = @('blender.exe') }); Save-TuxNapConfig $c
& (Get-Module TuxNap) { Write-TuxNapLog 'Portal is running. WSL takes a nap' }

try {
    $window = New-TuxNapWindow
    $window.WindowStartupLocation = 'Manual'; $window.Left = -5000; $window.Top = -5000; $window.ShowInTaskbar = $false; $window.ShowActivated = $false
    $window.Show(); Wait 1
    Check 'the window starts on Home, with a title and numbers' ((Item 'Home').IsVisible -and (Item 'Title').Text -match 'WSL' -and (Item 'Free').Text -match '^\d+\.\d GB$')
    foreach ($page in 'Games', 'Apps', 'Discord', 'History', 'Home') {
        (Item "Nav$page").IsChecked = $true; Picture $page.ToLower()
        $others = @('Games', 'Apps', 'Discord', 'History', 'Home' | Where-Object { $_ -ne $page -and (Item $_).Visibility -eq 'Visible' })
        Check "the page $page opens, alone and without an error" ((Item $page).Visibility -eq 'Visible' -and -not $others -and (Item 'Message').Visibility -ne 'Visible')
    }

    Check 'a new installation simulates' (-not (Item 'Mode').IsChecked)
    Click (Item 'Mode'); Check 'the switch turns TuxNap on' ((Get-TuxNapConfig).mode -eq 'active')
    $pill = (Item 'Minutes').Children | Where-Object { $_.Tag -eq 10 }; Click $pill
    Check 'the waiting time can be changed' ((Get-TuxNapConfig).wakeAfterMinutes -eq 10)
    foreach ($try in @{ text = '45'; saved = 45 }, @{ text = '0'; saved = 45 }, @{ text = 'abc'; saved = 45 }, @{ text = '1441'; saved = 45 }) {
        (Item 'Custom').Text = $try.text
        (Item 'Custom').RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.UIElement]::LostFocusEvent)))
        Check "typing $($try.text) minutes leaves $($try.saved)" ((Get-TuxNapConfig).wakeAfterMinutes -eq $try.saved -and (Item 'Custom').Text -eq '45')
    }
    (Item 'Custom').Text = '1440'
    $enter = New-Object Windows.Input.KeyEventArgs ([Windows.Input.Keyboard]::PrimaryDevice), ([Windows.PresentationSource]::FromVisual($window)), 0, 'Return'
    $enter.RoutedEvent = [Windows.UIElement]::KeyDownEvent; (Item 'Custom').RaiseEvent($enter)
    Check 'Enter saves it too' ((Get-TuxNapConfig).wakeAfterMinutes -eq 1440)
    Check 'no other choice is marked then' (-not @((Item 'Minutes').Children | Where-Object IsChecked))
    Picture 'home-custom'
    Click ((Item 'Minutes').Children | Where-Object { $_.Tag -eq 10 })
    Check 'a fixed choice empties the box again' ((Get-TuxNapConfig).wakeAfterMinutes -eq 10 -and -not (Item 'Custom').Text)

    (Item 'NavGames').IsChecked = $true
    Click (Find-Box (Item 'Folders') $games)
    Check 'a folder can be switched off, and stays in the list' (@((Get-TuxNapConfig).gameFolders).Count -eq 0 -and (Find-Box (Item 'Folders') $games))
    Click (Find-Box (Item 'Folders') $games)
    Check 'and on again' ((Get-TuxNapConfig).gameFolders -contains $games)
    Add-Folder 'C:\'
    Check 'a whole drive is refused, with a reason' ((Item 'MessageText').Text -match 'only holds games' -and @((Get-TuxNapConfig).gameFolders).Count -eq 1)

    (Item 'NavApps').IsChecked = $true
    Click (Find-Box (Item 'AppList') 'Blender')
    Check 'an app can be switched off' (@((Get-TuxNapConfig).apps | Where-Object { $_.name -eq 'Blender' }).Count -eq 0)
    Click (Item 'AddApp'); Check 'the open programs are offered' ((Item 'OpenApps').Visibility -eq 'Visible')

    (Item 'NavDiscord').IsChecked = $true
    (Item 'Url').Password = 'https://example.com/hook'; Click (Item 'Connect'); Wait 4
    Check 'an address that is not from Discord is refused' ((Item 'MessageText').Text -match 'not the address' -and -not (Get-TuxNapConfig).discord -and (Item 'Connect').IsEnabled)
    Check 'the address is gone from the window' (-not (Item 'Url').Password)

    (Item 'NavHistory').IsChecked = $true
    Check 'the history shows the log' ((Item 'Lines').Children.Count -ge 1)
    $all = Get-TuxNapConfig
    Check 'the other settings were not changed on the way' ($all.mode -eq 'active' -and $all.wakeAfterMinutes -eq 10 -and $all.gameFolders -contains $games)

    # Indonesian. A text that is not in id.json would stay English.
    Click (Item 'LangID')
    Check 'the language is saved' ((Get-TuxNapConfig).language -eq 'id')
    $same = 'TuxNap', 'Custom', 'Discord', '...', 'EN', 'ID', 'English', 'Bahasa Indonesia', "TuxNap $(Get-TuxNapVersion)", [string][char]0xE8BB, [string][char]0xE921
    $english = @(& (Get-Module Window) { $script:labels } | Where-Object { $same -notcontains $_.text -and (Get-TuxNapText $_.text 'id') -ceq $_.text } | ForEach-Object text)
    Check "every label has a translation$(if ($english) { ": $($english -join ' | ')" })" (-not $english)
    foreach ($page in 'Home', 'Games', 'Apps', 'Discord', 'History') { (Item "Nav$page").IsChecked = $true; Picture "id-$($page.ToLower())" }
    Check 'the history is translated too' ((Item 'Lines').Children[0].Children[1].Text -eq 'Portal terbuka. WSL akan dimatikan')
    Add-Folder 'C:\'
    Check 'messages are translated' ((Item 'MessageText').Text -match '^Pilih folder yang isinya hanya game, bukan C:')
    Click (Item 'LangEN')
    Check 'and back to English' ((Item 'Nap').Content -eq 'Nap now' -and (Get-TuxNapConfig).language -eq 'en')

    # A nap, as the window sees it. "you" is a nap that was asked for.
    & (Get-Module TuxNap) { Write-JsonFile (Join-Path (Get-TuxNapHome) 'nap.json') ([pscustomobject]@{ since = '2026-12-28T12:56:43'; because = 'Portal'; manual = $false; distros = @([pscustomobject]@{ name = 'Ubuntu'; user = ''; containers = @('a', 'b', 'c') }) }) }
    (Item 'NavHome').IsChecked = $true; Wait 0.5
    Check 'during a nap, Home shows why, how many containers wait, and how to wake it' ((Item 'Text').Text -match 'Portal, since 12:56' -and (Item 'Count').Text -eq '3' -and (Item 'Wake').Visibility -eq 'Visible' -and (Item 'Nap').Visibility -ne 'Visible')
    Picture 'home-nap'
    $window.Close()

    # The icon. Not shown, because Windows would keep it after this test.
    $shared = @{ quit = $false; view = Get-TuxNapView }
    . "$source\Tray.ps1" $source $shared -NoLoop
    Update-Tray
    Check 'the icon shows the nap, within the length Windows allows' ($tray.Text -match 'TuxNap: WSL' -and $tray.Text.Length -le 63 -and $switch.Text -eq 'Wake WSL now')
    Clear-NapState; Update-Tray -Fresh
    Check 'the menu follows the end of the nap' ($switch.Text -eq 'Nap now' -and -not $simulate.Checked)
    $simulate.PerformClick()
    Check 'the menu can switch to simulation' ((Get-TuxNapConfig).mode -eq 'simulate' -and $simulate.Checked)
    $c = Get-TuxNapConfig; $c.language = 'id'; Save-TuxNapConfig $c; Update-Tray -Fresh
    Check 'the menu follows the language' ($open.Text -eq 'Buka TuxNap' -and $exit.Text -eq 'Keluar')
    if ($Pictures) {
        $menu.Show(-3000, -3000); [Windows.Forms.Application]::DoEvents()
        $b = New-Object Drawing.Bitmap $menu.Width, $menu.Height; $menu.DrawToBitmap($b, (New-Object Drawing.Rectangle 0, 0, $menu.Width, $menu.Height)); $b.Save((Join-Path $Pictures 'menu.png')); $menu.Close()
    }
    $tray.Dispose(); $menu.Dispose()
}
finally { Remove-Item $env:TUXNAP_HOME -Recurse -Force -ErrorAction SilentlyContinue }
if ($script:failed) { throw "$($script:failed) checks failed" }
