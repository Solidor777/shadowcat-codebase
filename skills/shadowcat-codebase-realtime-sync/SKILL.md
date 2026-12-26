---
name: shadowcat-codebase-realtime-sync
description: "Use when touching Shadowcat realtime: WebSocket transport, per-world rooms, broadcast/egress, sequence numbers + resync, the client document store and optimistic/rollback, sessions/auth, user accounts (admin-created) and world invite/accept seating, live search, the scene-addressed out-of-band relays (ping/emote/vfx/shared ruler) and their shared `ws::scene_broadcast_permitted` admission, the typed correlated-request rejections, the session pause, presence, portal offers, module placements, the route prefix (`apiPath`/`wsUrl`), self-service account routes, or the `randomUuid` id source. Covers src/server/src/{ws,http,auth} + src/client/core store. Invoke shadowcat-codebase-core first."
---

# Shadowcat — Realtime & Sync

Orientation for the realtime transport (ws/http/auth) and the client store with optimistic
application + rollback.

## Purpose

The client sends intents over a WebSocket; the server validates, applies, and broadcasts ordered
events to per-world rooms. Every broadcast carries a per-world monotonic sequence number; clients
detect gaps and resync from a bounded event buffer or a snapshot. The client may apply intents
optimistically and roll back on divergence.

## Key files & seams

The per-file map of ws, http, auth and the client store: Room and move execution, rate limiters, shutdown drain, protocol, connection loop, frame admission limits, sessions, throttling, accounts and invites, eviction, the route prefix, presence, the session pause, portal offers, module placements, WsClient and the stores. Read references/key-files-and-seams.md before editing any of those files or when you need to know which seam owns a behavior.

## Hard invariants

- **Ordered, recoverable realtime**: every broadcast carries a per-world
  monotonic seq from an atomic counter; clients gap-detect and resync from the `RingBuffer` or a
  full snapshot.
- **Optimistic with rollback**: `OptimisticClient` applies locally tagged with
  an intent id; the server confirmation reconciles; divergence rolls back to `DocumentStore`.
  `appliedSeq` is identical across the two so the derived watermark holds
  [[render-from-optimistic-view]].
- **`OptimisticClient.applyCommand` confirms a self-authored intent BY ID.** `Room::publish_intent` (the
  call `ws::conn`'s `Intent` arm makes) stores the intent id on `StoredCommand.intent_id`;
  `send_filtered_event` puts it on `ServerMsg::Event.intent_id` for the AUTHOR only (every other
  recipient gets `None`); `WsClient` passes it to `OptimisticClient.applyCommand(cmd, intentId)`,
  which removes only the pending entry with that id. `None` (another author's event, or a write that
  came through `Room::publish`, such as an HTTP route, which carries no intent id) removes nothing,
  and so does an id that is no longer pending. `OptimisticClient.reject` also removes by `intentId`.
  A lost or reordered response therefore cannot shift any later confirm. An intent that gets neither
  an `Event` nor a `Reject` stays pending until the connection drops: `WorldSession`'s
  `onDisconnected` handler records the intents already sent on the closed transport, and after the
  resync `#undoLostIntents` rejects those still pending and reports them through
  `onIntentsLost(false)`. When `role_changed` swaps in a new session, the old one reports its offline-queued
  changes as `onIntentsLost(false)` and its sent-but-unconfirmed ones as `onIntentsLost(true)`
  (the server may have saved them). Any change to confirm matching keeps that id match.
- **`egress_loop`'s `tokio::select!` is `biased;`**: the graceful-shutdown arm (`shutdown.changed()`)
  is first and the heartbeat second, so a busy room cannot defer a close or dead-peer detection; then
  `egress_loop::erx` (this connection's direct replies, including `Reject`) ahead of
  `egress_loop::rx` (the room broadcast), so an earlier intent's `Reject` reaches the client before a
  later intent's `Event` and the client rolls back in the order the server decided.
- **Socket-buffer backpressure is non-portable** — `SO_SNDBUF`/`SO_RCVBUF` are advisory; test the
  generic egress sink with a credit-gated `Sink`, not real-socket TCP backpressure
  [[socket-buffer-backpressure-nonportable]].
- **Debounce on the leading edge, arm only when idle** (or cap max staleness) — re-arming on every
  event starves under load [[debounce-leading-edge-not-trailing-rearm]].
- **Check-then-act across two pool queries needs one transaction** [[two-query-guard-needs-tx]].
- **`Room.tx`/`RingBuffer` carry `RoomEvent`, never `Arc<ServerMsg>` directly, for the `Event`
  case.** `Room.tx: broadcast::Sender<RoomEvent>` and `RingBuffer.events: VecDeque<RoomEvent>` —
  the internal broadcast/ring element is `RoomEvent { Event(Arc<StoredCommand>), Other(Arc<
  ServerMsg>) }` (`ws::room`), not the client-facing wire type. The client-facing
  `ServerMsg::Event` shape is reconstructed only at `send_filtered_event`, the single
  serialization point — every other consumer of a broadcast/ring entry sees the unredacted
  `StoredCommand` (command plus its commit-time snapshot), never a pre-redacted wire frame.
- **A program on the live stream is not presence.** `ws_handler` also takes a program's agent key
  (`/ws?world=`, `Caller`, `WorldFrom::Query`); that connection ends with its agent session
  (`program_ended`) and skips `presence_connect` and `presence_disconnect`.

## Gotchas

Per-feature traps: egress test harnesses, malformed Intent frames, Hello and snapshot, live search, correlated-request rejections, client id source, audio frames, the ping/ruler/emote/scrolling-text relays, MoveRequest and MoveStream, and the Egress::Frame payload. Read references/gotchas.md before changing egress, resync, relays, move streams or client ids. One rule from that file holds on every change: **permissions filter every broadcast per recipient** — hidden fields are stripped before transmission by default; only game state may be sent-then-hidden, never personal user information.

## Reference files

| File | Holds | Read it when |
|---|---|---|
| references/key-files-and-seams.md | The "Key files & seams" section: file-by-file map of ws, http, auth and the client store | Editing or locating code in those areas |
| references/gotchas.md | The "Gotchas" section: egress, resync, correlated requests, relays, audio, move streams, docs ratchet | Changing any of those behaviors, or debugging them |
| references/admin-password-floor-and-field-errors.md | The admin password length floor (twelve characters), who calls `validate_password_policy`, `UnprocessableField` bodies, config-admin startup failure | Touching account creation, password change/reset, first-run setup or config-seeded admins |
| references/tab-frames-undo-and-close.md | Tab relay frames, undo frames, `bad_message`, close when the page is left | Touching those frames or the socket lifecycle |

## Pointers

- A server operation never depends on an open tab: see the invariant in `shadowcat-codebase-core` and `http::detach::run_mutations_to_completion`.
- **Generated API** — `/api/rust/shadowcat/ws/`, `/api/rust/shadowcat/http/`,
  `/api/rust/shadowcat/auth/` (rustdoc, private items included),
  `/api/ts/modules/_shadowcat_core.html` (TypeDoc — the client `store` module). Produce with
  `pnpm build:all`.
- Rationale: `docs/design/ARCHITECTURE.md` §2 (invariants 1-4) + §3 (tokio/axum/sqlx/argon2).
- Relationships:
  `graphify query "websocket room broadcast egress optimistic rollback store session auth"`.
- History: [[m6a-client-core]], [[m6c-1-search]], [[m6c-2-live-search]].
