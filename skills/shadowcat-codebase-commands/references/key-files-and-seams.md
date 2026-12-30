Part of the shadowcat-codebase-commands skill.

# Commands and the agent door: key files and seams

## Command list (`src/server/src/commands`)

- `command_list!` rows name a `ClientMsg` variant, its input type, `EntryKind`, `changes`,
  `RunsOn` (server or tab), `DryRun` (supported or not applicable), an optional result type, the
  handler and a description. `AGENT_ENTRIES` holds what only the door has; `route_list!` declares
  the web-route operations.
- `CallCtx` (state, room, permission context, time) is what a handler works with. `Outcome` is
  done with an optional reply frame, or refused with a `Refusal` and the frame a browser gets.
- `call`: `CallScope` gathers a `CallReport` (commands, frames, follow-on work, notes) from
  `commit_ops_locked` and `broadcast_aux_shared`. `budget_owner` charges rate budgets to the
  key inside a call, so a program and its owner do not use up each other's.
- `shape`: `tool_input_schema`, `described_shape` (cuts Rust examples out of descriptions).
- `runtime`: `RuntimeCommands` holds commands added while the server runs. `register` replaces a
  provider's set and leaves out a name that is malformed or built in; `find` picks the provider
  (the tab focused last, or the one in `tab`) and refuses with `NO_TAB` when none is open; `remove` drops a provider.

## Door (`src/server/src/agent`)

- `auth`: `accept_agent_key` (with a `WorldFrom` naming how the route names its world), `Caller`,
  `AgentIdentity`, `gm_of`. Only `Bearer sck_…` counts as a key.
- `keys`: a key is the row id plus 32 random bytes; the row stores the SHA-256 of the secret.
  Routes `/api/me/agent-keys` (`http::agent_keys`), cookie only.
- `door`: `POST /api/worlds/{id}/mcp`, no protocol session between requests.
- `session`: `AgentSession` lives in memory; it starts at the first call, ends on revoke,
  eviction or `IDLE_MS` without a call (`spawn_session_sweep`), and keeps the room loaded.
- `tools`: `list` (server tools plus the open tabs' tools), `call_tool`. A refusal after some
  changes were saved names them (`naming_saved`).
- `route_tools`: the operations a browser makes as web requests (documents, assets, members,
  settings, backups). Each calls the function its route calls; `must_be_here` refuses an item of
  another world. A file a tool returns is at most `FILE_BYTES`.
- `result`: a long answer is sent in parts of `PART_BYTES`; `read_rest` reads on.
- `events`: `EventsWaitInput` asks and `EventsPage` answers: changes after a number, each shown by the rights its documents
  had when it was made.
- `describe`: the shapes tool (`DescribeInput`). `world_of`: which world an item belongs to.

## Tab relay (`src/server/src/ws/tabs.rs`)

- A tab sends `tab_register` (with how long ago it had focus) and `tab_focus`, receives
  `tab_call`, answers `tab_result` (a `TabImage` may go beside the value; `RuntimeAnswer`
  carries it and the door adds an image block). It is offered only to programs of its own user, whether or not
  it has had focus; a call with no `tab` goes to the one focused last. `Connected` removes it when
  the socket goes.
- Limits: `CALL_LIMIT` per call, `MAX_TOOLS` and `MAX_DECLARED_BYTES` per tab. A timeout or a
  closed tab says the work may have been done.
- `call_command` is a browser asking for a command of its own tabs, answered from its own task.
- The tab list tool (in `AGENT_ENTRIES`) tells a program the open tabs.

## Client

- `TabToolRegistry` (`@shadowcat/core` `tab-tools.ts`): `register` for a module's tool (named
  `<module id>__<name>`, removed by `removeModule` on unload), `answer` for a built-in command that
  runs in the tab, `call` (a thrown `TabToolRefusal` gives its reason; anything else, and an
  answer that is not JSON, is `failed`). A tool that returns a `TabToolImage` answers with a
  picture; element_picture (a `panel` or a `selector`, `match` among several) is the core one
  (`shell` `elementPicture.ts`).
- `WorldSession.tabTools` sends the list with `WsClient.registerTab` and answers calls with
  `WsClient.answerTabCall`. `Table.svelte` adds the engine's own with `registerCoreTabTools`
  (`shell` `coreTabTools.ts`). A core tool drives the same state the screen uses, through
  `AppContext` seams, never a second path.
- `agent-rest` (`listAgentKeys`, `createAgentKey`, `revokeAgentKey`); `AgentKeys` is the
  Settings > Agents screen. `WsClient` `onAgentPresence` fills `AppContext.agents`.

## Tool tests and example

- `src/client/core/src/e2e/tools`: each drives a real test server through the door
  (`support.ts`: `makeKey`, the `Agent` wrapper, watching tabs). One `describe("tool <name>")`
  block per command with `it("does: …")` and `it("refuses: …")`; `scripts/check-command-tests.mjs`
  reads them. Run with `pnpm --filter @shadowcat/core test:e2e`, which also needs the Python
  environment of `examples/agent-python`.
- `docs/site/tools.data.ts` builds the tools page from `commands.json`.
