---
name: shadowcat-codebase-audio
description: "Use when touching Shadowcat audio: the playlist/audio-state engine doc types and
the pure `audio::state::apply` transport reducer, `WriteOrigin::AudioTransport`, the
`AudioTransport`/`AudioListenAs` WS frames and `audio::transport::handle_transport`, the
scene-ambience/world-audio-overlay engine fields, the \"audibility\" derived channel and
`scene::audibility`'s falloff/occlusion/listener-selection geometry, the `SoundEmission`
carried-token-emitter resolver, the audio transcode pipeline (canonical never swapped to Opus;
Opus is always a sibling derivative), or
the client `@shadowcat/audio` package (`AudioEngine`, `TrackPlayer`, `EmitterPlayer`,
`OneShotPlayer`, `DuckController`) and the audio/sheet-playlist modules. Covers
src/server/src/data/engine/audio.rs + src/server/src/audio/ + src/server/src/scene/audibility.rs
+ src/server/src/data/asset/process/audio.rs + src/client/audio/ + src/client/core/src/{audio,audibility,playlist-docs}.ts
+ src/modules/audio/ + src/modules/sheet-playlist/. Invoke shadowcat-codebase-core and
shadowcat-codebase-scene-rendering first (audibility composes vision's occlusion primitives)."
---

# Shadowcat — Audio

Orientation for the audio subsystem: server-authoritative playlist playback, the world's audio
mixer overlay, spatial/occlusion audibility, and the framework-neutral client mixer package.

## Purpose

Playback state (`audio-state`, a config-adjacent singleton) is server-authoritative and
server-clocked: every client mixes the SAME `playing` set at the SAME position, computed from
`startedAt`/`pausedAt` against the calibrated server clock, never a client-local play command.
`playlist` documents are ordinary GM-authored content (create/edit/delete like any engine doc).
A carried `SoundEmission` (on `TokenEngine`/`ActorEngine`, inherited/overridden exactly like
`LightEmission`) is a per-token spatial sound source, resolved server-side into the
`"audibility"` derived channel — never client-computed geometry, mirroring the `"vision"`
channel's own posture.

## Key files & seams

- `data::engine::audio` — `PlaylistEngine { tracks: Vec<PlaylistTrack>, mode: PlaylistMode,
  channel: AudioChannel, fade_ms }`, `PlaylistMode { Sequential, Shuffle, LoopAll, Single, Simultaneous, Soundboard }`
  (wire form is snake_case), `AudioChannel { Music, Ambience, Sfx }` (wire form is lowercase;
  `"master"`/`"ui"` are CLIENT-ONLY buses that never appear here), `AudioStateEngine { playing:
  Vec<PlayingTrack>, shuffle_seed: u32 }`, `PlayingTrack { id, playlist: Option<Uuid>,
  track_index: u32, asset, channel, gain, loop_, startedAt: f64, pausedAt: Option<f64> }`.
  `PLAYLIST_DOC_TYPE = "playlist"`, `AUDIO_STATE_DOC_TYPE = "audio-state"`.
- `data::engine::scene` — `SceneAmbience { playlist: Uuid, gain: f64 }` (`SceneEngine.ambience`),
  `Occlusion { Walls, None }`, `AudioOverlay { spatial: Option<bool>, occlusion:
  Option<Occlusion>, through_wall_gain: Option<f64> }` (`WorldSettingsEngine.audio`; every leaf
  optional, defaults `true`/`Walls`/`0.25`).
- `ws::protocol` — `AudioOp` (tagged `Play|Pause|Resume|Stop|StopAll|Seek|Next|Prev|TrackEnded|SetGain`),
  `ClientMsg::AudioTransport { op }` (fire-and-forget, no `request_id`; GM-only except `TrackEnded`,
  which any member may send),
  `ClientMsg::AudioListenAs { token: Option<Uuid> }`, `ServerMsg::AudioError { reason }`
  (connection-local refusal toast, never broadcast).
- `audio::state::apply` — the PURE `AudioOp` reducer (no I/O), mirroring `combat::transition`'s
  posture; `audio::transport::handle_transport` is the async GM-gate + asset-row-duration-check
  wrapper that commits the reduced state via `apply_intent` under `WriteOrigin::AudioTransport`
  (Update only — Create/Delete of `audio-state` are `WriteOrigin::ConfigSeed`-only, seeded once
  by `world_seed`; see the guard split in `data::sqlite::apply_intent`).
  `audio::transport::on_session_pause` keys on whether audio is HELD (paused with the pause-audio switch on) before versus after, so flipping the switch mid-pause pauses or resumes the `session_paused`-marked tracks at once and no marker outlives the pause; a hand-paused track is never resumed by it. `audio::transport::on_active_scene` swaps a scene's ambience playing-entries when
  `world-settings.activeScene` commits (hooked from `ws::room::Room::publish`).
- `scene::emitters`/`scene::audibility` — `token_light_emission`/`token_sound_emission` share
  ONE resolution precedence (linked-token override-or-actor, embedded-actor uncached read, raw
  token = `None`); `scene::audibility::falloff(t) = clamp(1-t²,0,1)`,
  `pan_for(dx, radius_world)`, `segment_occluded` (composes `segments_cross`; the caller,
  `compute_audibility`, narrows the wall set with `elevation::wall_occludes` via
  `elevation::walls_at_elevation`'s band filter BEFORE calling it — never a second occlusion
  primitive), `select_listener` (override →
  lowest-id owned token → `None`), `compute_audibility` → one `SceneAudibility { scene, listener,
  spatial, emitters: [AudibleEmitter { token, asset, gain, pan, loop }] }` per scene. **Gated on
  whole-document `cap::READ` per emitting token** (unlike light: `AudibleEmitter.token` is an
  identity disclosure light's anonymous field is not — mirrors
  `RecipientSight::sensed`/`player_perceived_tokens`, not `token_light_emission`).
  `scene::compute_derived`'s `"audibility"` arm assembles `AudibilityPayload { scenes }` by
  calling `compute_audibility` once per `SceneEcs::token_scene_ids()` entry that passes
  `SceneEcs::scene_visible_to` (the `ctx_can_see_engine` gate `resolved_footprints` shares, so
  the two channels never disagree about which scene ids a recipient may learn of — never a
  single active-scene resolution) and reads a connection-local `egress_loop::listen_as` override
  threaded from `ClientMsg::AudioListenAs` through `ws::conn`'s existing scene-channel re-eval
  loop — no new invalidation hook; it reuses the generic any-`Event` debounced sweep every
  `egress_loop::scene_subs` entry already gets.
- `data::asset::process::audio` — the Opus transcode (symphonia probe+decode → rubato resample
  to 48kHz if needed → Opus VBR encode via `opus`), muxed into whichever container(s)
  `AudioContainers` selects at import time (`Ogg`/`WebM`/`Both`, default `Both`: Ogg for gapless
  loop decode, WebM for the WebKit `canPlayType` gap on Ogg/Opus) — `.opus.ogg` via the `ogg`
  crate, `.opus.webm` via this module's own minimal EBML writer, each a SIBLING derivative,
  dispatched from `process_staged`. **The canonical asset is NEVER swapped to Opus** — the
  original stays canonical and every non-GM player's playback fallback. **Unlike
  `Variant::Thumb`/`Variant::Preview`, the Opus siblings are explicitly NOT `Variant`s and bypass `ensure_derivative`
  entirely** — `http::assets::serve`'s `?variant=opus|opus-webm` branch 404s a missing sibling
  rather than regenerating one, since a minutes-long transcode is produced at commit time, or by the
  `data::asset::audio_upgrade` sweep for stored audio that has none. `audio::pcm::read_pcm` decodes in blocks and `audio::encode::Encoder` encodes them as they
  come, so length is not limited. Audio that cannot be decoded is refused. `audio:untranscoded` marks
  stored audio the sweep has not converted (yet, or because it cannot be decoded).
  `AssetMeta.duration_ms`/`sample_rate` (both `Option<i64>`) are populated by this pipeline.
- `@shadowcat/audio` (framework-neutral, Web-Audio-injected via `context.ts`'s `*Like`
  interfaces — no jsdom): `AudioEngine` (the per-world mixer graph: `master ← duck ← {music,
  ambience, sfx, ui}`), `TrackPlayer` (server-synced `<audio>`-element playback, drift-corrects
  via `playbackRate` nudge before a hard `currentTime` seek), `TrackEndReporter` (shared by
  `TrackPlayer` and `FallbackTrackPlayer`; see the track-end gotcha), `EmitterPlayer` (one per carried
  emitter, gain→pan→`sfx`, buffer decode shared with `OneShotPlayer.getBuffer`'s LRU cache),
  `OneShotPlayer` (decode+cache, `ONE_SHOT_CACHE_BUDGET_BYTES` = 32 MiB LRU), `DuckControllerImpl`
  (`approach`'s exponential smoothing, `DEFAULT_DUCKABLE = [music, ambience]`).
- `@shadowcat/core` — `audio.ts` (`AudioApi` — including `serverNow`/`transport`/`preload`, all
  thin forwarders to `WsClient`/`AudioEngine` — `DuckController`/`DuckSource`, `AudioChannelId`),
  `audibility.ts` (`parseAudibility`/`sceneAudibility`, fail-closed to
  `EMPTY_AUDIBILITY`/`EMPTY_SCENE_AUDIBILITY`, mirrors `footprints.ts`), `playlist-docs.ts`
  (re-exports + `buildPlaylistDoc`, mirrors `table-docs.ts`). `AppContext`'s only audio-flavoured
  member is `audio: AudioApi` (shell wiring).
- **Next-track preload.** `AudioApi.preload(asset)`/`AudioEngine.preload` begins fetching an
  anticipated next track's stream ahead of a playlist advance, so the advance itself has no
  audible gap while the browser fetches/decodes. Bounded to exactly ONE in-flight preload element
  at a time: a second `preload` call releases the first (`#releasePreload`, `el.pause()`); the
  element is never connected to the mixer graph and is fetched via `el.load()`, never `el.play()`
  — assigning `src` alone queues a source but does not itself guarantee a fetch starts (a detached
  `<audio>` element with no other live reference may never fetch on iOS Safari without an explicit
  `load()`). `applyState` releases the preload once its asset appears in the fresh state's
  `playing` set (a real `TrackPlayer`/`FallbackTrackPlayer` is about to stream it) so it never sits
  forever as an unused duplicate fetch; `dispose()` releases any unused preload. A no-op before
  `unlock()` (nothing to preload into before a device gesture) — the caller simply re-issues it on
  the next relevant `audio-state`/playlist change rather than this being queued.
  `resolveNextTrackAsset(playlist, currentTrackIndex)` (`playlist-docs.ts`) resolves the asset id
  to preload FOR preloading purposes only, never for playback decisions: `sequential`/`loop_all`
  are deterministic from the current index alone (the latter wraps), so this client-side helper
  resolves them directly, while `shuffle` (server-seeded RNG via `AudioStateEngine.shuffleSeed`,
  unreproducible client-side) and `single` (never advances) both resolve `null` — preloading is
  simply skipped for those two modes rather than guessing wrong and evicting a useful preload;
  this client deliberately carries NO mirror of the server's shuffle draw
  (`audio::state::apply`'s `resolve_track_index`). `WorldSession.#preloadNextTracks` is the one
  caller: on every `audio-state` document change, it walks `AudioStateEngine.playing`, looks up
  each entry's source `PLAYLIST_DOC_TYPE` document locally (no network round trip; a missing or
  since-deleted playlist is skipped), and feeds `resolveNextTrackAsset`'s result into
  `AudioEngine.preload`. Since `preload` itself holds at most one element, only the LAST playing
  entry processed in that loop stays preloaded when several tracks play across different channels
  at once — an accepted narrowing (typical worlds run one music track at a time), not a queue.
- `@shadowcat/module-ducking` (`src/modules/ducking/`) — three `DuckController`/`DuckSource`
  consumers: `keySource.ts`'s `KeySource` (held-key push-to-duck), `micVad.ts`'s `MicVadSource`
  (an AudioWorklet-hosted energy VAD; the raw audio buffer never leaves the worklet — only a
  boolean per frame crosses the MessagePort), and `osMonitor.ts`'s `OsMonitorSource` (the
  browser-side client for `shadowcat audio-monitor`'s localhost WebSocket — see
  `shadowcat-codebase-server-ops`'s `audio_monitor` bullet for the server side). **Of the three,
  the microphone is the one source that needs secure-context members** (the browser's navigator
  media-devices member and the audio context's worklet member, both absent on a plain-HTTP LAN
  origin): `MicVadDeps.isAvailable` feature-checks both BEFORE any access and
  `MicVadSource.enable` answers the distinct `"unavailable"` `MicVadDenialReason` rather than an
  opaque permission failure; `DuckingSettings` shows its own message for it and resets the
  checkbox. `micVad.ts` is the only file `pnpm lint:secure-context` lets name those members
  (`shadowcat-codebase-core`). `keySource.ts`'s
  `DuckSink` is the shape `AudioApi.duck.addSource(id)` returns. `controller.ts`'s
  `DuckSourcesController` owns the key/OS-monitor sources for the whole world session
  (constructed once in `register(ctx)`, outliving any one settings-panel mount) and carries a
  `micToggle` field the real wiring sets. **The real wiring lives in `DuckingRuntime.svelte`, a
  headless component contributed into the always-mounted `shadowcat.surface:overlay` surface —
  never `register(ctx)` itself**, because `ModuleContext` (the framework-neutral type a module's
  `register` receives) carries no `audio` member; `AudioApi` is reachable only through the
  Svelte-side `AppContext` (`getAppContext()`), the same path every other `ctx.audio` consumer in
  this codebase uses (`AudioPanel`, `StatusBar`, `PlaylistSheet`). `DuckingSettings.svelte`
  itself only reads `audio.duck.depth`/`setDepth` at mount (a Settings-panel-local concern, safe
  to lose on close) and calls `controller.micToggle` — the sources' actual duck-sink wiring must
  outlive the Settings panel's mount, which is why it is NOT done inside the settings component.
  Any future module needing a background service tied to `AppContext` rather than `ModuleContext`
  should follow this same always-mounted-overlay pattern (mirrors `AssetPickOverlay`'s own
  session-persistent, mostly-invisible `shadowcat.surface:overlay` contribution).

## Hard invariants

- Playback position is NEVER client-authoritative: every readout derives from
  `startedAt`/`pausedAt` against the calibrated server clock (`WsClient.serverNow()`), never
  the browser's own wall-clock time or a local timer.
- The audio-state singleton's Create/Delete and Update are guarded by DIFFERENT `WriteOrigin`s
  (`ConfigSeed` vs `AudioTransport`) — a uniform single-origin guard was tried and is a
  documented spec contradiction; do not "simplify" it back to one origin.
- The canonical asset never changes format for audio — Opus is always a sibling, never a
  replacement; the bytes at the canonical path are whatever was uploaded, and `content_type` is
  what those bytes hold (`process::identify`). The Opus sibling(s) are
  NOT `Variant`s (see `data::asset::process::audio` above) — never regenerated lazily on serve.
- `AudibleEmitter.token` is a `cap::READ`-gated identity disclosure — never remove that gate to
  "match" `token_light_emission`'s visibility-blind posture; they are deliberately different.
- `scene::audibility::compute_audibility` (elevation-filtered `wall_occludes` feeding
  `segment_occluded`'s `segments_cross`) and `pan_for`/`falloff` are the ONE occlusion/geometry
  rule; a client never re-derives distance/occlusion — `AudibleEmitter.gain`/`.pan` are final.

## Gotchas

- `SoundEmission`'s (on `TokenEngine`/`ActorEngine`) resolution precedence is copied VERBATIM
  from `token_light_emission` — `scene::audibility` is its only consumer — so a light-emitter
  bug fix likely has a sound-emitter twin worth checking.
- `PlaylistTrack.loop_`/`AudibleEmitter.loop_` are Rust-side names; the wire field is `loop`
  (`#[serde(rename = "loop")]`) — a TS consumer reads `.loop`, not `.loop_`.
- `PlaylistTrack.asset` and `PlayingTrack.asset` are ingress-validated through the shared
  `data::engine::geometry::validate_asset_ref` (`PlaylistEngine::validate` per track,
  `AudioStateEngine::validate` per `playing` entry) — FORMAT ONLY, a well-formed UUID string, same
  as every other asset-reference field in `shadowcat-codebase-documents-permissions`'s shared-field
  list. A placeholder like `"a1"`/`"tavern-loop"` fails ingress; every fixture whose document goes
  through `apply_intent` (not a direct call to the pure `audio::state::apply` reducer, which never
  validates) must use a real UUID string.
- `u32`/`f64` substitutions for the wider 64-bit integer types throughout this subsystem's
  wire-facing types (`shuffle_seed`, `startedAt`/`pausedAt`) are deliberate ts-rs bigint-drift
  avoidance, not an oversight — see `data::engine::table::RowRange`'s own doc for the class of bug
  this avoids.
- Web Audio requires a user gesture before the browser will resume an audio context;
  `AudioEngine.unlock()`
  is the one call site that constructs the context, and anything that arrives before it
  (`applyState`/`applyAudibility`) is queued (`#latestState`/`#pendingAudibility`), not dropped.
- **Never seek an element that is still seeking.** A `currentTime` write abandons the seek in progress,
  and `sync` runs every second, so re-seeking on drift alone keeps a slow connection silent forever.
  `syncElementPosition` returns early on `MediaElementLike.seeking`; the next call after the seek lands
  seeks again to close the lag. It also drops the pre-seek reading, or a load as long as the jump would be
  adopted as the element's constant offset.
- **Track end is client-observed, server-decided.** `audio::transport::handle_transport_locked`
  silently drops a `TrackEnded` that arrives before the asset's `duration_ms` has elapsed (with no
  stored duration, only a GM's report advances; once the playlist is deleted it stops the entry, where `Next` is
  refused), and an element can end early by the server's clock, so one report is not
  enough: `TrackEndReporter` repeats it from `sync` while the entry stays in `playing`, five repeats
  at most, because every report spends the sender's `AUDIO_RATE_PER_MIN`. Until then `holds` keeps
  `sync` from seeking or starting the ended element (a start replays the opening and ends again); a
  seek back or an end far before the element's `duration` releases it. Do not time the repeat
  from the element's `duration`: WebKit on Linux estimates it seconds short.

## Pointers

- **Generated API** — `/api/rust/shadowcat/data/engine/audio/`, `/api/rust/shadowcat/audio/`,
  `/api/rust/shadowcat/scene/audibility/`, `/api/ts/modules/_shadowcat_audio.html`. Produce with
  `pnpm build:all`.
- Rationale: `docs/design/ARCHITECTURE.md` §3/§4 (audio dependency choices, transcode pipeline).
- Relationships: `graphify query "audio playlist audibility emitter transport transcode"`.
- `shadowcat-codebase-scene-rendering` — `elevation::wall_occludes`/`segments_cross` (the
  occlusion primitives audibility composes rather than re-derives), `scene::emitters`
  (`token_light_emission`, the structural precedent for `token_sound_emission`).
- `shadowcat-codebase-documents-permissions` — `WriteOrigin`, `apply_intent`'s guard sites (the
  `audio-state` split-guard precedent), `cap::READ`/`ctx_access` (the audibility identity gate).
- `shadowcat-codebase-assets` — the transcode pipeline's place in `process_staged`'s dispatch,
  `AssetMeta`'s per-column (not JSON-blob) field convention.
