# Audio: next-track preload and the ducking module

Detail behind SKILL.md's preload and ducking bullet. Read when touching `AudioEngine.preload`, `resolveNextTrackAsset`, or `src/modules/ducking/`.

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
  to preload FOR preloading purposes only, never for playback decisions: `sequential`
  is deterministic from the current index alone (it wraps), so this client-side helper
  resolves it directly, while `shuffle` (server-seeded RNG via `AudioStateEngine.shuffleSeed`,
  unreproducible client-side) and `soundboard` (never advances) both resolve `null` — preloading is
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

