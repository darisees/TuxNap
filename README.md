# TuxNap

*Your WSL naps while you game, and wakes up when you're done.*

> **Beta.** Tested on one laptop so far. Start with the simulation if you keep important work in WSL.

WSL and Docker keep a part of your memory for as long as they run. TuxNap notices when a game or a
heavy app starts, stops your containers cleanly, and shuts WSL down. A few minutes after you close
the game, WSL and the same containers are back.

## What it does

1. Finds games from Steam, Epic Games, and Riot Games, plus a few known games in other places and
   any folder you add.
2. Finds installed heavy apps, such as Fusion, Blender, or MATLAB. They only count after you choose them.
3. Leaves WSL on when a terminal or another program is still connected to it.
4. Stops the running Docker containers, then WSL. If they do not stop, or if Docker would delete one
   because it was started with `--rm`, WSL stays on.
5. Five minutes after the last game or heavy app is closed, starts WSL and the containers that were
   running before. If WSL was already off, it stays off.

A Windows notification tells you when WSL naps, wakes up, or stays on and why. In **simulation** mode,
TuxNap only tells what it would do and stops nothing.

## Install

Needs Windows 11 and WSL 2. Administrator rights are not needed.

1. Download `TuxNap.zip` from [Releases](https://github.com/darisees/TuxNap/releases) and unpack it.
2. Open the folder, right-click an empty spot, and choose **Open in Terminal**.
3. Run:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```

The installer shows what it found on your computer, lets you choose heavy apps, and asks whether to
turn TuxNap on or only simulate. It downloads nothing, and you can read every script before you run
it. TuxNap then starts by itself when you sign in. To update, run the installer of the new version.

To remove everything, including the settings, run `tuxnap uninstall`.

## Commands

| Command | What it does |
|---|---|
| `check` | Shows memory, WSL, and Docker on this computer |
| `scan` | Finds installed heavy apps and lets you choose |
| `add` | Lets you choose from the programs that are open now |
| `add-folder PATH` | Treats every program in a folder as a game |
| `ignore NAME` | Never reacts to a program, such as a tool that Steam installed |
| `remove NAME`, `list` | Changes and shows what TuxNap reacts to |
| `simulate`, `enable` | Only report, or really stop and start WSL |
| `status`, `wake` | Shows the current state, or wakes WSL now |
| `log` | Shows the last things TuxNap did |
| `uninstall` | Removes TuxNap |

## How much memory comes back

WSL can already return unused cache to Windows (`autoMemoryReclaim`), and that works. This is what
shutting WSL down returned on top of it, with 11 idle containers and a WSL limit of 4 GB on a laptop with 16 GB:

| `autoMemoryReclaim` | Extra free memory (2 runs) |
|---|---|
| not set | 2.1 and 2.6 GB |
| `dropCache` | 2.7 and 2.1 GB |
| `gradual` | 2.2 and 2.1 GB |
| `disabled` | 3.9 and 3.8 GB |

The numbers were taken after 12 minutes of idling, or 38 minutes for `gradual`. Expect **about 2 GB** on
a similar computer. This is one laptop, and frame rates were not measured.

## Known limitations

- Work that runs in WSL without an open terminal is not noticed and is stopped. Examples are a
  background job, a Linux app with its own window, and Podman or Kubernetes containers. Save your
  work, or use `simulate` first.
- Shutting WSL down stops every distro, not only the one with Docker.
- Docker Desktop is not supported yet. When it is running, TuxNap stops nothing.
- By default, WSL turns itself off when nothing uses it. TuxNap does not change that.
- TuxNap reads the list of running programs and nothing else. It does not touch game memory. How an
  anti-cheat or antivirus reacts is still outside its control.

## Tested so far

On one laptop with Windows 11, Ubuntu, and 12 containers, unless noted.

| | |
|---|---|
| Install, then nap and wake with a real game | Magic Chess: Go Go |
| Open WSL session keeps WSL on | in simulation |
| Install, update, and uninstall | clean Windows on GitHub Actions |
| VS Code, Epic Games, other anti-cheats | not yet |
| Distros other than Ubuntu | not yet |

Want to help? The [test guide](docs/uji-coba.md) (in Indonesian) takes about 10 minutes and needs no WSL.

## Alternatives

- [wsl-game-mode](https://github.com/lip0041/wsl-game-mode) has a tray icon and a settings window,
  and asks before it shuts WSL down.

## License

[MIT](LICENSE)
