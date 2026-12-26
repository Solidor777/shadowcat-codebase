---
name: shadowcat-codebase-server-ops
description: "Use when touching Shadowcat's server bootstrap/config/CLI/deployment surface: the `main` module (entry point, early branches), the `config` module (`Cli`/`Config` layering: CLI flag > SHADOWCAT_* env > TOML > default), the `db` module (the shared `connect_pool_with_options` single-writer SqlitePool bootstrap plus `open_read_only_pool`'s dedicated read-only bootstrap, every pool-opening site in the crate calls one of the two), world export and import, the `trash` module (recoverable deletion), the `portmap` module (router port forwarding), `onboarding_enabled`, the audio monitor or the release and test-server builds. Covers the single-binary deployment story, not any one data/document subsystem; backups are `shadowcat-codebase-backups`. Invoke shadowcat-codebase-core first."
---

# Shadowcat — Server Bootstrap, Config, and Deployment

Orientation for the parts of the server crate that exist ABOVE any one data subsystem: how the
binary starts, how configuration is resolved and how a deployment is built.

## Purpose

`main` is the single entry point for the `shadowcat` binary: the `audio-monitor` subcommand, the
one-shot TLS certificate regeneration and normal serving. `config` resolves the effective `Config`
from four layered sources. `trash` holds every server-side deletion and `portmap` asks a home
router to forward the listening port. The server makes no full copy of its own data: a disaster
copy is the data folder copied while the server is stopped (`docs/site/guides/hosting.md`); the
backups a GM or admin makes are saved documents (`shadowcat-codebase-backups`).

## Key files & seams

Per-module entries for config and Cli, the http router and serve, main, the db helpers, the trash, portmap, world_bundle, audio_monitor and the admin routes, with the seams between them. Read references/key-files-and-seams.md before editing any of those areas or when a task names one of them.

## Hard invariants

- **Pool-open options are derived from shared constructors, never restated per site** —
  `db::connect_pool_with_options` is the sole place `max_connections(1)` and the foreign-keys
  `SqlitePoolOptions::after_connect` hook are set for a WRITE pool, together with
  `idle_timeout(None)` and `max_lifetime(None)` (an in-memory database dies with its last
  connection, so the writer's one connection must never be reaped; the read-only pool's shared-cache
  view of that database relies on the writer staying open), and `db::open_read_only_pool`
  is the sole place a READ-ONLY pool's `max_connections(4)` + `.read_only(true)` are set; a new
  pool-opening call site must call one of these rather than reconstructing `SqlitePoolOptions`
  inline, or the decisions silently fork again the moment one site's requirements change and the
  other isn't updated to match. A second pool sharing an existing pool's database must be built by
  cloning that pool's already-parsed connect options, returned by `db::parse_connect_options` and
  stored on `data::sqlite::SqliteRepository.connect_options`, never by re-parsing the URL string —
  a fresh parse of an in-memory URL is a unique, unrelated, empty database.
- **Recoverable deletion**: server production code removes files through `trash::Trash::discard`
  (or `discard_sync`), never a raw remove; `AppState.trash` carries the one `Trash`. Deleted backups,
  deleted assets and dead uploads move into it.
- **`Config::paths_nest` compares `Config::nesting_form`s**: dot-dot segments are folded and
  case is folded only on Windows and macOS (default case-insensitive filesystems), so a trash path
  cannot hide inside the assets tree by spelling.
- **Test-only code never enters the released program.** The release build is
  `cargo build --release -p shadowcat`. Items only tests use sit behind the crate feature
  `test-support`, which the `test_server` binary requires and the helper crate under
  `src/server/test-support` turns on, so a workspace-wide release build would turn it on too.

## Gotchas

- **Docs-ratchet is live in this subsystem:** the `config`, `db`,
  `modules`, `main`, and `bin::test_server` modules (which runs with trash retention `Disabled`, so it leaves no `trash` directory behind) all carry `#![deny(missing_docs)]` +
  `#![deny(clippy::missing_docs_in_private_items)]` — a new item without a doc comment fails the
  3-OS CI clippy step. Every lib function also carries a `# Examples` doctest (`no_run` for
  infra-bound; bins use ` ```text ` — rustdoc runs no doctests for bin targets). The crate root has
  NO deny attr (a crate-root inner attr would flip the whole crate early — that's the final ratchet).
- `sqlx`'s `SqlSafeStr` bound rejects a built `String` passed to `sqlx::query`: wrap it in
  `sqlx::AssertSqlSafe(...)`, and only over input shown to be safe.
- `cargo fmt` with a path argument still reformats the WHOLE crate if not scoped correctly,
  leaving unrelated drift across modules the change never touched. Use `cargo fmt --check` first,
  or scope explicitly, and diff before committing.
- Per-world export/import is a surface of its own, apart from backups. BOTH `POST /api/worlds/{id}/export`
  and `POST /api/worlds/import` are server-admin-only (`AdminUser`) — export is not GM-gated
  because `export_world_rows` selects every `documents` row verbatim with no `gm_role`-based
  redaction, which would let a world's own GM read whisper content the live API denies them;
  import is admin-only for the separate reason that it's a bulk multi-table insert bypassing every
  capability/schema/OCC gate the live write paths enforce — more privileged than ordinary world
  CREATION, which is open to any authenticated user, not admin-gated. World id
  is preserved verbatim on import; a colliding id refuses cleanly before any row is written.
  `users(id)` references export as portable usernames (the source server's `users` table itself is
  never exported) — resolved back to a target-local id, or NULL/row-drop for the two `NOT NULL`
  user columns with no `SET NULL` degradation (`world_members.user_id`/`explored_fog.user_id`),
  only at import time.

- **A configured admin password under 12 characters stops startup** (`auth::setup::bootstrap_admin` returns "the configured admin password must be at least 12 characters"), exactly as a bad configured username does. Rule and callers: `shadowcat-codebase-realtime-sync` references/admin-password-floor-and-field-errors.md.

## Pointers

- **Generated API** — `/api/rust/shadowcat/config/`, `/api/rust/shadowcat/db/`,
  (rustdoc, private items included); the `main` module's own doc
  comment is on the crate root, `/api/rust/shadowcat/` (no `main` module has its own generated
  page — it's a binary entry point, not a documented public item). Produce with `pnpm build:all`.
- Relationships: `graphify query "config cli main server bootstrap"`.
- Data-layer side (what `Config.db`/`Config.assets_dir` point at): [[shadowcat-codebase-assets]],
  [[shadowcat-codebase-documents-permissions]] (`SqliteRepository`, `src/server/src/data/`).

## Reference files

| File | Holds | Read it when |
| --- | --- | --- |
| references/key-files-and-seams.md | The Key files & seams section: per-module entries for server ops | Editing bootstrap, config, db, world_bundle, audio_monitor or admin routes |
