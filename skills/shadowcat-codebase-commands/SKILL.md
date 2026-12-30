---
name: shadowcat-codebase-commands
description: "Use when touching Shadowcat's command list, the agent door for programs or agent keys, dry runs, the generated command list and its tool-test gate, the tab relay, or the tab tools a client or a module offers. Covers src/server/src/{commands,agent}, src/server/src/ws/tabs, src/server/src/http/agent_keys, the client's TabToolRegistry, coreTabTools, ModuleContext.tabTools and agent-rest, src/client/core/src/e2e/tools and examples/agent-python. Invoke shadowcat-codebase-core first; for the WebSocket itself invoke shadowcat-codebase-realtime-sync."
---

# Shadowcat — Commands and the Agent Door

## Purpose

Every operation a person or a program can ask of the server is one entry of one command list. A
browser tab sends an entry as a WebSocket message; a program with a GM's key calls it as a tool of
the agent door (Model Context Protocol over HTTP). What only an open tab can do is offered by the
tab and relayed to it. User view: `docs/site/guides/agents.md`, `docs/site/tools.md`; wire view:
`docs/site/protocol.md` ("The agent door", "Tab tools").

## Key files & seams

Read references/key-files-and-seams.md before editing any of these areas.

| Area | Seam |
| --- | --- |
| Command list | `command_list!` (writes the entry table, `message_name` and `dispatch`), `entries`, `entry`, `CommandEntry` |
| One call | `CallScope`, `in_call`, `current_call`, `dry_run`, `note_follow_on` |
| Door | `accept_agent_key`, `Caller`, `AgentSession`, `call_tool`, `call_route_tool`, `EventsWaitInput` |
| Keys | `agent::keys`, `http::agent_keys`, `AgentKeys` (settings module) |
| Run-time commands | `RuntimeCommands`, `CommandProvider`, `ws::tabs` |
| Client tabs | `TabToolRegistry`, `registerCoreTabTools`, `ModuleContext.tabTools`, `WsClient.registerTab` |

## Hard invariants

- **One list.** Everything that offers operations reads it. `message_name` and `dispatch` have one
  arm per `ClientMsg` kind and no catch-all, so a new kind without a row does not compile.
- **`dispatch` is the one way in for a browser message and for a message-kind tool**, so the session
  pause is checked there once for them. Route tools (`EntryKind::Route`), tab tools and the events
  wait, tab list, shape and REST read tools do not pass through it and make their own checks. A kind
  that belongs to one open connection is refused as dropped (`Outcome::dropped`).
- **A dry run keeps nothing.** `Room::commit_ops_locked` and `Room::broadcast_aux_shared` honour
  the call's scope. Code that saves, sends or starts anything outside those two asks `dry_run()`
  first and names the skipped work with `note_follow_on`.
- **The scope is task-local.** A task started with `tokio::spawn` does not inherit it.
- **A key is accepted only by a route wrapped in `accept_agent_key` whose handler takes a
  `Caller`.** `AuthUser` and `AdminUser` read the login cookie alone, so account, admin and key
  routes refuse a key. The door itself refuses a cookie (`programs_only`), which a browser would
  send along with any web page's request.
- **Only a GM's key works**, its rights are read again on each call, and a refusal never says
  whether a key, document or world exists elsewhere. A detailed `Refusal` goes only to a program.
- **The server never starts a call into JavaScript.** A tab tool call always carries a call that a
  program or a browser made.
- **Every command that is not plumbing and runs on the server has a tool test** that shows what it
  does and what it refuses (`pnpm lint:command-tests`).

## Gotchas

- `commands.json` under `src/types/generated` is written by the `commands` test
  `export_command_list`, so it changes with `cargo test` and `git diff --exit-code` on the
  generated types fails when it is stale.
- The input a program sees differs from the frame: `CORRELATION_IDS` are removed and filled with
  the call's id, and a command that changes something gains an optional `dry_run`.
- A tool call runs on its own task, so a program that hangs up does not stop a change half way.
- The calls of one key run one after another (`AgentSession::turn`). The events wait tool waits under its
  own lock so that it does not hold them up.
- A program can also open the live stream with its key (`/ws?world=`; `ws_handler` takes a `Caller`,
  the route is wrapped for `WorldFrom::Query`). It speaks the same frames as a browser, and the
  connection closes when its agent session ends.
- A program does not count as its owner being online, on a tool call or on the live stream; members
  see an agent mark instead.
- A tab's tool may not have an input field `tab` or `dry_run`: the list adds `tab`.

## Pointers

- Backups as tools: `shadowcat-codebase-backups`. Undo: `shadowcat-codebase-documents-permissions`.
  A program's changes are recorded per key, apart from its owner's tabs; `change_undo` and
  `change_redo` take them back (`Room::put_back_own`).
- Module author's view of tab tools: `docs/site/guides/creating-a-module.md`.
- Relationships: `graphify query "command list dispatch agent door tab tools"`.

## Reference files

| File | Holds | Read it when |
| --- | --- | --- |
| references/key-files-and-seams.md | Per-file map of the list, the door, keys, the tab relay, the client side and the tool tests | editing or locating any of it |
