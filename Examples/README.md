# RPC packages

[Back to AnythingDiscordRPC](../README.md) · [Định dạng gói bằng tiếng Việt](../Documentation/Notes.vi.md)

The library starts empty. Download the raw file for any example you want to try.

[Write a card](#write-a-card) · [Add your own controls](#choices-in-the-management-window) · [Send updates from your own app](#update-a-card-from-your-own-app)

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

## Choices in the management window

[Studio Modes](Studio-Modes.discordrpc) defines two controls in **Manage RPC… → Display**. **Scene** sets the activity type, title and both lines. **Short status** chooses which text appears under your name.

To write your own scene, change the `title` and `changes` in the choice with `"id": "screen"`. For example, replace that choice with this one.

```json
{
  "id": "screen",
  "title": "Render",
  "changes": {
    "activityType": "watching",
    "displayName": "Render queue",
    "details": "Village at night",
    "state": "Lighting pass"
  }
}
```

Use `version` 2. An `options` array can hold up to 16 controls, each with 1 to 16 choices. Every control has an `id`, `title`, `defaultChoice` and `choices`. Add `help` if the label needs context. Each choice needs an `id`, `title` and `changes`. Set `defaultChoice` to one of its choice IDs.

Only one control can change a given field. The supported fields are `activityType`, `statusDisplay`, `displayName`, `details`, `state`, `includeTrackTimestamps` and `pauseBehavior`. Edit the file itself to change images, buttons or the data source.

Keep IDs stable to preserve selections when replacing a package. **Export RPC Package…** makes your current choices the defaults and keeps the other choices available.

## Update a card from your own app

A local script can keep your card up to date by writing a small JSON file. For example, save this package as `Render.discordrpc`, set your Application ID and import it once.

```json
{
  "version": 1,
  "name": "Render",
  "applicationID": "PASTE_YOUR_DISCORD_APPLICATION_ID_HERE",
  "source": "localState",
  "activityType": "watching",
  "displayName": "Render queue",
  "details": "{shot}",
  "state": "{progress}",
  "localState": {
    "file": "render.json",
    "fields": ["shot", "progress"],
    "maximumAgeSeconds": 90
  }
}
```

Create `~/Library/Application Support/AnythingDiscordRPC/Inputs/` if needed. Have your script write the following to `render.json` in that folder. Only put information you want to share in the fields you select.

```json
{ "shot": "Village at night", "progress": "Frame 36 of 120" }
```

Turn on sharing for **Render**. Each field must be a string. Update the file as the render progresses. If the file is missing or more than 90 seconds old, this package stops showing the activity. You can set `maximumAgeSeconds` between 10 and 300.

## Packages that follow an app

- [Codex](Codex.discordrpc) uses the [built-in session reader](../Integrations/CodexPresence/README.md). No hook is needed for this package.
- The [browser examples](../Documentation/Notes.md#browser-permissions) read the selected tab on Chess.com. Safari can follow the visible board with **RPC Board Reader**. Chrome relies on the `fen` query parameter. Both packages put the piece placement in a ChessVG image URL and can show the name alone when the position is missing.
- [Apple Music](Apple%20Music.discordrpc) declares read-only properties by Apple Event code and uses field names such as `{title}` and `{artist}` in the card. Its lookup uses Apple’s catalog to match artwork and links. `includeTrackTimestamps` controls progress. `pauseBehavior` accepts `clear` or `showPaused`.

Review HTTPS destinations as well as field names before using a package. A template can send values from an app to Discord or include them in a lookup. Turn off sharing before replacing an active package if you want to review it first.
