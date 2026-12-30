Part of the shadowcat-codebase-server-ops skill; read it when touching the trash, router port forwarding, the route prefix or `onboarding_enabled`. Part 03 of 03 of "Server ops: key files and seams"; the index is key-files-and-seams.md.

Continues "Key files & seams" from key-files-and-seams-02-audio-db-bundle.md.

- **Trash** (`trash`, routes in `http::trash`, admin-only): production code removes a file or
  directory through `Trash::discard` / `Trash::discard_sync`, never a raw
  standard-library remove call. Each entry is a `<trashed_at_ms>-<uuid>/` directory holding
  `manifest.json` and the discarded item, built under a `.staging-` name; its final name appears in one atomic step, so a listing never sees
  a half-built entry. `TrashRetention` is `Days`, `Never` or `Disabled` (`Disabled` removes at
  once and creates no directory); `Config::trash_path` and `Trash::from_config` resolve it;
  `spawn_retention_sweep` runs hourly. An id from a path is parsed by `EntryId`, a positive
  allowlist regex. A cross-device discard (`move_item`) copies, then removes the source; a
  `MoveFailure` with `copy_complete` set (the removal failed part way) promotes the staging copy to a
  listed entry instead of deleting the only complete copy. `Trash::empty_at` also sweeps `.staging-`
  directories older than `STAGING_GRACE_MS` (by modification time) through `remove_stale_staging`; an item whose
  size cannot be read counts as 0. Routes: `GET /api/admin/trash`, `POST .../empty`, `DELETE .../{entry_id}`.
  `AppState.trash` is `Arc<Trash>`; every function that discards takes `&Trash`, so a new
  deleting call site needs the state threaded to it. Recovery is manual (move the item back to the manifest's original path), except for an asset
  delete's files, which the server takes back: `Trash::reserve` gives an id before the move
  (`discard_as`), `holds` / `restore` bring the item back for an undo, and `Trash::keeps` is false
  under `Disabled` (sent to clients as `Welcome.keeps_deleted_files`).
- **Router port forwarding** (`portmap`, route `http::port_forward`, `GET`/`PUT
  /api/admin/portmap`, `AdminUser` only because the status carries the external address):
  `PortMapRuntime` (`AppState.portmap`) holds at most one mapping, in `Shared::slot`, written with
  no await after the router's grant so aborting the task leaves the slot equal to what the router
  holds and `shutdown` deletes exactly that. The enable decision is the one function
  `runtime::effective_enabled` (the `port_forward` config key when set, else the stored
  `STORED_TOGGLE_KEY` setting); the runtime, the route and the status all call it. The ladder is
  NAT-PMP, PCP, then UPnP IGD (`igd::IgdGateway`); UPnP endpoints must be the discovering device
  on a LAN address (`soap::is_lan_address`). A permanent lease (`lease_secs` 0) is still deleted at
  shutdown. The module denies `unwrap`, `expect`, `panic!`, slice indexing and unchecked
  arithmetic outside tests because it parses unauthenticated LAN bytes; adding one is a defect.
  `main` installs `PortMapRuntime::external_source` (a reader of `public_address`) into
  `TlsRuntime::set_external_source` (the portmap task has no address when TLS starts, so the TLS
  maintenance tick polls it), and `run_tls_regenerate` replaces the LAN, public-peer and host
  self-signed certificates.
- **Peer addresses stay server-side.** `ConnMeta.peer`, `http::throttle::ClientIp`
  (`resolve_client_ip`, which honours `X-Forwarded-For` only from `trusted_proxies`), `PeerSlots`
  and the login throttle keys are used for admission and rate limiting; none is written to a
  WebSocket frame, a response body, a stored document or a backup file. The server log carries the peer
  only in `tracing` events (`SniffListener` debug lines, `PeerSlots::refused`), readable by the
  operator. A new use of a client address that reaches a response, frame or document is a
  privacy defect: players must not see each other's addresses.
- **Route prefix** (`Config.route_prefix`, a subpath such as `/ttrpg` to serve the whole app under).
  Config half: set through the usual layers (CLI flag, `SHADOWCAT_*` env, TOML); `Config::load`
  runs `config::normalize_route_prefix` ONCE on the merged value (leading slash added, trailing
  slash dropped, `/` or empty means no prefix) and a value with an empty, `.` or `..` segment or a
  character outside letters, digits, `-`, `.`, `_`, `~` fails the boot rather than serving a
  mangled route. `Config::base_path` (`""` or `/prefix`) is the ONE reader; nothing else reads the
  field. Serving half: `http::router` writes every route at its root-mount path and wraps the
  whole application, fallback included, in one router nest under the prefix, plus an explicit
  `{prefix}/` route because a nest does not match its own prefix followed by a bare slash; the
  security-header, request-id and trace layers wrap the nest, so the default 404 outside the
  prefix gets them too, and nothing answers outside it. `http::embed::static_handler` reads
  the original request URI (a nest leaves it intact) and strips the prefix exactly once with
  `strip_route_prefix`, which matches whole segments (`/ttrpgx/a.js` is not under `/ttrpg`), so
  the embedded lookup key and `is_hashed_asset_path` see bundle-relative paths. Only `index.html`
  is rewritten: each `BASE_PLACEHOLDER` (`%%SHADOWCAT_BASE%%`) in it becomes the prefix, feeding
  its `<base href>` and `window.__SHADOWCAT_BASE__`; every other file is served byte for byte.
  The `test_server` binary takes `--route-prefix` through the same normalizer and still prints its
  address without the prefix. Gotcha: the TLS session cookie is `__Host-`prefixed and rewritten to
  `Path=/` (`auth::session`), so two prefixed servers on one host share one cookie jar entry and
  overwrite each other's session. The client half (`apiPath`, `wsUrl`, the relative import map,
  `lint:route-prefix`) is in the realtime-sync and client-shell skills.
- **`onboarding_enabled`**: `Config.onboarding_enabled` (default true, `Cli.onboarding_enabled`
  overrides) is published as `onboarding_enabled` in the `/api/config` response
  (`http::routes`); clients read it from there, never from their own storage.
