Part of the shadowcat-codebase-realtime-sync skill; read it before touching the tab or undo frames, an error frame the client must report, or how the socket closes.

# Tab frames, undo frames and closing

- A tab offers tools to programs over its own socket: `tab_register`, `tab_focus`, `tab_call`,
  `tab_result`, relayed by `ws::tabs` (client: `WsClient.registerTab`,
  `WsClient.answerTabCall`). A browser's own `call_command` is answered from its own task, so the
  connection loop does not wait. See `shadowcat-codebase-commands`; commands added while the server
  runs are in `RuntimeCommands` (`commands::runtime`).
- Undo: `undo_change` (a named change), `change_undo` / `change_redo` (the sender's newest, or
  inside a program's call its key's), all answered by `undo_result` or `undo_error` under the
  session pause rule (`shadowcat-codebase-documents-permissions`).
- A frame the server cannot take answers `bad_message`, which reaches the client's
  `onError` handler.
- `webSocketConnect` closes its socket on the browser's page-hide event, so a closed or left page stops counting as
  online at once. A tab that only goes to the background keeps its socket, which its tab tools need.
- A write that needs a safety copy makes it under `publish_guard` (`Room::checkpoint_step`,
  `shadowcat-codebase-backups`).
