# How to try TuxNap

> **Butuh panduan dalam bahasa Indonesia?** [Klik di sini](uji-coba.md).

TuxNap shuts down WSL and Docker while you play a game or use a heavy app, so that memory is free for it. When you
are done, WSL and your containers start again.

This guide has three parts. Do only the ones you need:

| Part | For whom | Time |
|---|---|---|
| [1. Simulation mode](#part-1-simulation-mode) | Everyone, even without WSL | 10 minutes |
| [2. Active mode](#part-2-active-mode-wsl-users-only) | WSL users | 10 minutes |
| [3. Discord notifications](#part-3-discord-notifications-optional) | Optional, for WSL users | 3 minutes |

You need Windows 11 and at least one game or heavy app.

## Part 1: simulation mode

In this mode TuxNap only writes down what it would do. It does not shut anything down, so it is safe to try.

1. Go to [Releases](https://github.com/darisees/TuxNap/releases) and download **TuxNap.zip** from the latest version.
2. Right-click the zip file, choose **Extract All**, and open the new folder.
3. Right-click an empty area in that folder and choose **Open in Terminal**.
4. Paste this command and press **Enter**:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```

5. TuxNap shows where it looks for games. Steam, Epic Games, and Riot Games are found automatically. Are your games
   somewhere else? Choose a suggested folder by its number, or paste the path of your own folder. Press **Enter** to go
   on.
6. If you see a list of heavy apps, press **Enter** to skip it.
7. When it asks "Turn it on now?", type **N** and press **Enter**.

   ![The installation from start to finish. The suggested folder is chosen by its number, Enter skips the list of apps, and N chooses simulation mode](images/guide-install.png)

   *Your folders and apps are different. A list is not there if TuxNap finds nothing for it.*

8. Open a game, wait one minute, and close it. Try a few more games if you like.
9. Open a **new** terminal and run:

   ```powershell
   tuxnap log
   ```

If TuxNap detected your game, you see a line like this:

```text
2026-12-28 20:15:04 GAME_NAME is running. ...
```

This is usually the file name of the game, not its full title. Counter-Strike 2, for example, shows up as `cs2`. If
your game is not in the log, its folder may be missing: run `tuxnap add-folder` and try again. Please report it in any
case. It is just as useful.

If your antivirus shows a warning, stop and take a screenshot. Please do not turn your antivirus off.

## Part 2: active mode (WSL users only)

In this mode TuxNap really shuts WSL down while a game is open. Save your work first, and skip this part if something
important is running in WSL. The README lists [everything to watch out for](../README.md#before-you-turn-it-on).

1. If you use Docker in WSL, check which containers are running:

   ```powershell
   wsl -u root docker ps
   ```

2. Close all WSL terminals, then turn TuxNap on:

   ```powershell
   tuxnap enable
   ```

3. Open a game and wait one minute. You get the notification **WSL is napping**, which means that WSL is shut down for
   now. If the game is full screen, press **Win + N** to see it.
4. Close the game and wait about six minutes. You get the notification **WSL is awake**, which means that WSL is running
   again.
5. Run the command from step 1 again. You should see the same containers as before.

With `tuxnap log` you can read what happened. This is a real session of Honkai: Star Rail:

![The log shows when WSL went to sleep and when it was awake again](images/guide-log.png)

To go back to simulation mode after the test, run `tuxnap simulate`. If WSL does not come back, run `tuxnap wake`.

## Part 3: Discord notifications (optional)

TuxNap always shows its notifications in Windows. To get them on your phone as well, connect it to Discord. You need
TuxNap 0.2.0-beta or newer. Run `tuxnap status` to check your version.

**Get a channel ready**

1. Open Discord on your computer and choose your server. No server yet? Click **+** on the left and choose
   **Create My Own**.
2. Click **+** next to **Text Channels**, enter a name such as `tuxnap-alerts`, and click **Create Channel**. Skip this
   step if you already have a channel for it.

**Connect TuxNap**

3. Open a terminal, run this command, and **leave the terminal open**:

   ```powershell
   tuxnap discord
   ```

4. Go back to Discord. Click the server name at the top left, then open **Server Settings** > **Integrations** >
   **Webhooks**.
5. Click **New Webhook**, then click the webhook you just created. Choose your channel, save if Discord asks, and click
   **Copy Webhook URL**.
6. Go back to the terminal, right-click once to paste, and press **Enter**. The URL is hidden on purpose.

   ![The terminal waits for the address, and then says that the test message is in your channel](images/guide-discord.png)

If it worked, the message **TuxNap is connected** appears in your channel right away. After that, you only get a message
when something happens:

| Message | Meaning |
|---|---|
| **WSL is napping** | You opened a game or heavy app, and WSL is shut down for now |
| **WSL is awake** | You closed it, and WSL is running again |
| **WSL stays on** | WSL is still in use, or shutting it down is not safe. The message says why |
| **WSL did not wake up completely** | A container did not start, and TuxNap will try again |

Good to know:

- Messages are only sent in active mode. If you get none, check `tuxnap status` first.
- Everyone in the channel can see which games you play and when. Use a private channel if you do not want that.
- Do not share the webhook URL. Anyone who has it can post in your channel.
- Do you see "That is not the address of a Discord webhook"? Then something else was pasted. Start again at step 3.
- To turn Discord notifications off, run `tuxnap discord off`.

## Send your results

Fill in the [test form](https://github.com/darisees/TuxNap/issues/new?template=test-result.yml), or send an email to
[dar.haidaryahya@gmail.com](mailto:dar.haidaryahya@gmail.com?subject=TuxNap%20test%20results). Please include:

- your report. This command shows it and copies it, so you only have to paste it with **Ctrl + V**:

  ```powershell
  tuxnap report
  ```

- the names of the games and where you got them, such as Steam, Epic Games, or Riot Games
- whether your antivirus showed a warning
- if you did part 2: whether all containers came back

The report holds the TuxNap version, your Windows and WSL version, memory, antivirus, and the log. Your Windows user
name is left out. The form on GitHub is public, and the log shows which games you played and when, so read it before
you send it.

## Still stuck?

No problem, just ask. Send an email to
[dar.haidaryahya@gmail.com](mailto:dar.haidaryahya@gmail.com?subject=TuxNap%20question) or
[ask on GitHub](https://github.com/darisees/TuxNap/issues/new). Mention the step where you got stuck, and add a
screenshot if you can.

## Want to uninstall TuxNap?

Run this command:

```powershell
tuxnap uninstall
```

This removes the program, its settings, and the autostart. You can delete the zip file and its folder yourself.
