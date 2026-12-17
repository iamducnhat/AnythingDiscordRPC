# AnythingDiscordRPC

**English** · [Tiếng Việt](README.vi.md)

Choose what friends see on your Discord profile from the menu bar on your Mac. Each `.discordrpc` file describes one Rich Presence card. You can write the text yourself or let the card follow an app.

<picture>
  <source media="(max-width: 600px)" srcset="./Documentation/presence-stack.svg">
  <img src="./Documentation/presence.svg" width="100%" alt="Two sample Discord cards. Codex shows a model and token count. Chess.com shows a position on a green board.">
</picture>

*Sample cards for [Codex](Integrations/CodexPresence/README.md) and [Chess.com on Discord](Documentation/Chess.com.md).*

## Chess.com on Discord

[Download for Safari](https://github.com/iamducnhat/AnythingDiscordRPC/releases/download/chess-com-v1.0.0/Chess.com-Safari.discordrpc) · [Download for Chrome](https://github.com/iamducnhat/AnythingDiscordRPC/releases/download/chess-com-v1.0.0/Chess.com-Chrome.discordrpc) · [Setup guide](Documentation/Chess.com.md)

Select a game or analysis tab to show **Playing Chess.com**. Safari’s optional **RPC Board Reader** can follow the board as you move. Chrome can show a position only when the URL contains `fen`. Without a position, friends see the name alone.

The board image uses a [ChessVG](https://chessvg.com/board-image-api) URL that includes the piece placement. The game ID and page URL stay on your Mac.

## Start sharing

1. On macOS 14 or later, [build AnythingDiscordRPC](#build-on-a-mac) and open the Discord desktop app.
2. Open a `.discordrpc` file in Finder or choose **Manage RPC… → Import RPC Package…** from the menu bar. Check the data sources in a package before importing it. macOS may ask for Automation access.
3. Select the package and turn on **Share on Discord**. For Chess.com, choose **Chess.com** for Safari or **Chess.com (Chrome)** for Chrome.
4. Turn the switch off or choose **Stop All Sharing** when you’re done. The app resumes enabled packages the next time it opens.

The two Chess.com packages share one application ID. Enabling one switches off the other. Packages with different IDs can run together. Discord decides how many cards to show.

## More packages

- [Codex](Examples/Codex.discordrpc) reads local session logs. Friends can see the activity, model, token count and elapsed time. Prompts, tool output, paths and project names stay on your Mac. [How the reader works](Integrations/CodexPresence/README.md)
- [Apple Music](Examples/Apple%20Music.discordrpc) shows the song, artist and progress. It looks up artwork and links in Apple’s catalog. Choose **Song title** or **Artist name** for the short status.
- [Studio](Examples/Studio.discordrpc) and [Chess](Examples/Chess.discordrpc) show two lines of fixed text. The Chess example always says “Studying chess” and “Rook and pawn endings.” Use the [Chess.com packages](Documentation/Chess.com.md) to follow a browser tab.

To try the fixed cards, download the raw files and replace `PASTE_YOUR_DISCORD_APPLICATION_ID_HERE` with the same numeric **Application ID** from the [Discord Developer Portal](https://discord.com/developers/applications). Keep the quotes. Never paste a bot token or client secret. Enable Studio, then Chess to switch cards.

Edit `details` and `state`, import the file again and confirm **Replace**. To copy a card and its current settings to another Mac, choose **Export RPC Package…**. The [package guide](Examples/README.md) covers images, buttons and options.

## Privacy

The app saves your packages in `~/Library/Application Support/AnythingDiscordRPC/Profiles.json` and sends activity to the local Discord client over IPC. Choose who can see it in [Discord’s activity settings](https://support.discord.com/hc/en-us/articles/7931156448919-Activity-Sharing-on-Discord-FAQ).

If you already use another build, stop sharing and quit it before opening this one. Both builds read the same profiles file.

## Build on a Mac

Open [AnythingDiscordRPC.xcodeproj](AnythingDiscordRPC.xcodeproj) in Xcode 27. Select **AnythingDiscordRPC → My Mac** and choose **Product → Run**. You can also build and test from the repository root.

```sh
xcodebuild -project AnythingDiscordRPC.xcodeproj \
  -scheme AnythingDiscordRPC -destination 'platform=macOS' build
xcodebuild -project AnythingDiscordRPC.xcodeproj \
  -scheme AnythingDiscordRPC -destination 'platform=macOS' test
```

The default build uses ad hoc signing. For the Safari board reader, set your own `RPC_BUNDLE_IDENTIFIER` and sign the app and extension with the same Apple team. Give both targets the same [App Group](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.application-groups) matching `RPC_APP_GROUP_IDENTIFIER`. Then [enable the reader in Safari](Documentation/Chess.com.md#follow-the-board-in-safari).

Keep the shared scheme’s **Testing** configuration so tests never start your saved activities. If you edit [project.yml](project.yml), run `xcodegen generate` to update the project.

[Package reference](Examples/README.md) · [Technical notes and credits](Documentation/Notes.md)
