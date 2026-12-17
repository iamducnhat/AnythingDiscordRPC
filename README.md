# AnythingDiscordRPC

**English** · [Tiếng Việt](README.vi.md)

Choose what friends see on your Discord profile from the menu bar on your Mac. Each `.discordrpc` package describes a Rich Presence card. Use fixed text or let a package follow an app you’re using.

<picture>
  <source media="(max-width: 600px)" srcset="./Documentation/presence-stack.svg">
  <img src="./Documentation/presence.svg" width="100%" alt="Two sample Discord activities. Codex shows a model and token count. Chess.com shows a board.">
</picture>

*Illustrated examples of the [Codex](Examples/Codex.discordrpc) and [Chess.com](Examples/Chess.com.discordrpc) packages.*

## Try two cards

Use macOS 14 or later, [build the app](#build-on-a-mac) and open Discord desktop. These two packages only use the text in the file.

| Package | First line | Second line |
| --- | --- | --- |
| [Studio](Examples/Studio.discordrpc) | Drawing a village in code | Adding lights to the windows |
| [Chess](Examples/Chess.discordrpc) | Studying chess | Rook and pawn endings |

1. Download the raw files. Replace `PASTE_YOUR_DISCORD_APPLICATION_ID_HERE` in both with the same numeric **Application ID** from the [Discord Developer Portal](https://discord.com/developers/applications). Keep the quotes. Never paste a bot token or client secret.
2. Open each file in Finder, or choose **Manage RPC… → Import RPC Package…** in the menu bar.
3. Turn on **Share on Discord** for **Studio**, then for **Chess**. With a shared ID, the last package you enable takes over. Packages with different IDs can run together. Discord controls how many cards appear.
4. Choose **Stop All Sharing** when you’re done. The app remembers enabled packages and resumes them on the next launch.

To change a card, edit `details` and `state`, import the file again and confirm **Replace**. To take your current choices to another Mac, use **Export RPC Package…**. See the [package guide](Examples/README.md) for options, images and buttons.

## What each package shares

- **[Codex](Integrations/CodexPresence/README.md)** reads local session logs. It can show activity, model names, token counts and elapsed time. The card omits prompts, tool output, file paths and project names.
- **Chess.com** checks the selected tab in [Safari](Examples/Chess.com.discordrpc) or [Chrome](Examples/Chess.com%20-%20Chrome.discordrpc). To show a board, the package puts piece placement in a [ChessVG](https://chessvg.com/board-image-api) image URL. It can use a position in the tab URL or, in Safari, the optional **RPC Board Reader** extension. The card omits the game URL and game ID.
- **[Apple Music](Examples/Apple%20Music.discordrpc)** shows the song, artist and progress. It looks up artwork and links using Apple’s catalog. Choose **Song title** or **Artist name** for the compact status.

Review a package and its data sources before importing it, especially when replacing an enabled package. macOS may ask for Automation access. The app saves profiles in `~/Library/Application Support/AnythingDiscordRPC/Profiles.json` and sends activity to the local Discord client over IPC. Check [Discord’s activity privacy settings](https://support.discord.com/hc/en-us/articles/7931156448919-Activity-Sharing-on-Discord-FAQ) to control who can see it.

If you already use another build, turn off sharing and quit it before opening this one. Both builds use the same profiles file.

## Build on a Mac

Open [AnythingDiscordRPC.xcodeproj](AnythingDiscordRPC.xcodeproj) in Xcode 27. Choose **AnythingDiscordRPC → My Mac**. You can also build and run the tests from the repository root.

```sh
xcodebuild -project AnythingDiscordRPC.xcodeproj \
  -scheme AnythingDiscordRPC -destination 'platform=macOS' build
xcodebuild -project AnythingDiscordRPC.xcodeproj \
  -scheme AnythingDiscordRPC -destination 'platform=macOS' test
```

The local build uses ad hoc signing. For Safari, use your own `RPC_BUNDLE_IDENTIFIER` and sign the app and extension with the same Apple team and a shared [App Group](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.application-groups) matching `RPC_APP_GROUP_IDENTIFIER`. In **Manage RPC… → Chess.com → Safari Extension Settings…**, enable **RPC Board Reader** for `chess.com`.

The shared scheme runs tests with the **Testing** configuration. Keep this configuration when testing so the app does not start your saved activities. If you edit [project.yml](project.yml), run `xcodegen generate` to update the project.

[Package reference](Examples/README.md) · [Codex integration](Integrations/CodexPresence/README.md) · [Technical notes and credits](Documentation/Notes.vi.md)
