<#
.SYNOPSIS
Installs TuxNap for the current user. Administrator rights are not needed.

.DESCRIPTION
Run it from the unpacked folder:

  powershell -ExecutionPolicy Bypass -File .\install.ps1

It copies the files to %LOCALAPPDATA%\Programs\TuxNap, adds the "tuxnap" command, and creates a
task that starts TuxNap when you sign in. Run it again to update. It downloads nothing.
#>
param(
    # Without questions. A new installation then only simulates.
    [switch] $Quiet
)

$ErrorActionPreference = 'Stop'
trap { Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red; exit 1 }
$program = Join-Path $env:LOCALAPPDATA 'Programs\TuxNap'
$files = 'tuxnap.ps1', 'uninstall.ps1', 'LICENSE', 'src'

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if ($admin -and -not $Quiet) { Write-Host 'You do not need an administrator window for this. TuxNap itself runs without those rights.' }

Import-Module (Join-Path $PSScriptRoot 'src\Setup.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $PSScriptRoot 'src\TuxNap.psm1') -Force -DisableNameChecking
$new = -not (Test-Path -LiteralPath (Join-Path (Get-TuxNapHome) 'config.json'))

# --- Files. The old version is stopped first, so no file is in use.
Stop-TuxNapTask $program
if (-not (Test-Path -LiteralPath $program)) { New-Item -ItemType Directory -Path $program -Force | Out-Null }
if ((Resolve-Path -LiteralPath $program).Path -ne $PSScriptRoot) {
    foreach ($f in $files) {
        $target = Join-Path $program $f
        if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Recurse -Force }
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $f) -Destination $target -Recurse -Force
    }
    # Files from the internet carry a mark that can make Windows ask about every start.
    Get-ChildItem -LiteralPath $program -Recurse -File | Unblock-File
}
# "(goto)" lets cmd forget this file before PowerShell starts, so "tuxnap uninstall" can delete it.
[IO.File]::WriteAllText((Join-Path $program 'tuxnap.cmd'), "@(goto) 2>nul & powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"%~dp0tuxnap.ps1`" %*`r`n")
Add-UserPath $program
Register-TuxNapName
Write-Host "Installed in $program"

# --- Settings. An update keeps the ones that are there.
if ($new) {
    $config = Get-TuxNapConfig
    Save-TuxNapConfig $config
    if (-not $Quiet) {
        Write-Host ''
        & (Join-Path $program 'tuxnap.ps1') check
        Write-Host ''
        & (Join-Path $program 'tuxnap.ps1') add-folder
        Write-Host ''
        & (Join-Path $program 'tuxnap.ps1') scan
        Write-Host ''
        Write-Host 'When a game or a chosen app starts, TuxNap stops your containers and shuts WSL down.'
        Write-Host 'Unsaved work in WSL can be lost. An open terminal keeps WSL on.'
        $answer = Read-Host 'Turn it on now? [Y] Yes  [N] Only simulate first (N)'
        if ($answer -match '^\s*(y|yes)\s*$') { & (Join-Path $program 'tuxnap.ps1') enable } else { & (Join-Path $program 'tuxnap.ps1') simulate }
    }
}

Register-TuxNapTask $program
Write-Host ''
Write-Host "Done. TuxNap is watching for games in $((Get-TuxNapConfig).mode) mode, and starts by itself when you sign in."
Write-Host 'Close this window, open a new terminal, and type one of these:'
Write-Host '  tuxnap status   shows whether it works'
Write-Host '  tuxnap          shows every command'
