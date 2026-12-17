# How the packages work

[AnythingDiscordRPC](../README.md) · [Package format](../Examples/README.md) · [Tiếng Việt](Notes.vi.md)

## Chess.com

[Safari](../Examples/Chess.com.discordrpc) and [Chrome](../Examples/Chess.com%20-%20Chrome.discordrpc) use Apple Events to read the selected tab’s URL in the first browser window. The packages look for HTTPS pages on `chess.com` or `www.chess.com`. Each package lists supported paths under `urlRoute.artwork.fallbackPaths`. The reader ignores a two-letter language prefix and matches whole path segments, so `/vi/game/live/123` qualifies and `/game/live-news` does not.

For Safari, [RPC Board Reader](../Integrations/SafariChess/Resources/Board.js) looks for the largest visible board in the main document. It skips moves in progress, then reports changes and refreshes a visible position about every four seconds. The [native handler](../Integrations/SafariChess/SafariExtensionHandler.swift) checks the active page and excludes private tabs. The app reads a matching [snapshot](../Integrations/SafariChess/SafariBoardSnapshot.swift) for up to 12 seconds.

The visible board takes priority. If the reader has no current position, the app looks for a single `fen` query parameter. Chrome uses this URL method exclusively. The app checks that the piece placement has eight rows of eight squares each. It does not try to decide whether the position is legal.

The [ChessVG image URL](https://chessvg.com/board-image-api) includes the piece placement and requests Staunty pieces on a green and cream board. The Discord activity omits the page URL, game ID and remaining FEN fields. On a recognized page without a position, the app sends the name alone.

[Set up Chess.com](Chess.com.md) · [Safari App Extensions](https://developer.apple.com/documentation/safariservices/building-a-safari-app-extension) · [Chess.com integration guidance](https://support.chess.com/en/articles/9650547-what-is-the-pubapi-and-how-do-i-use-it)

## Other sources

[Codex](../Integrations/CodexPresence/README.md) follows the most recently active local session. The top line shows activity such as **Thinking**. Below it, the card shows the model and token count. After six quiet seconds, it cycles through the models used while sharing. Hover over the image for the total. The timer starts when the reader first counts tokens and keeps running while the card says **Ready**. The built-in reader draws on [codex-rpc](https://github.com/SSHdotCodes/codex-rpc).

[Apple Music](../Examples/Apple%20Music.discordrpc) looks up the track, artist and album in [Apple’s catalog](https://developer.apple.com/library/archive/documentation/AudioVideo/Conceptual/iTuneSearchAPI/UnderstandingSearchResults.html). It prefers a 1024 × 1024 cover and falls back to the original size. Track information and progress can appear while the lookup runs. Where Apple supplies the links, the cover opens the album or single, the song opens the track and the artist’s name opens their page. Other viewers can also see an [Open in Apple Music button](https://discord.com/developers/discord-social-sdk/development-guides/setting-rich-presence#setting-buttons). Pausing or stopping playback clears the card by default.

The Music example uses the public application ID in [NextFire’s project](https://github.com/NextFire/apple-music-discord-rpc/blob/main/music-rpc.ts). The [test fixture](../Tests/Fixtures/Apple%20Music.discordrpc) uses the ID from [Discord’s sample](https://github.com/discord/discord-rpc/blob/master/examples/send-presence/send-presence.c). It exercises the same importer with `{title}`, `{artist}`, `{album}` and `{status}`. See the [package format](../Examples/README.md) for pause settings and timestamps.

## From a package to a Discord card

Packages contain JSON. The app reads the fields they declare and does not execute code from the file. An `automation` source supplies a `bundleIdentifier` and read-only Apple Event properties from the app’s scripting dictionary. It can map `activeValues` and `idleValues`, read duration and playback position, and use `artworkLookup` to match results from an HTTPS endpoint. Review the destination and the fields included in the request before sharing.

The menu uses AppKit’s `NSStatusItem`. `LSUIElement` keeps the app out of the Dock. The management window hosts a SwiftUI `NavigationSplitView` in an `NSWindowController`. Finder opens [registered package files](https://developer.apple.com/documentation/uniformtypeidentifiers/defining-file-and-data-types-for-your-app). **Open at Login** uses [SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice).

Each active application ID has its own Swift worker process. The worker sends `SET_ACTIVITY` over the local [Discord RPC](https://docs.discord.com/developers/topics/rpc) socket. Discord controls the short status, visible activities and history. [Music Presence](https://github.com/ungive/discord-music-presence/blob/master/LICENSE.md) and its [RPC serialization code](https://github.com/ungive/discord-rpc/blob/master/src/serialization.cpp) informed the Swift field mapping.

The app uses the hardened runtime and the [Apple Events entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.automation.apple-events). A local ad hoc build can test the menu and package importer. See [Apple’s extension guide](https://developer.apple.com/documentation/safariservices/building-a-safari-app-extension) for signing and [notarization guidance](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) for distribution outside the Mac App Store.

The app icon has a single SVG layer with a [Discord Blurple](https://discord.com/branding) background and a dark variant. The menu bar uses a monochrome SF Symbol. The illustrated cards use the Discord mark from [Simple Icons](https://simpleicons.org/).
