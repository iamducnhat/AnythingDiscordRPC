# AnythingDiscordRPC

**English** · [Tiếng Việt](README.vi.md)

Make your own Discord Rich Presence cards on a Mac. Write the text, add artwork and link to what you’re working on. Let another app update the card automatically, or define your own presets and switch between them from the menu bar.

**The library starts empty.** Import a `.discordrpc` file and turn on **Share on Discord** when you’re ready.

<picture>
  <source media="(max-width: 600px)" srcset="./Documentation/presence-stack.svg">
  <img src="./Documentation/presence.svg" width="100%" alt="Studio Modes with Preview selected. The Discord card shows Animation preview, The last train home and Loop 03. Line 1 puts The last train home in the short status.">
</picture>

*An example after importing [Studio Modes](Examples/Studio-Modes.discordrpc). Switch from **Drawing** to **Preview** in Manage RPC and the same card goes from Playing to Watching.*

## Switch activities from the menu bar

1. On macOS 14 or later, [build the app](#build-on-a-mac) and open Discord for desktop.
2. Download the raw [Studio Modes file](Examples/Studio-Modes.discordrpc) and open it in a text editor. Replace `PASTE_YOUR_DISCORD_APPLICATION_ID_HERE` with your numeric **Application ID** from the [Discord Developer Portal](https://discord.com/developers/applications). Keep the quotes. Never paste a bot token or client secret.
3. In the Mac menu bar, choose **Manage RPC… → Import RPC Package…**. Open the file and select **Studio Modes**.
4. Under **Display**, pick a **Scene**. Try **Preview**, then switch **Short status** from **Line 1** to **Line 2**. Your short status changes from “The last train home” to “Loop 03”. The full card keeps both lines.
5. Turn on **Share on Discord** to publish the card. You can change either setting while sharing.

To put your own words in the menu, edit `title` and `changes` inside each choice in the file. Keep the IDs stable. Turn sharing off before importing the file again if you want to review it first. **Replace** keeps compatible choices and the current sharing setting. **Export RPC Package…** saves your choices as defaults in a new copy.

## What else can I change?

| I want to… | Where to start |
| --- | --- |
| Write one card without menus | Edit the two lines in [Studio](Examples/Studio.discordrpc). |
| Add images and links | Set a large image and a small icon, give each a tooltip, link either line of text and add up to two [buttons](Examples/README.md#card-fields). |
| Offer several activities in one file | Use [version 2 options](Examples/README.md#choices-in-the-management-window) to switch between Playing, Listening, Watching and Competing. You decide which choices appear in the app. |
| Update the card as I work | Read fields from a scriptable Mac app or [a local JSON file](Examples/README.md#update-a-card-from-your-own-app). The [Music example](Examples/Apple%20Music.discordrpc) reads the current track and progress. [Codex](Integrations/CodexPresence/README.md) uses a local session reader. |

The [package guide](Examples/README.md) covers the fields you can edit. The [examples](Examples/) stay in this repository. Nothing is installed from that folder.

## Sharing and privacy

Check the data sources and HTTPS destinations in a package before enabling it. An artwork lookup can send fields to a third party. macOS may ask for Automation access. The app passes the activity to Discord on your Mac. [Discord’s activity settings](https://support.discord.com/hc/en-us/articles/7931156448919-Activity-Sharing-on-Discord-FAQ) control who sees it.

Each new package starts with sharing off. Enabled packages resume when you reopen the app. If two use the same Application ID, enabling one switches the other off. Choose **Stop All Sharing** to stop them all.

Each app bundle ID has its own library in `~/Library/Application Support/AnythingDiscordRPC/Libraries/<bundle-id>/Profiles.json`. Earlier builds used one shared `Profiles.json`. The app leaves that file alone. Import the packages you want to use again.

## Build on a Mac

Open [AnythingDiscordRPC.xcodeproj](AnythingDiscordRPC.xcodeproj) in Xcode 27, choose **AnythingDiscordRPC → My Mac** and select **Product → Run**. You can also build and test from the repository root.

```sh
xcodebuild -project AnythingDiscordRPC.xcodeproj \
  -scheme AnythingDiscordRPC -destination 'platform=macOS' build
xcodebuild -project AnythingDiscordRPC.xcodeproj \
  -scheme AnythingDiscordRPC -destination 'platform=macOS' test
```

The default build uses ad hoc signing. The optional Safari reader needs [additional setup](Documentation/Notes.md#browser-permissions).

Keep the shared scheme’s **Testing** configuration so tests never start saved activities. If you edit [project.yml](project.yml), run `xcodegen generate` to update the project.

[Package format](Examples/README.md) · [Technical notes and credits](Documentation/Notes.md)
