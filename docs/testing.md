# TuxNap test guide

[Bahasa Indonesia](uji-coba.md)

Takes about 10 minutes. You **do not need WSL**. The test shows whether your games are recognised and
whether your antivirus complains. In simulation mode, TuxNap stops nothing.

## Part 1: simulation, for everyone

1. Download **TuxNap.zip** from [Releases](https://github.com/darisees/TuxNap/releases), right-click it,
   and choose **Extract All**.
2. Open the new folder, right-click an empty spot, and choose **Open in Terminal**.
3. Run:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```

4. If a list of apps appears, just press **Enter**.
5. At "Turn it on now?", type **N** and press **Enter**. This is simulation mode.
6. Open a game, wait one minute, and close it. Repeat this with other games if you like.
7. Open a new terminal and run:

   ```powershell
   tuxnap log
   ```

   A line such as `cs2 is running` means the game was recognised.

If your antivirus shows a warning, stop there and take a screenshot. Do not turn your antivirus off.

## Part 2: a real nap, only if you use WSL

Skip this part if something important runs in WSL. Read
[Before you turn it on](../README.md#before-you-turn-it-on) first, and save your work.

1. Write down which containers are running: `wsl docker ps`
2. Close every WSL terminal, and run `tuxnap enable`.
3. Open a game. A notification says that WSL is napping.
4. Close the game and wait six minutes. A notification says that WSL is awake.
5. Run `wsl docker ps` again. The same containers should be there.
6. Back to simulation, if you like: `tuxnap simulate`

## Send the result

Use the [test form](https://github.com/darisees/TuxNap/issues/new?template=test-result.yml), or send an
email to [dar.haidaryahya@gmail.com](mailto:dar.haidaryahya@gmail.com?subject=TuxNap%20test) with the same information:

- the output of `tuxnap log`
- the names of the games, and where they come from (Steam, Epic, Riot, or another place)
- your antivirus, and whether it showed a warning

The log holds the names and times of your games, and issues on GitHub are public. Read it before you send it.

## Remove it

```powershell
tuxnap uninstall
```

This removes all files, the settings, and the automatic start.
