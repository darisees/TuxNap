<#
.SYNOPSIS
Installs TuxNap for the current user. Administrator rights are not needed.

.DESCRIPTION
Run it from the unpacked folder:

  powershell -ExecutionPolicy Bypass -File .\install.ps1

It copies the files to %LOCALAPPDATA%\Programs\TuxNap, adds TuxNap to the Start menu and the "tuxnap"
command, and creates a task that starts TuxNap when you sign in. Run it again to update. It downloads
nothing.
#>
param(
    # Does not open the window afterwards. Without this it opens after a new installation, and after an update if it was open.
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
$open = [bool]@(Get-TuxNapProcess $program 'open')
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

# --- Settings. An update keeps the ones that are there. A new installation simulates until you turn it on.
if ($new) { Save-TuxNapConfig (Get-TuxNapConfig) }

Register-TuxNapTask $program
Add-TuxNapShortcut $program
Write-Host ''
Write-Host "Done. TuxNap is watching for games in $((Get-TuxNapConfig).mode) mode, and starts by itself when you sign in."
Write-Host 'Click its icon next to the clock, or open "TuxNap" from the Start menu.'
if ($new) { Write-Host 'Nothing is stopped until you switch on "Let WSL nap" there.' }
Write-Host 'Rather use the terminal? Open a new one and type: tuxnap'
# Opened by Windows itself, so the window has no administrator rights, whatever this terminal has.
if (($new -or $open) -and -not $Quiet) { Start-Process explorer.exe -ArgumentList "`"$(Get-TuxNapShortcut)`"" }
