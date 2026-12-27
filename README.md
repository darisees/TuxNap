# TuxNap

*Your WSL naps while you game, and wakes up when you're done.*

> **In development.** There is no release or installer yet.

WSL and Docker keep a part of your memory for as long as they run. TuxNap notices when a game or a
heavy app starts, stops your containers cleanly, and shuts WSL down. A few minutes after you close
the game, WSL and the same containers are back.

## What it does

1. Finds games from Steam, Epic Games, and Riot Games, plus a few known games in other places and
   any folder you add.
2. Finds installed heavy apps, such as Fusion, Blender, or MATLAB. They only count after you choose them.
3. Leaves WSL on when a terminal or another program is still connected to it.
4. Stops the running containers, then WSL. If the containers do not stop, WSL stays on.
5. Five minutes after the last game or heavy app is closed, starts WSL and the containers that were
   running before. If WSL was already off, it stays off.

A new installation only **simulates**: it writes down what it would do and stops nothing, until you
run `enable`.

## Try it from the source

Needs Windows 11 with WSL 2. Administrator rights are not needed.

```powershell
git clone https://github.com/darisees/TuxNap.git
cd TuxNap
powershell -ExecutionPolicy Bypass -File .\tuxnap.ps1 check
powershell -ExecutionPolicy Bypass -File .\tuxnap.ps1 run
```

| Command | What it does |
|---|---|
| `check` | Shows memory, WSL, and Docker on this computer |
| `scan` | Finds installed heavy apps and lets you choose |
| `add` | Lets you choose from the programs that are open now |
| `add-folder PATH` | Treats every program in a folder as a game |
| `remove NAME`, `list` | Changes and shows what TuxNap reacts to |
| `simulate`, `enable` | Only report, or really stop and start WSL |
| `status`, `wake` | Shows the current state, or wakes WSL now |
| `run` | Watches for games and heavy apps |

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

- Work that runs in WSL without an open terminal, such as a background job, is not noticed and is
  stopped. Save your work, or use `simulate` first.
- Shutting WSL down stops every distro, not only the one with Docker.
- Docker Desktop is not supported yet. When it is running, TuxNap stops nothing.
- By default, WSL turns itself off when nothing uses it. TuxNap does not change that.
- TuxNap reads the list of running programs and nothing else. It does not touch game memory. How an
  anti-cheat or antivirus reacts is still outside its control.

## Tested so far

| | |
|---|---|
| Full nap and wake with 12 containers | one laptop, Windows 11, Ubuntu, with a stand-in program instead of a real game |
| Open WSL session keeps WSL on | same laptop, in simulation |
| Real games, VS Code, Epic Games | not yet |

## Alternatives

- [wsl-game-mode](https://github.com/lip0041/wsl-game-mode) has a tray icon and a settings window,
  and asks before it shuts WSL down.

## License

[MIT](LICENSE)
