# AnythingDiscordRPC

**English** · [Tiếng Việt](README.vi.md)

Choose what appears on your Discord profile from the menu bar on your Mac. AnythingDiscordRPC starts with an empty library. Import a `.discordrpc` file to add a card, then turn on **Share on Discord** when you’re ready.

<picture>
  <source media="(max-width: 600px)" srcset="./Documentation/presence-stack.svg">
  <img src="./Documentation/presence.svg" width="100%" alt="An empty RPC Packages window on first launch. After importing Studio and turning on sharing, Discord can show the two lines you wrote.">
</picture>

*First launch and a sample card made with [Studio](Examples/Studio.discordrpc).*

## Make your first card

1. On a Mac running macOS 14 or later, [build the app](#build-on-a-mac) and open the Discord desktop app.
2. Download the raw [Studio file](Examples/Studio.discordrpc) and open it in a text editor. Replace `PASTE_YOUR_DISCORD_APPLICATION_ID_HERE` with your numeric **Application ID** from the [Discord Developer Portal](https://discord.com/developers/applications). Keep the quotes. Never paste a bot token or client secret.
3. Write the two lines you want friends to see in `details` and `state`. Save the file with the `.discordrpc` extension.
4. Open it in Finder or choose **Manage RPC… → Import RPC Package…** from the menu bar. Select **Studio** and turn on **Share on Discord**.

To change the text, edit the file, import it again and confirm **Replace**. Turn sharing off first if you want to review the changes before they appear. **Export RPC Package…** saves a copy with your current choices.

## What the app remembers

New packages start with sharing off. Once you turn a package on, the app resumes it when you reopen the same build. Choose **Stop All Sharing** to turn everything off. If two packages use the same application ID, turning one on switches the other off. Discord decides how many activities appear.

The app keeps a separate library for each bundle ID in `~/Library/Application Support/AnythingDiscordRPC/Libraries/<bundle-id>/Profiles.json`. Earlier builds used one shared `Profiles.json`. That file stays in place. To bring a package over, import its `.discordrpc` file and choose whether to share it.

## Optional examples

The [examples](Examples/) stay in the repository. The app installs none of them. Use the [package guide](Examples/README.md) to write your own or inspect an example that follows an app. Check its data sources and HTTPS destinations before importing. macOS may ask for Automation access.

AnythingDiscordRPC sends the activity to your local Discord client over IPC. Check [Discord’s activity settings](https://support.discord.com/hc/en-us/articles/7931156448919-Activity-Sharing-on-Discord-FAQ) to choose who can see it.

## Build on a Mac

Open [AnythingDiscordRPC.xcodeproj](AnythingDiscordRPC.xcodeproj) in Xcode 27, choose **AnythingDiscordRPC → My Mac** and select **Product → Run**. You can also build and test from the repository root.

```sh
xcodebuild -project AnythingDiscordRPC.xcodeproj \
  -scheme AnythingDiscordRPC -destination 'platform=macOS' build
xcodebuild -project AnythingDiscordRPC.xcodeproj \
  -scheme AnythingDiscordRPC -destination 'platform=macOS' test
```

The default build uses ad hoc signing. The optional Safari reader requires [additional signing and website permissions](Documentation/Chess.com.md#follow-the-board-in-safari).

Keep the shared scheme’s **Testing** configuration so tests never start saved activities. If you edit [project.yml](project.yml), run `xcodegen generate` to update the project.

[Package format](Examples/README.md) · [Technical notes and credits](Documentation/Notes.md)
