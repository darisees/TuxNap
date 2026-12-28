# The whole program against a real WSL with a real Docker. Only for GitHub Actions: it installs a
# distro, changes .wslconfig, and shuts WSL down.
$ErrorActionPreference = 'Stop'
if (-not $env:GITHUB_ACTIONS) { throw 'This test shuts WSL down, so it only runs on GitHub Actions' }
$env:WSL_UTF8 = 1
$root = Split-Path $PSScriptRoot -Parent
$distro = 'Ubuntu-24.04'
$script:failed = 0
function Check([string] $Name, [bool] $Ok) { if ($Ok) { Write-Host "ok    $Name" } else { $script:failed++; Write-Host "FAIL  $Name" -ForegroundColor Red } }
function Linux([string] $Command, [string] $User = 'root') {
    $ErrorActionPreference = 'Continue'
    # Encoded, because Windows PowerShell changes quotes and adds invisible characters on the way.
    $code = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Command))
    & wsl.exe -d $distro -u $User --exec bash -c "bash <(echo $code | base64 -d)" 2>&1 | ForEach-Object { "$_" }
}
function Wait-For([scriptblock] $Done, [int] $Seconds = 90) { $end = (Get-Date).AddSeconds($Seconds); while ((Get-Date) -lt $end) { if (& $Done) { return $true }; Start-Sleep 2 }; $false }

# --- A distro whose normal user may not use Docker, as after a fresh "apt install docker.io".
Set-Content "$env:USERPROFILE\.wslconfig" "[general]`ninstanceIdleTimeout=-1`n[wsl2]`nvmIdleTimeout=-1" -Encoding Ascii
& wsl.exe --update --web-download; & wsl.exe --version
& wsl.exe --install -d $distro --no-launch --web-download
$setup = & wsl.exe -d $distro -u root --exec sh -c 'id; uname -r'; Write-Host $setup
Linux 'useradd -m -s /bin/bash riley; printf "[boot]\nsystemd=true\n[user]\ndefault=riley\n" > /etc/wsl.conf' | Write-Host
& wsl.exe --shutdown
Linux 'export DEBIAN_FRONTEND=noninteractive; apt-get -qq update && apt-get -qq install -y docker.io >/dev/null; systemctl is-active docker; docker version --format "{{.Server.Version}}"' | Write-Host
# "web" notes when it is asked to stop, so a clean stop can be told from a power cut.
Linux 'docker run -d --name web --restart always -v /srv:/srv alpine sh -c "trap \"echo clean >> /srv/stops; exit 0\" TERM; while :; do sleep 1; done"; docker run -d --name plain alpine sleep 100000; docker create --name idle alpine sleep 5' | Write-Host
# Without wsl.exe, because TuxNap would see that as an open session.
function Vm { [bool](Get-Process vmmemWSL, vmmem -ErrorAction SilentlyContinue) }
function Running { (@(Linux 'docker ps --format "{{.Names}}"') | Sort-Object) -join ',' }
Check 'two containers run before the test' ((Running) -eq 'plain,web')

# --- The parts, one by one.
$env:TUXNAP_HOME = Join-Path $env:TEMP 'tuxnap-real'
Import-Module "$root\src\TuxNap.psm1" -Force -DisableNameChecking
$config = Get-TuxNapConfig; $config.mode = 'active'; $config.wakeAfterMinutes = 0
$game = [pscustomobject]@{ kind = 'game'; name = 'Test game'; process = 'x.exe' }
function State { (@(& wsl.exe --list --running --quiet) | Where-Object { $_ -match 'Ubuntu' }) -join ',' }

Check 'the normal user really has no access to Docker' ([bool]((Linux 'whoami; docker ps' 'riley') -match 'permission denied'))
$work = Get-DistroWork $distro
Check 'the containers are found as root' ($work.user -eq 'root' -and $work.containers.Count -eq 2 -and -not $work.problem)

Linux 'docker run -d --rm --name once alpine sleep 100000' | Out-Null
$w = New-Watcher; Step-Watcher $w $game $config (Get-Date)
Check 'a --rm container keeps WSL on, and still exists' (-not $w.napping -and (Running) -eq 'once,plain,web')
Linux 'docker stop -t 1 once' | Out-Null

$session = Start-Process wsl.exe -ArgumentList '-d', $distro, '--exec', 'sleep', '600' -PassThru -WindowStyle Hidden
Start-Sleep 3
$w = New-Watcher; Step-Watcher $w $game $config (Get-Date)
Check 'an open session keeps WSL on' (-not $w.napping -and (Running) -eq 'plain,web')
Stop-Process $session -Force; Start-Sleep 3

