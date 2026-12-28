<p align="center">
  <img src="docs/images/tuxnap.svg" alt="TuxNap: your PC needs the memory, WSL takes a nap" width="100%">
</p>

<p align="center">
  <a href="#install"><img src="docs/images/btn-install.svg" alt="Install" height="40"></a>&nbsp;
  <a href="#commands"><img src="docs/images/btn-commands.svg" alt="Commands" height="40"></a>&nbsp;
  <a href="#before-you-turn-it-on"><img src="docs/images/btn-before.svg" alt="Before you turn it on" height="40"></a>&nbsp;
  <a href="#want-to-help"><img src="docs/images/btn-help.svg" alt="Want to help?" height="40"></a>
</p>

WSL and Docker keep a part of your memory for as long as they run, also when you need it for something
else. TuxNap notices when a game or a heavy app opens, stops your Docker containers cleanly, and shuts WSL
down. A few minutes after you close it, WSL and the same containers are back. You do not have to do anything.

> [!NOTE]
> **This is a beta.** It was tested on one laptop so far. If you keep important work in WSL, start with
> simulation mode: TuxNap then only tells what it would do, and stops nothing.

<p align="center">
  <img src="docs/images/demo.svg" alt="A game opens, WSL naps, and free memory goes up. After the game closes, WSL wakes up again" width="100%">
</p>

## What it does

**1. It notices when you need the memory**

| | Which ones | What you have to do |
|---|---|---|
| **Games** | Everything installed through Steam, Epic Games, or Riot Games, and a few popular games with their own launcher, such as Roblox and Genshin Impact | Nothing. For games in another place, choose their folder in the window |
| **Heavy apps** | Programs that use a lot of memory, for example video editors, 3D and CAD software, or engineering tools. TuxNap knows 22 of them, such as Blender, Premiere Pro, and MATLAB, and you can add any other program | Choose them. An app never counts before you do |

**2. It checks whether WSL can stop safely**

WSL stays on, and a notification tells you why, when:

- a terminal, VS Code, or another program is still connected to WSL
- a container would be deleted by stopping it (`docker run --rm`)
- Docker does not answer, or a container does not stop

**3. It puts WSL to sleep, and wakes it up again**

First the containers stop, then WSL. Five minutes after you close the last game or heavy app, WSL starts
again with exactly the containers that were running before. If WSL was already off, it stays off.

## Install

You need Windows 11 with WSL 2. You do not need administrator rights.

