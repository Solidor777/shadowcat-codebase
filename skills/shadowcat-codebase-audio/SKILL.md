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
  channel: AudioChannel, fade_in_ms, fade_out_ms, start_gain }` (a track's own fades override the playlist's, which
  override the channel default: `PlaylistEngine::fades`), `PlaylistTrack { asset, name, gain, loop_, synced,
  fade_in_ms, fade_out_ms }`, `PlaylistMode { Soundboard, Sequential, Shuffle }` (wire form is snake_case; a
  track's `loop` flag repeats that one track in every mode; Sequential and Shuffle start over after the last
  track; a Soundboard `Play` naming no track starts every track at once), `AudioChannel { Music, Ambience, Sfx }` (wire form is lowercase;
  `"master"`/`"ui"` are CLIENT-ONLY buses that never appear here), `AudioStateEngine { playing:
  Vec<PlayingTrack>, finished: Vec<FinishedTrack>, shuffle_seed: u32 }`, `PlayingTrack { id, playlist: Option<Uuid>,
  track_index: u32, asset, channel, gain, loop_, synced, fade_in_ms, fade_out_ms, startedAt: f64, pausedAt: Option<f64>,
  session_paused, background_gain }`. `FinishedTrack { track, next }` records a sound that reached its end by the
  server's clock (never a stopped or skipped one) so a listener who began late hears it out and then `next`;
  capped by `MAX_FINISHED_TRACKS`, as `playing` is by `MAX_PLAYING_TRACKS`. A `synced` track keeps every
  listener at the shared position; an unsynced one plays from its beginning for each listener.
  `PLAYLIST_DOC_TYPE = "playlist"`, `AUDIO_STATE_DOC_TYPE = "audio-state"`.
- `data::engine::scene` — `SceneAmbience { playlist: Uuid, gain: f64 }` (`SceneEngine.ambience`),
  `Occlusion { Walls, None }`, `AudioOverlay { spatial: Option<bool>, occlusion:
  Option<Occlusion>, through_wall_gain: Option<f64> }` (`WorldSettingsEngine.audio`; every leaf
  optional, defaults `true`/`Walls`/`0.25`). It also carries the world's starting volume per channel
  (`music_start_gain`/`ambience_start_gain`/`sfx_start_gain`, default `1`; read when a track is added, a
  playlist's own `start_gain` wins) and `late_sound_wait_secs` (default `5`: how long after its trigger a
  sound effect may become ready on a listener's browser and still play).
- `data::engine::scene` `SceneEngine.background_audio` (`BackgroundAudioItem`: a `Sound` or a `Playlist`, each with
  a volume) — the active scene's background list; `audio::background::sync` is the pure rule, `on_background_change`
  and `on_world_entered` run it. Entries it starts carry `PlayingTrack.background_gain` and play on the ambience
  channel; only those are started and stopped by the list.
- `ws::protocol` — `AudioOp` (tagged `Play|Pause|Resume|Stop|StopAll|Seek|Next|Prev`),
  `ClientMsg::AudioTransport { op }` (fire-and-forget, no `request_id`; every op is GM-only; no client
  reports a track end),
  `ClientMsg::AudioListenAs { token: Option<Uuid> }`, `ServerMsg::AudioError { reason }`
  (connection-local refusal toast, never broadcast).
- `audio::state::apply` — the PURE `AudioOp` reducer (no I/O), mirroring `combat::transition`'s
  posture; `audio::transport::handle_transport` is the async GM-gate + asset-row-duration-check
  wrapper that commits the reduced state via `apply_intent` under `WriteOrigin::AudioTransport`
  (Update only — Create/Delete of `audio-state` are `WriteOrigin::ConfigSeed`-only, seeded once
  by `world_seed`; see the guard split in `data::sqlite::apply_intent`).
  `audio::transport::on_session_pause` keys on whether audio is HELD (paused with the pause-audio switch on) before versus after, so flipping the switch mid-pause pauses or resumes the `session_paused`-marked tracks at once and no marker outlives the pause; a hand-paused track is never resumed by it. `audio::transport::on_playlist_tracks` copies an edited playlist's track volume, loop, synced and fades onto
  the entries playing it (`state::sync_tracks`; hooked from `ws::room::Room::publish` via `playlist_track_writes`).
  The server ends tracks itself: `ws::room`'s audio sweep (`spawn_audio_sweep`, `AUDIO_SWEEP_PERIOD`) calls
  `transport::plan_advance`/`advance_ended`, which move every entry that has played to its end (`state::due_ids`;
  the next track starts when the current one's fade out begins) to the next track, or remove a soundboard or lone
  sound, and `transport::stop_all` stops everything once a world has sat empty. An entry whose asset is gone or
  holds no length is due at once.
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
  via `playbackRate` nudge before a hard `currentTime` seek), `Fader` (fade in/out ramps), `TrackEndHold` (shared by
  `TrackPlayer` and `FallbackTrackPlayer`; see the track-end gotcha), `FallbackTrackPlayer` (bare `<audio>`
  elements when Web Audio is unavailable; fades degrade to hard cuts), `EmitterPlayer` (one per carried
  emitter, gain→pan→`sfx`, buffer decode shared with `OneShotPlayer.getBuffer`'s LRU cache),
  `OneShotPlayer` (decode+cache, `ONE_SHOT_CACHE_BUDGET_BYTES` = 32 MiB LRU), `DuckControllerImpl`
  (`approach`'s exponential smoothing, `DEFAULT_DUCKABLE = [music, ambience]`).
- `@shadowcat/core` — `audio.ts` (`AudioApi` — including `serverNow`/`transport`/`preload`, all
  thin forwarders to `WsClient`/`AudioEngine` — `DuckController`/`DuckSource`, `AudioChannelId`),
  `audibility.ts` (`parseAudibility`/`sceneAudibility`, fail-closed to
  `EMPTY_AUDIBILITY`/`EMPTY_SCENE_AUDIBILITY`, mirrors `footprints.ts`), `playlist-docs.ts`
  (re-exports + `buildPlaylistDoc`, mirrors `table-docs.ts`). `AppContext`'s only audio-flavoured
  member is `audio: AudioApi` (shell wiring).
- **Next-track preload and the ducking module** (`AudioApi.preload`/`AudioEngine.preload` holds at most one
  preload element; `resolveNextTrackAsset` resolves only `sequential`; `@shadowcat/module-ducking`'s three
  `DuckSource` consumers, the microphone one needing secure-context members, wired in `DuckingRuntime.svelte`):
  full text in references/preload-and-ducking.md. Read it before touching either.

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
- **The server decides a track's end; the client only holds.** No client reports an end. The sweep's
  `advance_ended` removes or replaces the entry a moment after its length elapses (the length is
  `AssetMeta.duration_ms`; a track of unknown length never fades out client-side and the server moves it on at once).
  `TrackEndHold` keeps an element that played to its natural end from being started again (a start replays the opening
  and ends again) until the entry leaves `playing`; a seek back or an end far before the element's `duration`
  (`TRACK_END_WINDOW_SECS`) releases it. Do not time the hold from the element's `duration`: WebKit on Linux
  estimates it seconds short.
- **Late listeners hear from the state, not from a replay.** A synced entry plays a late joiner from the shared
  position; an unsynced one plays from its beginning; a `finished` entry is heard out and followed by its `next`.
  `AudioEngine` waits for an asset's loudness correction (`LoudnessSource`, `forgetLoudness(asset)` drops a
  stale one) before starting a sound, and a sound effect that is ready later than `lateSoundWaitSecs` after its
  trigger is not played (`DEFAULT_LATE_SOUND_WAIT_SECS`).
- **Volume layers.** Per device: `AudioApi.channels` (`master`/`music`/`ambience`/`sfx`/`ui`, each gain + mute,
  every channel starting at `DEFAULT_CHANNEL_GAIN` = 0.5 until the user sets one) and `AudioApi.sounds`
  (`SoundPreference`: the user's own volume and mute per asset). The `SoundVolume` control in `@shadowcat/ui-kit`
  is the one slider and mute button per sound: a user who may edit the sound's default volume (`soundDefault`)
  changes it for everyone, anyone else changes only their own volume; mute toggles the device's own mute and keeps
  the volume. `OneShotOptions.preview` ignores the user's own per-sound mute (their volume, a muted channel and a
  muted master still apply); `OneShotOptions.recent` adds the sound to `AudioApi.recent`.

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
