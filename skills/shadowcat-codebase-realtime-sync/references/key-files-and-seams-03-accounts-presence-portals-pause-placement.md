Part of the shadowcat-codebase-realtime-sync skill; read it when touching self-service account routes, the route prefix, frame admission limits, presence, the modules-changed frame, portal offers, the session pause, module placements or the present-note relay. Part 03 of 03 of "Realtime & Sync: key files and seams"; the index is key-files-and-seams.md.

Continues "Key files & seams" from key-files-and-seams-02-protocol-http-auth-client.md.

- **Self-service accounts** (`http::routes`, routed in `http::router`): `change_own_password`,
  `put_profile`, `put_avatar`/`delete_avatar`, and `get_member_avatar` (world-scoped: the caller
  and the target must both be members of that world). `change_own_password` spends the
  `password_change:u:<user id>` bucket of `http::throttle::AuthThrottle`
  (`PASSWORD_CHANGE_PER_MIN_PER_ACCOUNT`) BEFORE any Argon2 work, runs exactly one verify on every
  path (a missing hash still verifies a throwaway `anti_enumeration_phc` hash), clears the
  account's session rows and calls `RoomRegistry::evict_user`, which broadcasts `ServerMsg::Evicted` so every live
  socket of that account (the caller's own included) closes and must sign in again. `data::repository::WorldMemberRow` carries `colour`, `pronouns` and `has_avatar`; avatar
  bytes never ride a roster listing. A client's roster picks up a profile change only on
  reconnect.
- **Frame admission** (`ws::conn::client_frame::parse_client_msg`): `ClientMsg` is internally
  tagged, and serde buffers every non-tag field before a variant deserializer runs, so a bound
  inside a variant never limits that allocation. The function bounds the frame first:
  `MAX_CLIENT_MSG_DEPTH` nesting, and `MAX_NON_INTENT_FRAME_BYTES` for every message except
  `ClientMsg::Intent` (bounded by the transport's `WS_MAX_MESSAGE_BYTES`). A payload that can
  exceed the non-intent cap must travel as an intent, never as a new typed frame.
- **Route prefix**: `Config.route_prefix` (normalized by `config::normalize_route_prefix`; read
  only through `Config::base_path`). `http::router` nests the whole application under it and
  nothing answers outside it; `http::embed::static_handler` strips it for the embedded-file lookup
  and the served `index.html` publishes it as `window.__SHADOWCAT_BASE__`. Client code reads it
  through `apiPath` and `wsUrl` (`@shadowcat/core` `base-path`); a bare `/api/...` or `/ws` literal
  in client code is a defect.
- **Presence**: `Room.presence` counts live connections per user; `Room::presence_connect` and
  `presence_disconnect` return true only on the 0<->1 transitions, and `ws::conn` then
  `broadcast_aux`es `ServerMsg::Presence` to every connection in the room. Out-of-band: no seq,
  never in the replay buffer, so it carries transitions only. The starting snapshot rides on
  `ServerMsg::Welcome.online_users`, read from `Room::presence_online` (the same map, the
  receiving user included, built after their own `presence_connect`), so a late joiner never
  waits for another member's next transition. The lag replay covers sequenced events only, so
  `egress_loop` keeps the set it has told its client (`egress_loop::told_online`) and, after a broadcast lag,
  sends the differences from `Room::presence_online`. The client surface is `WsClientHandlers.onPresence`
  and `AppContext.presence`.
- **`ServerMsg::MemberProfile{user, username, colour, pronouns, has_avatar}`**: the member's
  roster row, out-of-band like `Presence`. Two senders. `RoomRegistry::broadcast_member_profile`
  sends it into every live room of each world `worlds_for_user` seats the user in (a world with
  no live room is skipped; its next `Welcome` roster read carries the stored profile);
  `http::routes`'s `put_profile`, `put_avatar` and `delete_avatar` call it after the write.
  `RoomRegistry::announce_member_seated` sends it into the one world's live room after a seating;
  **every path that seats a member must call it** (`http::routes::add_member` and
  `accept_invite` do), or that world's connected clients never list the new member until their
  next `Welcome`. Both senders build the frame in `member_profile_frame` from
  `SqliteRepository::member_profile`, which returns a `MemberProfileRecord` and reads no avatar
  bytes, so a receiver derives the image URL with `avatarUrl` and fetches it. The announce is
  best effort: a failure is logged with `tracing::warn` and never fails the seating request.
- **A hand-built `Welcome` carries `online_users`**: the Rust variant and the `wire.ts` Zod arm
  both require it, so every struct literal (`ws::protocol` tests) and every client mock
  (`mock-server`) lists the field or fails to build or parse.
- **`ServerMsg::ModulesChanged`** (no payload) is broadcast by
  `http::module_routes::set_world_enabled_modules` after a GM saves the enabled set; every client
  re-runs its own module reconcile. A new `ServerMsg` needs its Rust variant, the generated type,
  a Zod arm in `wire.ts` and a `WsClientHandlers` hook; `wire.test` carries a per-tag table that
  fails until the new tag is listed.
- **Session pause** (`ws::session_pause`): one rule for every refusal path. The decision for a
  document write is `writes_refused`; the `ClientMsg::Intent`
  arm of `ws::conn` asks `intent_refusal` (which wraps it) and the HTTP document write path
  (`http::routes::write_ops`) asks it directly, answering `AppError::Conflict` (HTTP 409); typed requests (`MoveRequest`, a `ChoosePortal` that
  picks a destination, the twelve combat intents) ask `msg_refusal`, classified by `blocks_msg`.
  `ClientMsg::combat_request_id` is the one list of the combat intents `blocks_msg` reads. A refusal is a `MoveError`, `PortalChoiceError` or `CombatError` carrying `RejectReason::Paused`,
  which `WsClient` maps to `SessionPausedError`; an intent refusal is a `Reject`. A GM is never
  refused, and server-authored writes (`WriteOrigin::CombatTransition`, region triggers) never
  route through it. A new typed request that moves a token or runs combat must be added to
  `blocks_msg` and `paused_reply`, and a new engine `doc_type` to `DOC_TYPE_CLASSES`.
- **Portal offers** (`ws::room::portal`): `Room.portal_offers` holds one short-lived `PortalOffer`
  per token (a newer offer replaces it; `PORTAL_OFFER_TTL_MS`). Every writer holds
  `publish_guard`, which serializes the table. `ServerMsg::PortalOffer` carries labels and option
  indices only, never coordinates; `ws::conn` delivers it to GM connections and, for a region
  visible to all, the token's effective owner. `handle_choose_portal` validates the answer and
  applies it through the same funnel a fixed `Teleport` uses (`apply_teleport_to`). Every
  `PortalChoiceError` shares one wording for a non-GM caller (`portal_choice_wire_message`), so a
  player cannot learn whether an offer, token or portal exists, a rate-limited one (`PortalChoiceError::RateLimited`) included: opening and answering a portal spend the shared `WsState::message_rate` bucket, like `PlaceEffect`. The client waits for the reply with
  `WsClient`'s `portalPending` silence-window map, because success sends no frame.
- **Module placements** (`ClientMsg::PlaceEffect`, `ws::conn`'s `handle_place_effect` ->
  `Room::place_effect`): the effect set comes from a module manifest declaration, never from the
  client, and `Room::place_declared` asks a non-GM for READ on the target scene through
  `ws::scene_broadcast_permitted` (a refusal reads as `PlaceEffectError::UnknownScene`), so a manifest's `who: player` placement still cannot target a scene the player cannot read; success sends NOTHING (the broadcast `Event` of the placed region's Create confirms it)
  and a rejection is a `PlaceEffectError` to the requesting connection only, worded by
  `place_effect_wire_message` per world role. The write runs under `WriteOrigin::ModulePlacement`.
  A server-wide task started in `http::serve_with` (`spawn_placement_expiry_sweep`, period
  `PLACEMENT_EXPIRY_PERIOD`) deletes placed regions whose declared duration has passed, and ends
  with the shutdown request.
- **Present note** (`notes::handle_present_note`): a GM-only, out-of-band relay
  (`ClientMsg::PresentNote` -> `ServerMsg::PresentNote` through `Room::broadcast_aux`). It spends
  the shared `vfx_rate` bucket (`VFX_RATE_PER_MIN`, the one `/fx` and `PlayVfx` spend) after the
  GM gate, requires a `note` of this world whose `permissions.default` is above `DocRole::None`,
  and never widens access; a refusal is a `ChatError`.
- **Shutdown** (`http::serve_with`): both the caller's shutdown future and
  `WsState::trigger_shutdown` (used by the admin restore route) stop the serve loop and run the one
  drain; `conn_serve::serve_router` returns the outcome whose drain deadline bounds
  `WsState::wait_for_drain`.