1. Go to [Releases](https://github.com/darisees/TuxNap/releases) and download **TuxNap.zip**.
2. Right-click the file, choose **Extract All**, and open the new folder. You see `install.ps1` in it.
3. Right-click an empty spot in that folder and choose **Open in Terminal**.
4. Paste this and press Enter:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```

The TuxNap window opens. Look at **Games** and **Heavy apps**, choose what should make WSL nap, and then switch on
**Let WSL nap** on the first page. Until you do, TuxNap only simulates and stops nothing.

From now on TuxNap starts by itself when you sign in. The installer downloads nothing, and you can read
every script before you run it.

**Update:** do the same with the new version. Your settings stay.
**Remove:** run `tuxnap uninstall`. If WSL is napping, it is woken up first.

## The window

<p align="center">
  <img src="docs/images/window-home.png" alt="The first page of the TuxNap window: WSL is running, with the free memory, the memory that WSL uses, and 12 containers" width="49%">
  <img src="docs/images/window-games.png" alt="The page Games: folders that were found automatically, and folders to choose" width="49%">
</p>

Open **TuxNap** from the Start menu, or click its icon next to the clock. Windows may hide new icons behind the small
arrow there. The icon is a sun while WSL runs and a moon while it is off. Right-click it to let WSL nap or wake it
right away.

The window, the icon, and the notifications speak **English and Indonesian**. Click **EN** or **ID** at the bottom left
to change it. The terminal and the log stay English.

There are two ways to let WSL nap, and they end differently:

| | WSL stops | WSL wakes up |
|---|---|---|
| **By itself** | When a game or a chosen app opens | By itself, 5 minutes after you close it. Choose another time under **Wake up by itself after**, from 1 minute to 1 day (1440 minutes) |
| **Nap now** | When you click it | Only when you click **Wake WSL now**, or use WSL again |

TuxNap itself used between 35 and 85 MB of memory on the test laptop, and up to 95 MB more while the window was open.
Closing the window ends that part completely.

## Commands

Most things also work without the window.

Type `tuxnap` to see this list in your terminal.

| Command | What it does |
|---|---|
| **Look** | |
| `tuxnap open` | Opens the window |
| `tuxnap status` | Is TuxNap on, and is WSL napping? |
| `tuxnap log` | The last things TuxNap did, with the time |
| `tuxnap check` | Memory, WSL, and Docker on this computer |
| `tuxnap list` | Every game folder and app TuxNap reacts to |
| `tuxnap report` | Copies all of this, to send test results or report a bug. Nothing is sent by itself |
| **Choose** | |
| `tuxnap scan` | Finds installed heavy apps and lets you choose |
| `tuxnap add` | Lets you choose from the programs that are open now |
| `tuxnap add blender.exe` | Adds a program by its file name |
| `tuxnap add-folder` | Shows where TuxNap looks for games, suggests folders such as `Games` on every drive, and lets you add your own |
| `tuxnap add-folder "PATH"` | Adds one folder directly. Replace `PATH` with the place where **your** games are |
| `tuxnap ignore tool.exe` | Never reacts to this program, even in a game folder |
| `tuxnap remove NAME` | Undoes `add`, `add-folder`, or `ignore` |
| **Turn on and off** | |
| `tuxnap enable` | Really stops and starts WSL |
| `tuxnap simulate` | Only reports what would happen |
| `tuxnap nap` | Stops WSL now, without a game |
| `tuxnap wake` | Wakes WSL now, also while the game is still open |
| `tuxnap stop` | Ends TuxNap until you sign in again. `tuxnap start` starts it |
| `tuxnap discord` | Also sends the notifications to a Discord channel. `tuxnap discord off` stops it |
| `tuxnap uninstall` | Removes TuxNap |

### Notifications in Discord (optional)

The notifications always appear in Windows. The page **Discord** in the window also sends them to a Discord channel, so
you can see on your phone when WSL naps and when it is back. Part 3 of the guide shows every step:
[English](docs/testing.md#part-3-discord-notifications-optional) ·
[Bahasa Indonesia](docs/uji-coba.md#bagian-3-notifikasi-discord-opsional)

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

Right after WSL wakes up, it takes more than before, because all containers start at the same time. In the
measurement at the top of this page it went up to its limit of 4 GB. A limit in `.wslconfig` keeps this in check.

## Before you turn it on

TuxNap shuts down **all of WSL**, not only Docker. These are the situations to know about:

| Situation | What happens | What you can do |
|---|---|---|
| A terminal or VS Code is connected to WSL | WSL stays on | Nothing. VS Code itself was not tested yet |
| A job runs in WSL **without** an open terminal, such as a download, a training run, or `tmux` | TuxNap does not see it, and **it is stopped** | Keep a terminal open, or use `tuxnap simulate` |
| A Linux app with its own window is open | It may not be seen, and **may be closed** | Save your work first |
| Podman, Kubernetes, or a database outside Docker runs in WSL | It is stopped together with WSL, not one by one | Use `tuxnap simulate` if that is a problem for you |
| Your containers serve other people or devices | They are **offline** while you play | Use `tuxnap simulate`, or do not install it there |
| You use Docker Desktop | Not supported yet. TuxNap stops nothing | |
| WSL turns itself off after a while | That is how WSL works by default. TuxNap does not change it | |

TuxNap only reads the list of running programs. It never touches a game or its memory, and it sends nothing
over the internet unless you connect Discord yourself. How an anti-cheat
or an antivirus reacts is still outside its control, so please report it if one complains.

## Tested so far

This table only lists what was seen on a real Windows, not what should work.

| What | Where | Result |
|---|---|---|
| Real games: WSL naps, and everything is back afterwards | Laptop with Windows 11, Ubuntu, and 12 containers | Works with Magic Chess: Go Go and Honkai: Star Rail. Asleep after 6 to 15 seconds |
| **Nap now** and **Wake WSL now**, with the window and the icon | The same laptop | Works. All 12 containers came back |
| Containers are asked to stop, not cut off, and the same ones come back | Ubuntu 24.04 with Docker on GitHub Actions | Works |
| WSL stays on for an open session, a `--rm` container, or a Docker that does not answer | Same | Works |
| Docker that only answers root (`sudo docker`) | Same | Works |
| A second nap, and an uninstall while WSL is napping | Same | Works |
| Install, update, and uninstall | A clean Windows on GitHub Actions | Works. Nothing is left behind |
| Games from Steam, Epic Games, and Riot Games | | Not yet |
| VS Code connected to WSL | | Not yet |
| Distros other than Ubuntu | | Not yet |

[![Tests](https://github.com/darisees/TuxNap/actions/workflows/tests.yml/badge.svg)](https://github.com/darisees/TuxNap/actions)

The tests on GitHub Actions use a real WSL and run again on every change to the program. Rarer failures, such
as a container that does not start again, are tested with a stand-in for WSL. The window is opened and clicked through
by a test as well.

## Want to help?

The most useful thing is a test with **your** games on **your** computer. It takes about 10 minutes, stops
nothing, and you do not even need WSL.

- Test guide: [English](docs/testing.md) · [Bahasa Indonesia](docs/uji-coba.md)
- Send the result with the [test form](https://github.com/darisees/TuxNap/issues/new?template=test-result.yml),
  in English or Indonesian. No GitHub account? Send it to
  [dar.haidaryahya@gmail.com](mailto:dar.haidaryahya@gmail.com?subject=TuxNap%20test).
- Something went wrong? [Report a bug](https://github.com/darisees/TuxNap/issues/new?template=bug.yml).
- Want to change the code? Please open an issue first, so nobody works on the same thing twice. Then run
  `.\tests\run-tests.ps1` before you send a pull request. The tests never stop your real WSL.
