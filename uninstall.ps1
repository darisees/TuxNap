<#
.SYNOPSIS
Removes TuxNap: the task, the running program, the command, the settings, and the files.
#>
param(
    # Keeps the settings and the log in %LOCALAPPDATA%\TuxNap.
    [switch] $KeepSettings
)

$ErrorActionPreference = 'Stop'
trap { Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red; exit 1 }
$program = Join-Path $env:LOCALAPPDATA 'Programs\TuxNap'
Import-Module (Join-Path $PSScriptRoot 'src\Setup.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $PSScriptRoot 'src\TuxNap.psm1') -Force -DisableNameChecking

Stop-TuxNapTask $program
Unregister-TuxNapTask
# Nobody would wake WSL after this, so it happens now.
$work = Enter-WslWork 90
if (Get-NapState) {
    Write-Host 'WSL is napping, waking it up first'
    if (-not (Stop-Nap)) {
        Write-Host 'Not every container started again. Start them yourself in WSL:' -ForegroundColor Yellow
        foreach ($d in (Get-NapState).distros) { if ($d.containers) { Write-Host "  $($d.name): docker start $($d.containers -join ' ')" } }
    }
}
Exit-WslWork $work
Remove-UserPath $program
Unregister-TuxNapName
Remove-TuxNapShortcut
if (-not $KeepSettings) { Remove-Item -LiteralPath (Get-TuxNapHome) -Recurse -Force -ErrorAction SilentlyContinue }
Set-Location $env:USERPROFILE
if (Test-Path -LiteralPath $program) { Remove-Item -LiteralPath $program -Recurse -Force }
Write-Host 'TuxNap was removed'
