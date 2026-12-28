# Get the notifications in Discord (optional)

> **Butuh panduan dalam bahasa Indonesia?** [Klik di sini](discord-id.md).

TuxNap always shows its notifications in Windows. If you like, it can also send them to a channel in Discord,
so you can see them on your phone. It is off until you do these steps, and takes about 3 minutes.

You need TuxNap 0.2.0-beta or newer (`tuxnap status` shows the version), and a Discord server where you may
manage webhooks. On your own server you always may. No server yet? Press the **+** on the left side of Discord
and choose **Create My Own**.

A webhook is an address that lets a program post messages in one channel. It cannot read anything.

## Connect it

**1. Start in the terminal, and leave it open.** Open a terminal and run:

```powershell
tuxnap discord
```

It now waits for an address. Do not close it, and do not type anything yet.

**2. Create the webhook in Discord**, in the desktop app or in your browser:

1. Click the name of your server at the top left, and choose **Server Settings**.
2. Choose **Integrations**, and then **Webhooks**.
3. Click **New Webhook** (or **Create Webhook**), and click the new webhook to open it.
4. Give it a name, such as `TuxNap`, and choose the channel for the messages.
5. Save it if Discord asks, and click **Copy Webhook URL**.

**3. Go back to the terminal**, click once with the **right** mouse button to paste, and press **Enter**.
You do not see the address appear. That is on purpose.

It worked when "TuxNap is connected" appears in your channel.

> [!TIP]
> Start the command first and copy the address after that. If you copy a command in between, it replaces the
> address you copied.

## Which messages you get

| Message | When |
|---|---|
| **WSL is napping** | A game or a chosen app opened, and WSL is off now |
| **WSL is awake** | You closed it, and the containers are starting again |
| **... is running, WSL stays on** | WSL could not stop safely. The message says why |
| **WSL did not wake up completely** | A container did not start. TuxNap tries again |

You only get a message when one of these happens. In simulation mode, and when WSL was already off, nothing is
sent to Discord.

Want to see it work? Turn TuxNap on with `tuxnap enable`, close your WSL terminals, open a game for a minute,
and close it. The first message comes within a minute, and the second one about 5 minutes after you close the
game. This really stops WSL, so save your work first.

## Good to know

- Everyone in the channel can see the names of your games and when you play them. Use a private channel if you
  do not want that.
- Keep the address to yourself, because anyone who has it can post in your channel. TuxNap stores it encrypted on
  your computer. If it leaks, delete the webhook in Discord and create a new one.
- To use another channel, run `tuxnap discord` again. To stop the messages, run `tuxnap discord off`.

## It does not work

| What you see | What to do |
|---|---|
| "That is not the address of a Discord webhook" | Something else was in the clipboard. Click **Copy Webhook URL** again, and repeat step 1 and 3 |
| "Discord did not accept the test message" with 404 | The webhook was deleted. Create a new one |
| "Discord did not accept the test message" with another error | Check your internet connection, and try again |
| Connected, but no messages | Run `tuxnap status`. It must say `Mode: active`. Then look at `tuxnap log` |
