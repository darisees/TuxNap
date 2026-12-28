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

   The TuxNap window opens. You can always open it again from the Start menu.

   ![The first page of the TuxNap window. Let WSL nap is switched off](images/guide-window.png)

   *The numbers are different on your computer.*

5. Leave **Let WSL nap** switched off. That is simulation mode.
6. Click **Games**. Steam, Epic Games, and Riot Games are found automatically. Are your games somewhere else? Tick a
   suggested folder, or click **Choose another folder**.
7. Open a game, wait one minute, and close it. Try a few more games if you like.
8. Go back to the TuxNap window and click **History**.

If TuxNap detected your game, you see a line with **GAME_NAME is running**.

This is usually the file name of the game, not its full title. Counter-Strike 2, for example, shows up as `cs2`. If
your game is not in the log, its folder may be missing: add it on the page **Games** and try again. Please report it in any
case. It is just as useful.

If your antivirus shows a warning, stop and take a screenshot. Please do not turn your antivirus off.

## Part 2: active mode (WSL users only)

In this mode TuxNap really shuts WSL down while a game is open. Save your work first, and skip this part if something
important is running in WSL. The README lists [everything to watch out for](../README.md#before-you-turn-it-on).

1. If you use Docker in WSL, check which containers are running:

   ```powershell
   wsl -u root docker ps
   ```

2. Close all WSL terminals. Then open TuxNap and switch on **Let WSL nap**.

3. Open a game and wait one minute. You get the notification **WSL is napping**, which means that WSL is shut down for
   now. If the game is full screen, press **Win + N** to see it.
4. Close the game and wait about six minutes. You get the notification **WSL is awake**, which means that WSL is running
   again.
5. Run the command from step 1 again. You should see the same containers as before.

The waiting time is 5 minutes. You can change it under **Wake up by itself after**: click a number, or type your own
under **Custom** and press **Enter**. It can be anything from 1 minute to 1 day (1440 minutes).

> **Nap now works differently.** It stops WSL right away, without a game, and WSL does **not** wake up by itself. Click
> **Wake WSL now** when you want it back.

The page **History** shows what happened. `tuxnap log` shows the same in a terminal. This is a real session of Honkai:
Star Rail:

![The log shows when WSL went to sleep and when it was awake again](images/guide-log.png)

To go back to simulation mode after the test, switch **Let WSL nap** off. If WSL does not come back, click **Wake WSL
now**.

## Part 3: Discord notifications (optional)

TuxNap always shows its notifications in Windows. To get them on your phone as well, connect it to Discord. These
steps need TuxNap 0.4.0-beta or newer. The version is at the bottom left of the window.

**Get a channel ready**

1. Open Discord on your computer and choose your server. No server yet? Click **+** on the left and choose
   **Create My Own**.
2. Click **+** next to **Text Channels**, enter a name such as `tuxnap-alerts`, and click **Create Channel**. Skip this
   step if you already have a channel for it.

**Copy the webhook URL**

3. Click the server name at the top left, then open **Server Settings** > **Integrations** > **Webhooks**.
4. Click **New Webhook**, then click the webhook you just created. Choose your channel, save if Discord asks, and click
   **Copy Webhook URL**.

**Connect TuxNap**

5. Open TuxNap and click **Discord**.
6. Click the box, paste with **Ctrl + V**, and click **Connect and test**. The URL is hidden on purpose.

   ![The page Discord in the TuxNap window, with a box for the webhook URL and the button Connect and test](images/guide-discord.png)

If it worked, the message **TuxNap is connected** appears in your channel right away. After that, you only get a message
when something happens:

| Message | Meaning |
|---|---|
| **WSL is napping** | You opened a game or heavy app, and WSL is shut down for now |
| **WSL is awake** | You closed it, and WSL is running again |
| **WSL stays on** | WSL is still in use, or shutting it down is not safe. The message says why |
| **WSL did not wake up completely** | A container did not start, and TuxNap will try again |

Good to know:

- Messages are only sent in active mode. If you get none, check first that **Let WSL nap** is on.
- Everyone in the channel can see which games you play and when. Use a private channel if you do not want that.
- Do not share the webhook URL. Anyone who has it can post in your channel.
- Do you see "That is not the address of a Discord webhook"? Then something else was pasted. Copy the URL again and repeat step 6.
- To turn Discord notifications off, click **Disconnect** on the same page.

## Send your results

Fill in the [test form](https://github.com/darisees/TuxNap/issues/new?template=test-result.yml), or send an email to
[dar.haidaryahya@gmail.com](mailto:dar.haidaryahya@gmail.com?subject=TuxNap%20test%20results). Please include:

- your report. Click **Copy test report** on the first page of TuxNap, then paste it with **Ctrl + V**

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

Open a terminal and run this command:

```powershell
tuxnap uninstall
```

This removes the program, its settings, and the autostart. You can delete the zip file and its folder yourself.
