# Installs and removes TuxNap for real. Meant for GitHub Actions or a computer without TuxNap.
$ErrorActionPreference = 'Stop'
$program = Join-Path $env:LOCALAPPDATA 'Programs\TuxNap'; $data = Join-Path $env:LOCALAPPDATA 'TuxNap'
if ((Test-Path $program) -or (Test-Path $data)) { throw 'TuxNap is already on this computer, so this test would remove it' }
$root = Split-Path $PSScriptRoot -Parent
Import-Module (Join-Path $root 'src\Setup.psm1') -Force -DisableNameChecking
$pathBefore = Get-UserPath
function Check([string] $Name, [bool] $Ok) { if (-not $Ok) { throw "FAIL  $Name" }; Write-Host "ok    $Name" }
function Run([string] $File, [string[]] $Arguments) {
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File $File @Arguments | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "$File ended with $LASTEXITCODE" }
}
function Running { for ($i = 0; $i -lt 20; $i++) { $n = @(Get-TuxNapProcess $program).Length; if ($n) { return $n }; Start-Sleep 1 }; 0 }

Run "$root\install.ps1" @('-Quiet')
Check 'the task runs TuxNap once' ((Running) -eq 1)
Check 'the task has no administrator rights' ("$((Get-ScheduledTask TuxNap).Principal.RunLevel)" -eq 'Limited')
Check 'a new installation simulates' ((Get-Content "$data\config.json" -Raw | ConvertFrom-Json).mode -eq 'simulate')
Check 'the command is in PATH once' (@((Get-UserPath) -split ';' | Where-Object { $_ -eq $program }).Length -eq 1)
$status = cmd.exe /c "`"$program\tuxnap.cmd`" status"
Check 'the tuxnap command works' ("$status" -match 'Mode: simulate')

cmd.exe /c "`"$program\tuxnap.cmd`" add blender.exe" | Out-Null
Run "$root\install.ps1" @('-Quiet')
Check 'an update keeps the settings' ((Get-Content "$data\config.json" -Raw) -match 'blender')
Check 'an update leaves one TuxNap running' ((Running) -eq 1)
Check 'an update does not add the command twice' (@((Get-UserPath) -split ';' | Where-Object { $_ -eq $program }).Length -eq 1)

$out = cmd.exe /c "`"$program\tuxnap.cmd`" uninstall 2>&1"
Write-Host $out
Check 'uninstall reports success and nothing else' ("$out".Trim() -eq 'TuxNap was removed')
Check 'no program is left' (@(Get-TuxNapProcess $program).Length -eq 0)
Check 'no task is left' (-not (Get-ScheduledTask TuxNap -ErrorAction SilentlyContinue))
Check 'no files are left' (-not (Test-Path $program) -and -not (Test-Path $data))
Check 'no notification name is left' (-not (Test-Path 'HKCU:\Software\Classes\AppUserModelId\TuxNap'))
Check 'PATH is the same as before' ((Get-UserPath) -eq (($pathBefore -split ';' | Where-Object { $_ }) -join ';'))

# The same with a person at the keyboard: one folder with games, Enter, y is not a number, so it chooses no app,
# and then it turns TuxNap on.
$games = Join-Path $env:TEMP 'TuxNap test games'; New-Item -ItemType Directory $games -Force | Out-Null
$games, '', 'y', 'y' | powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$root\install.ps1" | Out-Host
$mode = (Get-Content "$data\config.json" -Raw | ConvertFrom-Json).mode
Check 'the installer asks and turns TuxNap on' ($mode -eq 'active')
Check 'the installer adds a folder with games' ((Get-Content "$data\config.json" -Raw | ConvertFrom-Json).gameFolders -contains $games)
Remove-Item $games
Run "$program\uninstall.ps1" @('-KeepSettings')
Check 'the settings can be kept' ((Test-Path "$data\config.json") -and -not (Test-Path $program))
Remove-Item $data -Recurse -Force
