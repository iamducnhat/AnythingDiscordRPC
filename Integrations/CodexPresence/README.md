# Codex presence

The Codex package uses the built-in Swift rollout reader. Enable it in **Manage RPC…**. The reader observes the local `sessions` folder under `CODEX_HOME` or `~/.codex` while Codex Desktop or CLI is running. It follows the most recently active primary local session. Discord uses **Codex** as its compact status name. The activity details show the current status above the latest model and its token count. New activity takes priority, and after six quiet seconds the card cycles through the models used during the sharing window. The artwork tooltip shows the combined total. The elapsed timer starts with the first counted usage and continues while the card is idle. Project names, paths, thread IDs, prompt text, and command data stay local.

The rollout is a local file format and can change across Codex releases. Approvals or requests visible in the UI can be absent from the persisted event stream. The reader cannot identify the selected chat in the Codex sidebar or observe activity running exclusively on another machine.

The counter starts at zero each time sharing begins and reads response usage records or cumulative snapshots from older rollouts. Per-model counts use the model recorded in the active turn settings. Usage with no recoverable model is included in the combined total. For older rollouts with missing history, the first observed cumulative total sets the baseline. Discord displays large totals with `k`, `M`, or `B`.

The rollout approach follows [codex-rpc](https://github.com/SSHdotCodes/codex-rpc). [claude-rpc](https://github.com/rar-file/claude-rpc) uses lifecycle hooks and a local state file. Codex's upstream [rollout policy](https://github.com/openai/codex/blob/main/codex-rs/rollout/src/policy.rs) defines which events are persisted.

## Optional hook adapter for legacy file profiles

The Python adapter continues to support profiles configured to read `Inputs/codex.json`. It consumes Codex lifecycle hooks and writes a small state file. From each hook payload, it uses `hook_event_name` and the allow-listed `permission_mode` value `plan`. It ignores prompt text, tool names and arguments, tool output, model names, working directories, thread IDs, and credentials.

The adapter writes only `status`, `detail`, `updatedAt`, and, while a turn is active or just finished, `startedAt` to `~/Library/Application Support/AnythingDiscordRPC/Inputs/codex.json`. It writes atomically with file mode `0600`. A background heartbeat refreshes `updatedAt` every 25 seconds while Codex is open. A finished turn stays visible briefly, then changes to idle. The heartbeat stops when the Codex process exits. This keeps active and idle states fresh for the app's 90-second input timeout.

The hook command is `/usr/bin/python3 /absolute/path/to/codex-presence.py`. Register it for the events below in Codex's hooks configuration, using an empty matcher or no matcher. The command exits successfully and produces no model-visible output. For `Stop`, it writes an empty JSON object so the hook's output is valid JSON without steering another turn.

| Hook event | Published status | Detail |
| --- | --- | --- |
| `SessionStart`, `SessionEnd` | `idle` | `Idle` |
| `UserPromptSubmit` | `active` | `Working`, or `Planning` when `permission_mode` is `plan` |
| `PreModelRequest`, `PostModelRequest` | `thinking` | `Thinking` |
| `PreToolUse` | `tool` | `Using a tool` |
| `PostToolUse` | `thinking` | `Thinking` |
| `PermissionRequest` | `waiting` | `Waiting for approval` |
| `PreCompact` | `thinking` | `Compacting context` |
| `PostCompact` | `thinking` | `Thinking` |
| `SubagentStart` | `tool` | `Delegating work` |
| `SubagentStop` | `thinking` | `Reviewing work` |
| `Stop` | `finished` | `Finished` |
| `Interrupt` | `finished` | `Interrupted` |

The user-level hooks file is `~/.codex/hooks.json` unless `CODEX_HOME` points elsewhere. Codex also accepts inline hooks in `config.toml`. The documented hook API reports turns and tool events in Codex CLI and Codex Desktop. In Desktop, review and trust the configured hook in Settings > Hooks before it runs. The app-server protocol provides richer turn and item notifications to an app that owns a Codex client session.

Some states have no distinct documented hook event. A completed turn that is waiting for the user maps to `finished`. An open or focused chat with no current turn maps to `idle`. Hooks do not report selected-thread changes, UI focus, hosted tool progress, or a generic `Notification` event. With concurrent sessions, this shared snapshot reflects the most recently observed lifecycle event and cannot identify which chat is visible. The adapter ignores unsupported events and does not infer state from saved chat history.

Codex hook payloads may contain private content, but this adapter reads only the fields above and stores none of the remaining input. The built-in snapshot omits session identity, prompt text, command content, and paths. It bounds hook input at 32 MiB and ignores oversized or malformed payloads without changing the current snapshot.

See the [Codex Hooks documentation](https://learn.chatgpt.com/docs/hooks) for event contracts, hook trust, and Desktop setup. See the [Codex app-server documentation](https://learn.chatgpt.com/docs/app-server) for the client-owned event protocol.