Linux 'systemctl stop docker.socket docker; cp /bin/sleep /usr/local/bin/dockerd; setsid /usr/local/bin/dockerd 600 >/dev/null 2>&1 < /dev/null & sleep 1; pgrep -x dockerd' | Write-Host
$w = New-Watcher; Step-Watcher $w $game $config (Get-Date)
Check 'Docker that runs but does not answer keeps WSL on' (-not $w.napping -and (State))
Linux 'pkill -x dockerd; rm /usr/local/bin/dockerd; systemctl start docker' | Write-Host
Check 'Docker is back after that' (Wait-For { (Running) -match 'web' } 60)
Linux 'docker start plain; rm -f /srv/stops' | Out-Null

$w = New-Watcher; Step-Watcher $w $game $config (Get-Date)
Check 'nap: WSL is off' ($w.napping -and -not (State))
# A container that nobody can start any more, as if it was removed during the nap.
$file = Join-Path $env:TUXNAP_HOME 'nap.json'; $nap = Get-Content $file -Raw | ConvertFrom-Json
$nap.distros[0].containers = @($nap.distros[0].containers) + ('f' * 64); $nap | ConvertTo-Json -Depth 6 | Set-Content $file
Step-Watcher $w $null $config (Get-Date).AddMinutes(1)
Check 'wake: the same containers run, the one that never ran does not' (-not $w.napping -and (Running) -eq 'plain,web')
Check 'the container was asked to stop, not cut off' ((Linux 'cat /srv/stops') -contains 'clean')

& wsl.exe --shutdown; Start-Sleep 2
$w = New-Watcher; Step-Watcher $w $game $config (Get-Date); Step-Watcher $w $null $config (Get-Date).AddMinutes(10)
Check 'WSL that was off stays off' (-not (State))
Get-Content (Join-Path $env:TUXNAP_HOME 'tuxnap.log') | Write-Host
Remove-Item Env:\TUXNAP_HOME

# --- The installed program, with a program that plays the part of the game.
Linux 'docker start plain' | Out-Null; [void](Wait-For { (Running) -eq 'plain,web' })
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$root\install.ps1" -Quiet
$tuxnap = "$env:LOCALAPPDATA\Programs\TuxNap\tuxnap.cmd"
New-Item -ItemType Directory C:\FakeGames | Out-Null; Copy-Item $env:SystemRoot\System32\PING.EXE C:\FakeGames\FakeGame.exe
$settings = "$env:LOCALAPPDATA\TuxNap\config.json"
$c = Get-Content $settings -Raw | ConvertFrom-Json; $c.checkSeconds = 5; $c.wakeAfterMinutes = 0.5; $c | ConvertTo-Json -Depth 6 | Set-Content $settings
cmd.exe /c "`"$tuxnap`" add-folder C:\FakeGames"; cmd.exe /c "`"$tuxnap`" enable"
$fake = Start-Process C:\FakeGames\FakeGame.exe -ArgumentList '-t', '127.0.0.1' -PassThru -WindowStyle Hidden
Check 'installed: WSL naps while the game runs' (Wait-For { -not (Vm) } 90)
Start-Sleep 40
Check 'installed: WSL stays off as long as the game runs' (-not (Vm))
Stop-Process $fake
Check 'installed: the containers are back after the game' ((Wait-For { Vm } 120) -and (Wait-For { (Running) -eq 'plain,web' } 60))
$fake = Start-Process C:\FakeGames\FakeGame.exe -ArgumentList '-t', '127.0.0.1' -PassThru -WindowStyle Hidden
Check 'installed: it naps a second time' (Wait-For { -not (Vm) } 90)
Stop-Process $fake
Check 'installed: the containers are back again' ((Wait-For { Vm } 120) -and (Wait-For { (Running) -eq 'plain,web' } 60))

# A nap without a game. The waiting time is 30 seconds here, so 60 seconds show that it does not end by itself.
Start-Sleep 5
cmd.exe /c "`"$tuxnap`" nap" | Write-Host
Check 'nap now: WSL is off' (Wait-For { -not (Vm) } 30)
Start-Sleep 60
Check 'nap now: WSL stays off without a game' (-not (Vm))
cmd.exe /c "`"$tuxnap`" wake" | Write-Host
Check 'wake now: the same containers run' ((Vm) -and (Running) -eq 'plain,web')
Start-Sleep 5
$fake = Start-Process C:\FakeGames\FakeGame.exe -ArgumentList '-t', '127.0.0.1' -PassThru -WindowStyle Hidden
Check 'installed: a game after that makes it nap again' (Wait-For { -not (Vm) } 90)
Get-Content "$env:LOCALAPPDATA\TuxNap\tuxnap.log" | Write-Host
cmd.exe /c "`"$tuxnap`" uninstall"
Check 'uninstall during a nap wakes WSL first' ((Vm) -and (Running) -eq 'plain,web')
Stop-Process $fake
if ($script:failed) { throw "$($script:failed) checks failed" }
