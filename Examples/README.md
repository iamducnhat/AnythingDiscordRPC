# RPC packages

[Back to AnythingDiscordRPC](../README.md) · [Định dạng gói bằng tiếng Việt](../Documentation/Notes.vi.md)

To share a game, use [Chess.com for Safari](Chess.com.discordrpc) or [Chess.com for Chrome](Chess.com%20-%20Chrome.discordrpc). Both files include an application ID. The [setup guide](../Documentation/Chess.com.md) covers the board image and browser permissions.

## Write a card

A `.discordrpc` file is a UTF-8 JSON document. [Studio](Studio.discordrpc) and [Chess](Chess.discordrpc) show fixed text. [Example](Example.discordrpc) adds a display name and an image. Open the raw file in a text editor and use your **Application ID** from the [Discord Developer Portal](https://discord.com/developers/applications).

```json
{
  "version": 1,
  "name": "Studio",
  "applicationID": "PASTE_YOUR_DISCORD_APPLICATION_ID_HERE",
  "source": "static",
  "activityType": "playing",
  "statusDisplay": "details",
  "details": "Drawing a village in code",
  "state": "Adding lights to the windows"
}
```

Replace the placeholder with the 17 to 20 digits of your ID and leave the quotes in place. No bot token or client secret is needed. Double-click the file in Finder or use **Manage RPC… → Import RPC Package…**. The import dialog also reads legacy `.json` profiles.

## Card fields

| Field | How to use it |
| --- | --- |
| `version` | Use `1` for a simple package or `2` to offer choices in the app. |
| `name` | Label in the package list. Importing the same name prompts you to replace the saved definition. |
| `applicationID` | Discord application ID, as a string. Enabling a second package with the same ID switches to it. |
| `source` | Use `static` for fixed text, `automation` for Apple Events or `localState` for a local reader. |
| `displayName` | Card title. Omit it to use the name registered with Discord. |
| `activityType` | `playing`, `listening`, `watching` or `competing`. |
| `statusDisplay` | Choose `name`, `details` or `state` for the short status. |
| `details`, `state` | First and second lines. Use `detailsURL` and `stateURL` for optional HTTPS links. |
| Images | Use `largeImageURL` for a public HTTPS image or `largeImageKey` for an uploaded asset. Use `largeImageText` for the tooltip. The same fields are available with the `small` prefix. |
| `buttons` | Up to two objects with a `label` and an HTTPS `url`. |

## Packages that follow an app

- [Codex](Codex.discordrpc) uses the [built-in session reader](../Integrations/CodexPresence/README.md). No hook is needed for this package.
- [Chess.com](../Documentation/Chess.com.md) checks the selected tab. Safari can follow the visible board with **RPC Board Reader**. Chrome relies on the `fen` query parameter. Both packages put the piece placement in a ChessVG image URL and can show the name alone when the position is missing.
- [Apple Music](Apple%20Music.discordrpc) declares read-only properties by Apple Event code and uses field names such as `{title}` and `{artist}` in the card. Its lookup uses Apple’s catalog to match artwork and links. `includeTrackTimestamps` controls progress. `pauseBehavior` accepts `clear` or `showPaused`.

Review HTTPS destinations as well as field names before using a package. A template can send values from an app to Discord or include them in a lookup. Turn off sharing before replacing an active package if you want to review it first.

## Choices in the management window

[Apple Music](Apple%20Music.discordrpc) is a version 2 example. **Show in Discord status** changes the short status between **Song title** and **Artist name**. The full card keeps both lines.

Each item in `options` has an `id`, `title`, `defaultChoice` and `choices`, plus optional `help`. A choice has an `id`, `title` and `changes`. One option can control each of `activityType`, `statusDisplay`, `displayName`, `details`, `state`, `includeTrackTimestamps` and `pauseBehavior`.

Keep IDs stable when revising a package. Replacing it retains choices the new definition still supports. **Export RPC Package…** saves a copy with the current choices as defaults.
