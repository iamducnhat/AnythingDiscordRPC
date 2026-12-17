# How the packages work

[AnythingDiscordRPC](../README.md) · [Package format](../Examples/README.md) · [Tiếng Việt](Notes.vi.md)

## Local sessions and music

[Codex](../Integrations/CodexPresence/README.md) follows the most recently active local session. The top line shows activity such as **Thinking**. Below it, the card shows the model and token count. After six quiet seconds, it cycles through the models used while sharing. Hover over the image for the total. The timer starts when the reader first counts tokens and keeps running while the card says **Ready**. The built-in reader draws on [codex-rpc](https://github.com/SSHdotCodes/codex-rpc).

[Apple Music](../Examples/Apple%20Music.discordrpc) looks up the track, artist and album in [Apple’s catalog](https://developer.apple.com/library/archive/documentation/AudioVideo/Conceptual/iTuneSearchAPI/UnderstandingSearchResults.html). It prefers a 1024 × 1024 cover and falls back to the original size. Track information and progress can appear while the lookup runs. Where Apple supplies the links, the cover opens the album or single, the song opens the track and the artist’s name opens their page. Other viewers can also see an [Open in Apple Music button](https://discord.com/developers/discord-social-sdk/development-guides/setting-rich-presence#setting-buttons). Pausing or stopping playback clears the card by default.

The Music example uses the public application ID in [NextFire’s project](https://github.com/NextFire/apple-music-discord-rpc/blob/main/music-rpc.ts). The [test fixture](../Tests/Fixtures/Apple%20Music.discordrpc) uses the ID from [Discord’s sample](https://github.com/discord/discord-rpc/blob/master/examples/send-presence/send-presence.c). It exercises the same importer with `{title}`, `{artist}`, `{album}` and `{status}`. See the [package format](../Examples/README.md) for pause settings and timestamps.

## Browser permissions

The optional [Safari](../Examples/Chess.com.discordrpc) and [Chrome](../Examples/Chess.com%20-%20Chrome.discordrpc) examples read the selected tab’s URL through Automation. They recognize the Chess.com paths listed under `urlRoute.artwork.fallbackPaths`. Chrome can use a position from a `fen` query parameter. Safari checks for a recent [board snapshot](../Integrations/SafariChess/SafariBoardSnapshot.swift) first.

To use the [Safari reader](../Integrations/SafariChess/Resources/Board.js), set a unique `RPC_BUNDLE_IDENTIFIER`. Sign both targets with the same Apple team and give them the same [App Group](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.application-groups) matching `RPC_APP_GROUP_IDENTIFIER`. In **Manage RPC…**, select the Safari package, open **Safari Extension Settings…** and allow **RPC Board Reader** on `chess.com`.

The extension skips private tabs and saves a URL hash, a piece placement and a timestamp in the App Group. A snapshot expires after 12 seconds. Automation can still read the selected URL. Turn sharing off before browsing if you want to keep an activity private.

The [ChessVG image URL](https://chessvg.com/board-image-api) reveals the piece placement. The activity omits the game ID, page URL and other FEN fields. On a recognized page without a usable position, the card shows the name alone. See [Chess.com’s integration guidance](https://support.chess.com/en/articles/9650547-what-is-the-pubapi-and-how-do-i-use-it).

## From a package to a Discord card

Packages contain JSON. The app reads the fields they declare and does not execute code from the file. An `automation` source supplies a `bundleIdentifier` and read-only Apple Event properties from the app’s scripting dictionary. It can map `activeValues` and `idleValues`, read duration and playback position, and use `artworkLookup` to match results from an HTTPS endpoint. Review the destination and the fields included in the request before sharing.

The menu uses AppKit’s `NSStatusItem`. `LSUIElement` keeps the app out of the Dock. The management window hosts a SwiftUI `NavigationSplitView` in an `NSWindowController`. Finder opens [registered package files](https://developer.apple.com/documentation/uniformtypeidentifiers/defining-file-and-data-types-for-your-app). **Open at Login** uses [SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice).

Each active application ID has its own Swift worker process. The worker sends `SET_ACTIVITY` over the local [Discord RPC](https://docs.discord.com/developers/topics/rpc) socket. Discord controls the short status, visible activities and history. [Music Presence](https://github.com/ungive/discord-music-presence/blob/master/LICENSE.md) and its [RPC serialization code](https://github.com/ungive/discord-rpc/blob/master/src/serialization.cpp) informed the Swift field mapping.

The app uses the hardened runtime and the [Apple Events entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.automation.apple-events). A local ad hoc build can test the menu and package importer. See [Apple’s extension guide](https://developer.apple.com/documentation/safariservices/building-a-safari-app-extension) for signing and [notarization guidance](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) for distribution outside the Mac App Store.

The app icon has a single SVG layer with a [Discord Blurple](https://discord.com/branding) background and a dark variant. The menu bar uses a monochrome SF Symbol. The illustrated cards use the Discord mark from [Simple Icons](https://simpleicons.org/).
