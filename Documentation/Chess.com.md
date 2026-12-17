# Chess.com on Discord

[AnythingDiscordRPC](../README.md) · [Tiếng Việt](Notes.vi.md#gói-chesscom) · [Download both packages](https://github.com/iamducnhat/AnythingDiscordRPC/releases/download/chess-com-v1.0.0/Chess.com-for-Discord.zip)

Open a game or an analysis board on Chess.com. Your friends can see **Playing Chess.com** on your Discord profile. When the app has a position, it adds a picture of the board.

| Browser | Download | Where the picture comes from |
| --- | --- | --- |
| Safari | [Chess.com-Safari.discordrpc](https://github.com/iamducnhat/AnythingDiscordRPC/releases/download/chess-com-v1.0.0/Chess.com-Safari.discordrpc) | The optional **RPC Board Reader** can follow the pieces on the page. Otherwise, the app checks the tab’s URL for a position. |
| Chrome | [Chess.com-Chrome.discordrpc](https://github.com/iamducnhat/AnythingDiscordRPC/releases/download/chess-com-v1.0.0/Chess.com-Chrome.discordrpc) | The app reads the `fen` parameter in the URL. If you move a piece and the URL stays the same, the picture stays the same too. |

## Set it up

You’ll need a Mac running macOS 14 or later, the Discord desktop app and [AnythingDiscordRPC](../README.md#build-on-a-mac). The downloads contain settings for AnythingDiscordRPC. Both packages already have an application ID.

1. Open Discord and AnythingDiscordRPC. In the Mac menu bar, choose **Manage RPC… → Import RPC Package…** and select the file for your browser.
2. Select **Chess.com** for Safari or **Chess.com (Chrome)** for Chrome. Turn on **Share on Discord**. Allow [Automation](https://support.apple.com/guide/mac-help/allow-apps-to-automate-and-control-other-apps-mchl108e1718/mac) if macOS asks to read the browser.
3. Select a Chess.com game or analysis tab in the browser’s front window. Check the status in **Manage RPC…** and open your Discord profile.

You can import both files. They share an application ID, so turning one on switches the other off. To stop sharing, turn off **Share on Discord**. If you quit with it enabled, the app will resume sharing next time.

## Follow the board in Safari

[Sign the app and the extension](../README.md#build-on-a-mac) with the same Apple team and App Group. In **Manage RPC…**, select **Chess.com** and choose **Safari Extension Settings…** under **Live board**. Enable **RPC Board Reader** and allow it on `chess.com`. Keep the board visible in the selected tab.

The reader skips private tabs. It stores a hash of the page URL, the piece placement and a timestamp in the shared App Group. The app uses a snapshot only if the page matches and the snapshot is at most 12 seconds old. The separate Automation permission still lets the app check the selected URL. Turn sharing off before browsing if you want to keep an activity private.

## Why do I only see the name?

**Sharing on Discord · image unavailable** means the app sent the activity without a picture. A regular Chrome game often has no position in the URL. In Safari, check the extension and its site permission. If the status says **Waiting for source activity**, check the selected tab and the browser package you enabled.

The packages recognize live and daily games, online play, games against the computer, coaching, analysis and individual or rated puzzles. The [Safari](../Examples/Chess.com.discordrpc) and [Chrome](../Examples/Chess.com%20-%20Chrome.discordrpc) files list the exact paths. The [Chess](../Examples/Chess.discordrpc) example is a separate, fixed text card.

## What leaves your Mac?

The card contains the name **Chess.com** and, when available, a [ChessVG image URL](https://chessvg.com/board-image-api). That URL reveals where the pieces are. For example, `K7/8/8/8/8/8/8/7k` describes two kings on opposite corners. The app discards the rest of the FEN, the game ID and the page URL when it builds the card.

Check [Discord’s activity settings](https://support.discord.com/hc/en-us/articles/7931156448919-Activity-Sharing-on-Discord-FAQ) to choose who can see your activity. AnythingDiscordRPC is independent of Chess.com.
