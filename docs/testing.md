# TuxNap test guide

> **Butuh panduan dalam bahasa Indonesia?** [Klik di sini](uji-coba.md).

Takes about 10 minutes. You **do not need WSL**. The test shows whether your games are recognised and
whether your antivirus complains. In simulation mode, TuxNap stops nothing.

You need Windows 11, and at least one game or heavy app.

## Part 1: simulation, for everyone

1. Go to [Releases](https://github.com/darisees/TuxNap/releases) and download **TuxNap.zip** from the
   newest version.
2. Right-click the file, choose **Extract All**, and open the new folder.
3. Right-click an empty spot in that folder and choose **Open in Terminal**.
4. Paste this and press **Enter**:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```

5. If a list of apps appears, just press **Enter**.
6. At "Turn it on now?", type **N** and press **Enter**. This is simulation mode.
7. Open a game, wait one minute, and close it. Repeat this with other games if you like.
8. Open a **new** terminal and run:

   ```powershell
   tuxnap log
   ```

**How to read the result.** Your game was recognised when there is a line like this:

```text
2026-12-28 20:15:04 NAME is running. ...
```

NAME is often the file name of the game, not its full title. Counter-Strike 2, for example, appears as `cs2`.
What comes after it depends on your computer, such as "Nothing to stop: WSL is not installed".

No line for your game? That is a useful result too. Please report it.

If your antivirus shows a warning, stop there and take a screenshot. Do not turn your antivirus off.

## Part 2: a real nap, only if you use WSL

Skip this part if something important runs in WSL. Read
[Before you turn it on](../README.md#before-you-turn-it-on) first, and save your work.

1. If you use Docker in WSL, write down which containers are running:

   ```powershell
   wsl -u root docker ps
   ```

2. Close every WSL terminal, and turn TuxNap on:

   ```powershell
   tuxnap enable
   ```

3. Open a game and wait one minute. A notification says "WSL is napping". If the game fills the whole screen,
   press **Win + N** to see it.
4. Close the game and wait six minutes. A notification says "WSL is awake".
5. Run the command from step 1 again. The same containers should be there.
6. Go back to simulation if you do not want to keep TuxNap on:

   ```powershell
   tuxnap simulate
   ```

Want the notifications on your phone too? You can [connect Discord](discord.md). This is optional.

Something went wrong? `tuxnap wake` starts WSL and your containers again.

## Send the result

Use the [test form](https://github.com/darisees/TuxNap/issues/new?template=test-result.yml), or send an
email to [dar.haidaryahya@gmail.com](mailto:dar.haidaryahya@gmail.com?subject=TuxNap%20test) with:

- the output of `tuxnap log`
- the names of the games, and where they come from (Steam, Epic Games, Riot Games, or another place)
- your antivirus, and whether it showed a warning
- if you did part 2: your Linux distro, and whether the same containers came back

The log holds the names of your games and when you played, and the form is public. Read it before you send it.

## Remove it

```powershell
tuxnap uninstall
```

This removes all files, the settings, and the automatic start. You can delete the zip and its folder yourself.
