# Used by install.ps1 and uninstall.ps1. Everything here belongs to the current user only.

$script:TaskName = 'TuxNap'
$script:NameKey = 'HKCU:\Software\Classes\AppUserModelId\TuxNap'

function Get-TuxNapProcess([string] $Program, [string] $Command = 'run') {
    $script = Join-Path $Program 'tuxnap.ps1'
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object {
        $_.CommandLine -and $_.CommandLine.IndexOf($script, [StringComparison]::OrdinalIgnoreCase) -ge 0 -and $_.CommandLine -match "\s$Command\s*`$"
    }
}

function Stop-TuxNapTask([string] $Program) {
    # The window belongs to the old files.
    foreach ($p in @(Get-TuxNapProcess $Program 'open')) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
    # Asked first, so TuxNap can take its icon away. What is still there after that is ended below.
    try {
        $stop = [Threading.EventWaitHandle]::OpenExisting('Local\TuxNapStop'); [void]$stop.Set(); $stop.Dispose()
        foreach ($i in 1..16) { if (-not @(Get-TuxNapProcess $Program)) { break }; Start-Sleep -Milliseconds 500 }
    }
    catch { Write-Verbose 'TuxNap is not running' }
    if (Get-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue) { Stop-ScheduledTask -TaskName $script:TaskName }
    # Stopping the task only ends the hidden window. The script inside it has to be ended as well.
    foreach ($p in @(Get-TuxNapProcess $Program)) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
}

function Register-TuxNapTask([string] $Program) {
    $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $arguments = "--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $Program 'tuxnap.ps1')`" run"
    $task = @{
        TaskName = $script:TaskName
        Description = "Lets WSL nap while a game or a heavy app is running. Remove it with: tuxnap uninstall"
        Action = New-ScheduledTaskAction -Execute 'conhost.exe' -Argument $arguments
        Trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
        Principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
        Settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero)
    }
    Register-ScheduledTask @task -Force | Out-Null
    Start-ScheduledTask -TaskName $script:TaskName
}

function Unregister-TuxNapTask {
    if (Get-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $script:TaskName -Confirm:$false
    }
}

# The user part of PATH is read and written without expanding it, so entries such as %USERPROFILE%
# stay the way they are.
function Get-UserPath {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment')
    try { [string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames') } finally { $key.Close() }
}

function Set-UserPath([string] $Value) {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
    try {
        $kind = 'ExpandString'
        if ($key.GetValueNames() -contains 'Path') { $kind = $key.GetValueKind('Path') }
        $key.SetValue('Path', $Value, $kind)
    }
    finally { $key.Close() }
    # Setting and removing a variable tells open programs that the environment changed.
    [Environment]::SetEnvironmentVariable('TuxNapRefresh', '1', 'User')
    [Environment]::SetEnvironmentVariable('TuxNapRefresh', $null, 'User')
}

function Add-UserPath([string] $Folder) {
    $entries = @((Get-UserPath) -split ';' | Where-Object { $_ })
    if ($entries -notcontains $Folder) { Set-UserPath (($entries + $Folder) -join ';') }
}

function Remove-UserPath([string] $Folder) {
    $entries = @((Get-UserPath) -split ';' | Where-Object { $_ })
    if ($entries -contains $Folder) { Set-UserPath (($entries | Where-Object { $_ -ne $Folder }) -join ';') }
}

# "TuxNap" in the Start menu opens the window.
function Get-TuxNapShortcut { Join-Path ([Environment]::GetFolderPath('Programs')) 'TuxNap.lnk' }

function Add-TuxNapShortcut([string] $Program) {
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut((Get-TuxNapShortcut))
    $link.TargetPath = Join-Path $env:SystemRoot 'System32\conhost.exe'
    $link.Arguments = "--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $Program 'tuxnap.ps1')`" open"
    $link.IconLocation = Join-Path $Program 'src\nap.ico'
    $link.WorkingDirectory = $env:USERPROFILE
    $link.Description = 'Lets WSL nap while a game or a heavy app is running'
    $link.Save()
}

function Remove-TuxNapShortcut { Remove-Item -LiteralPath (Get-TuxNapShortcut) -Force -ErrorAction SilentlyContinue }

# The name that Windows shows on the notifications.
function Register-TuxNapName {
    New-Item -Path $script:NameKey -Force | Out-Null
    Set-ItemProperty -Path $script:NameKey -Name DisplayName -Value 'TuxNap'
}

function Unregister-TuxNapName { Remove-Item -Path $script:NameKey -Recurse -Force -ErrorAction SilentlyContinue }

Export-ModuleMember -Function *
