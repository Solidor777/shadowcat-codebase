# Assets: key files and seams

Part of the shadowcat-codebase-assets skill; read it when changing or consuming any asset file, route or client seam. Mentions of the Hard invariants, the Gotchas or the Purpose live in SKILL.md.

## Key files & seams

- `data::asset` — `Asset { …, folder_id, tags, derived_tags, meta: AssetMeta }` (`AssetMeta` is
  `#[serde(flatten)]`ed: `width/height/has_alpha/animated/original_content_type/
  original_byte_size/original_retained/conversion_note`). `Provenance { Uploaded, LinkPreview,
  ChatImage }` — `ChatImage` marks an asset created by `chat::post_publish::resolve_inline_image`
  from a Markdown/HTML image URL in a chat message (see `shadowcat-codebase-chat`'s
  `chat::body::compose_message`/`InlineImage` job); a `[[asset:<uuid>|alt]]` span instead
  references an EXISTING asset directly and creates nothing, so it carries no provenance tag of
  its own.
  The shared commit tail: `process_staged_blocking` (runs `process::process_staged` on the
  blocking pool, removes the staged stem on failure) → `commit_staged_asset(repo, tmp, final,
  asset, derived_tags)` (moves canonical + siblings, inserts the row, writes both tag sets).
  `move_asset_files`/`remove_asset_files` are the only file-set movers — every path that touches
  a canonical touches its siblings through them. `create_asset_from_bytes` wraps stage + process
  + commit for the in-memory link-preview caller.
- `data::asset::process` — BLOCKING image work. `process_staged(staged, arrived_type,
  arrived_size, retain, audio_containers, max_image_bytes, trash)` → `Processed { content_type, byte_size, meta, converted }`, or
  `AssetError::Rejected`. It refuses an image over `max_image_bytes`, then calls `identify::identify`: JPEG, SVG, PDF
  and JSON checks, and the `identify::container` walkers (`mp4_tracks`, `matroska_tracks`), which
  check that every box or element fits in the file and tell video from audio without needing the
  codec. An image over the decode bound gets `oversize::check` instead of a decode. Per-type checks:
  references/upload-validation.md. Constants
  `THUMB_PX`/`PREVIEW_PX`/`LOSSY_QUALITY`, `MAX_DECODE_AXIS_PX`/`MAX_DECODE_ALLOC_BYTES` (the
  bound every decode AND the animation probe run under), `WEBP_CONTENT_TYPE`, `SIBLING_SUFFIXES`
  (`.orig`, `.thumb.webp`, `.preview.webp`, `.sheet.webp`, `.sheet.json`, `.opus.ogg`,
  `.opus.webm` — the single statement
  of the sibling set; `sibling_paths`, `derivative_path`, `original_path` derive from it),
  `write_derivatives` (regenerate-on-demand), `Variant`. For an animated source
  (`is_animated`), `process_staged` additionally derives a grid sheet ONCE at commit/reconvert
  via `generate_grid_sheet` (never lazily; only a damaged frame fails the upload): `.sheet.webp` (frames tiled
  near-square, downscaled past `SHEET_MAX_PX`=4096, lossless) + `.sheet.json`, with the
  geometry/timings recorded on `AssetMeta.sheet` (`SheetMeta`) as flat `sheet_*` columns
  (`sheet_rows` NULL ⇔ `None`). `sheet_path` exposes the sheet sibling's path; `serve` gains
  `?variant=sheet` (404 when absent — never canonical-fallback, never regenerate) and
  `GET /api/assets/{uuid}/meta` (membership-gated metadata without bytes). See
  `shadowcat-codebase-vfx` for the consumers.
- `data::asset::process::audio` — the audio sibling of the pipeline above, dispatched from the
  same `process_staged`: `symphonia` probe+decode (Opus by libopus) → `rubato` resample to 48kHz (if needed) →
  Opus VBR encode → Ogg and/or WebM mux (`AudioContainers`, selected at import). **The
  canonical asset is NEVER swapped to Opus** — the original stays canonical. **Unlike
  `Variant::Thumb`/`Variant::Preview`, the `.opus.ogg`/`.opus.webm` siblings are explicitly NOT
  `Variant`s and are never regenerated on serve** — a missing one 404s rather than re-transcoding.
  `AssetMeta.duration_ms`/`sample_rate` (both `Option<i64>`) are populated by this pipeline. A transcoded
  asset is one with a duration and no `conversion_note`
  (`SqliteRepository::list_transcoded_audio_assets`); stored audio without one is converted by
  `data::asset::audio_upgrade` at server start and after a world import, which keeps and logs a file
  it cannot convert (`list_unconverted_audio_assets`). That list also holds every video and untyped row, because
  sound stored under a video type is recognised from its bytes; `set_audio_converted` then rewrites
  `content_type` and the derived tags, with no version bump. The same sweep repairs outdated
  siblings (`process::audio::upgrade`). It decodes without a lock and takes the WRITE side of
  `write_barrier` only to swap the files, after checking that the asset's version is unchanged. See
  `shadowcat-codebase-audio` for the full transcode/mixer picture.
- `data::asset::tags` — `derive(DeriveInput { content_type, meta, folder_names, provenance })`
  → sorted derived set: kind ("image" + subtype, or "other"), "animated"/"gif-animated",
  "square", "large" (either axis ≥ `LARGE_AXIS_PX` = 2048), "transparent", every ancestor
  folder name, and the provenance tag (`UPLOADED_TAG` | `LINK_PREVIEW_TAG` | `CHAT_IMAGE_TAG`).
  `provenance_of(derived: &[String]) -> Provenance` (single-arg — recovers provenance from the
  DERIVED tag set alone, never the explicit GM-set tags) recovers provenance from a stored set.
  `normalize_tags` (+
  `MAX_TAG_CHARS`/`MAX_TAGS`) is the one rule for GM-set tags, applied by the routes
  (`uploads::validate_tags`) and by bundle import alike.
- `data::asset::query` — the repo's vocabulary: `AssetFilter { folder: Option<FolderFilter>,
  tags, kind: Option<AssetKind>, query: Option<String>, ids: Option<Vec<Uuid>> }` (`query` is a
  full-text query over the display name AND every explicit/derived tag, not a name substring; see
  `assets_fts` below; `AssetKind::Audio` is the audio counterpart of the image kinds),
  `AssetSort { Modified, Name, Size }` (default `Modified`), `AssetSortDirection { Asc, Desc }` (`sql_word` for ORDER BY, `sql_after` for the keyset comparison; default `Asc`, the `dir` query parameter), `AssetCursor`, `sort_key_of`.
- `data::sqlite::assets` (sibling `impl SqliteRepository`) — `insert_asset`, `get_asset`,
  `list_assets_by_world`, `query_assets` (QueryBuilder; recursive CTE for folder subtrees;
  keyset `(sort_key, id)` compared with the direction's `sql_after`), `replace_asset_bytes(…, meta)`, `set_asset_modified_at(id, at)` (the only write path of `modified_at` after insert, used by `http::assets::replace`), `set_asset_tags(id, explicit,
  derived)`, `update_asset_placement`, `bulk_update_assets`, `refresh_derived_tags`
  (+ `refresh_derived_tags_tx`), `refresh_derived_tags_for_folder_subtree`,
  `folder_ancestor_names` (+ `folder_ancestor_names_of`), `assets_in_folder_subtree`
  (+ `assets_in_folder_subtree_of`), `check_asset_folder_parent`,
  `reparent_assets_of_deleted_folder`, `fill_tags`.
- `data::engine::asset_folder` — `AssetFolderEngine { sort }`; folder name = `Document.name`,
  parent = `Document.parent_id`, `ASSET_FOLDER_DOC_TYPE`.
- `http::assets` — `upload` (single-shot multipart), `serve` (`?variant=thumb|preview|opus|opus-webm`),
  `replace`, `delete` (`?change=` names the change so it can be undone), `detect_image_type`, `label_content_type`, `UploadRateLimiter`,
  `commit_replacement` (the row-first byte-swap tail `replace` and `mutate::reconvert` share),
  `delete_as_one_change` (the delete tail `delete`, `delete_many` and the folder delete share).
  - `http::assets::uploads` — chunked sessions: `CHUNK_SIZE` (8 MiB), `SESSION_IDLE_MS`,
    `UploadSession::accept_chunk`/`finish_chunk`, `UploadSessions` (`AppState.uploads`),
    `spawn_sweeper`, routes `create_session`/`put_chunk`/`complete_session`/`abort_session`,
    shared validators `validate_tags`/`validate_folder`.
  - `http::assets::query` — `GET /api/worlds/{world}/assets`: bare `Asset[]` with NO params,
    `AssetPage { items, next_cursor }` with any; `AssetQuery.q: Option<String>`
    maps to `AssetFilter.query`, matched via `assets_fts` (below), NOT a substring/LIKE;
    `AssetQuery.ids` is a comma-separated uuid list (`parse_ids`: at most `MAX_IDS`, else 400; blanks
    skipped) that becomes `AssetFilter.ids`; `is_bare` checks whether `q` and `ids` are both absent,
    so naming ids always takes the page form. `compile_regex` (≤256 bytes, 1 MiB size/DFA
    caps), `encode_cursor`/`decode_cursor`.
  - `http::assets::mutate` — `patch` (`PATCH /api/assets/{uuid}`), `bulk`
    (`POST /api/worlds/{world}/assets/bulk`), `original` (`GET …/original`, GM), `reconvert`
    (`POST …/reconvert`, GM), `delete_many` (`POST /api/worlds/{world}/assets/delete`, GM, `{ids, change?}`,
    all or none; an id that names no asset is `NotFound`), `delete_folder` (`DELETE /api/asset-folders/{id}?assets=reparent|delete&change=`).
- `ws::protocol` — `ServerMsg::AssetChanged { uuid, op: AssetOp, version }`, broadcast
  **out-of-band** via `Room::broadcast_aux`. `AssetOp` has four variants — `AssetOp::Created`,
  `AssetOp::Replaced`, `AssetOp::Moved`, `AssetOp::Deleted` — and `version` is always a real
  ordering token: `1` for `Created` (higher for a file an undo returns), bumped for `Replaced`,
  unchanged for `Moved`, the pre-removal value for `Deleted`.
- **`assets_fts`** — an FTS5 virtual table (`content`, `asset_id UNINDEXED`, `world_id
  UNINDEXED`, unicode61) declared in `0001_init.sql` alongside the documents FTS tables (see
  `shadowcat-codebase-documents-permissions`'s `data::search` seam for the document-side index,
  a SEPARATE table by design — assets have no permission tiers to partition by visibility). FIVE
  triggers keep it live (named assets_fts_insert/assets_fts_update_name/assets_fts_delete/
  assets_fts_tag_insert/assets_fts_tag_delete in `0001_init.sql`): one AFTER INSERT on `assets`,
  one AFTER UPDATE OF `original_name` on `assets` (delete+reinsert), one AFTER DELETE on
  `assets`, and one each AFTER INSERT/DELETE on `asset_tags` (delete+reinsert,
  keyed off `old.asset_id` on the delete side, a safe no-op if the asset row is
  already gone). `query_assets`'s full-text branch (`AssetFilter.query`) compiles the query via
  `data::search::build_match` and joins `a.id IN (SELECT asset_id FROM assets_fts WHERE
  assets_fts MATCH ...)`; an empty/punctuation-only query short-circuits to an empty page rather
  than reaching FTS5 with a syntax error.
- `Config.retain_originals` (default `true`; CLI `--retain-originals`, env
  SHADOWCAT_RETAIN_ORIGINALS) — host-level disk policy, forwarded into `NewAssetBytes`/`PostPublishDeps`/`FetchDeps`.
- `Config.image_max_bytes` (default `DEFAULT_IMAGE_MAX_BYTES`; CLI `--image-max-bytes`, env
  SHADOWCAT_IMAGE_MAX_BYTES) — the largest image file; forwarded to `process_staged` as `max_image_bytes`
  (see references/upload-validation.md).
- Client core (`src/client/core/src/`): `asset-rest.ts` (`listAssets`, `uploadAsset`,
  `replaceAsset`, `deleteAssets`, `deleteAssetFolder`, `queryAssets`, `patchAsset`, `bulkPatchAssets`,
  `reconvertAsset`, `originalUrl`, `restErrorText`), `asset-upload.ts` (`startChunkedUpload`,
  `CHUNK_THRESHOLD_BYTES`, `ChunkedUploadError` — whose `partial` carries the asset a
  single-shot upload created when only the follow-up placement failed, so a caller repairs it
  instead of re-uploading), `assets.ts` (`AssetResolver` — `url(uuid,
  variant?)`, `onAssetChanged`, `reconcile`; `AssetOp`,
  `AssetVariant`, `AssetChangedNotice`). `@shadowcat/types` re-exports the ts-rs `Asset`,
  `AssetMeta`, `AssetOp`, `AssetPage`, `PatchAssetRequest`, `BulkAssetRequest`,
  `CreateUploadRequest`/`CreateUploadResponse`, `AssetFolderEngine`.
- **`@shadowcat/module-asset-browser`** (`AssetBrowser` + focused sub-components) — the GM
  browser panel: reactive `FolderTree` (create/rename/delete-dialog/drag + accessible Move-to,
  dispatching `Operation::Move` via `buildMoveOp`), `FilterBar` mapped 1:1 onto `queryAssets` (`FilterState.sort` is `modified | name | size` and `sortDir` is `asc | desc`, sent as `AssetQuery.dir`; choosing a sort key resets the direction to `DEFAULT_SORT_DIRECTION`: modified and size descending, name ascending; `changesListing` and `countActiveFilters` compare both; the browser pins its controls and folder rows (`.pinned`, testid `asset-browser-pinned`) above a scrolling `.body` that carries `scrollFade` and fills its panel slot (`AssetBrowserPanel` sets `min-height: 0`), so the slot never scrolls; `PreviewPane` takes `pictureMaxHeight`, a third of the browser's height)
  (`FilterState.query`/`queryIsRegex` drive `AssetQuery.q` when
  not in regex mode, `nameRegex` when in it; testid `filter-query`),
  the `computeGridWindow`-virtualized multi-select `AssetGrid` (its tile track minimum is 96px,
  sized so a tile's centre stays clear of the 44px favourite star's touch target, which sits at the tile's top-left corner, with the audio glyph's top padding clearing it; the minimum
  follows the star, so a narrower track puts the star over the tile centre; in the narrow stacked layout `.layout` keeps `grid-template-rows: 1fr auto` (listing fills the panel) and only `.layout.has-preview` (`class:has-preview={previewAsset}`) switches to `height: auto; grid-template-rows: auto auto`, because in a panel-high grid the preview's auto row collapses to zero (a scroll container's automatic minimum size is zero) and the pane would render below the panel; its `.grid-viewport`, like `AssetList`'s `.list-viewport`, carries `contain: size` and a two-row floor, because the stacked container layouts size the listing row from content and a viewport that contributed its whole list would never scroll and would mount every row; `AssetGrid` re-reads its geometry when `items.length` or `columns` change, since the window counts rows against the stored scroll height), `PreviewPane` (optional `onClose`, close button and Escape, which closes it when the keystroke target is inside the browser or is an element holding the browser, because WebKit does not focus a tapped button and focus then stays on the panel container, with the document body and root elements excluded; it scrolls itself into view with `block: "start"` when it opens, since in a narrow panel it stacks under the listing; tags/rename/
  replace/download-original/reconvert/delete), `BulkBar`, and the sequential `UploadQueue`
  (model in `uploadQueueModel.svelte.ts` — a case-insensitive filesystem cannot hold
  `uploadQueue.svelte.ts` beside `UploadQueue.svelte`). Pick mode: the `assetPick` /
  `pickAsset` AppContext seam opens `AssetPickOverlay` (contributed into
  `shadowcat.surface:overlay`, deliberately NOT GM-gated — any member picks; the managing
  panel contribution is `gmOnly`). A pick whose `presets.kind` is `pdf` or `video` is locked to that
  kind (`AssetBrowser`'s `lockedKind`; `FilterBar` hides the Kind filter). Replaces the retired `@shadowcat/module-assets`.
  Browser additions: the grid has no native drag (the shared drag controller drives `FolderTree`
  and `AssetGrid`, with `ROOT_DROP_ID` clearing the folder; see `shadowcat-codebase-client-shell`);
  `FolderTree` is a thin wrapper over ui-kit's `DocFolderTree` and carries a context menu that calls
  the same handlers as its buttons. `AssetList` is the list view (icon, name, `fmtBytes` size, tags;
  `computeListWindow` virtualizes it), chosen by persisted view-mode buttons; `applySelectionGesture`
  is the selection rule both views share. Favourites (`getFavorites` / `toggleFavorite`, re-read
  before each flip) are per user and live under `ui_state.modules['asset-browser']`, the module
  settings namespace; `toggleFavorite` calls are serialized through one promise chain so two quick flips
  cannot drop one. The tab tool for personal preferences calls the same `toggleFavorite` and `setViewMode`, and
  `onChoiceChange` tells an open browser. `FilterState.favoritesOnly` makes `AssetBrowser`'s `reload` fetch only the
  favourites: `queryFavoriteAssets` sends the favourite ids through `AssetQuery.ids` in chunks of
  `MAX_QUERY_IDS` and merges the pages in the server's order, so that listing has no cursor and
  toggling a favourite does not refetch. `loadMore` restores its cursor when its page fails. `UploadQueue` takes a third
  constructor argument for the progress notification; it reports per-file progress through
  `AppContext.notifyProgress`, and `PreviewPane` does the same for reconvert. `fmtBytes` lives in
  `@shadowcat/core` `format`.
  `folderOps.ts`'s `folderChildren(docs, parentId, nameCompare?)` takes an INJECTED name-tie-break
  comparator (defaulting to a plain locale-compare, so the module stays independently
  testable with no `@shadowcat/ui-kit` dependency) — `FolderTree.svelte`, the production caller,
  passes `ctx.compare` (ui-kit's locale-reactive collator; see `shadowcat-codebase-client-shell`'s
  `I18n.compare`, in its references/appcontext-i18n-and-session-seams.md), so this pure sort module never constructs its own collator.
  `appendFolderSortKey(docs, parentId) -> number` (`folderOps.ts`) is the folder-tree caller of
  `@shadowcat/core`'s shared `appendSortKey`/`SORT_KEY_DENSITY` sibling-ordering primitive (see
  `shadowcat-codebase-client-shell` (references/appcontext-i18n-and-session-seams.md) for that primitive's general contract, shared with
  `appendNoteSortKey` in `shadowcat-codebase-tables-notes`): it derives its siblings from
  `folderChildren(docs, parentId)` (using `folderChildren`'s default comparator — the append key
  depends only on the numeric `sort` values, not name order) and feeds their `sort` values
  through. `buildFolderDoc(world, name, parentId, sort = 0)` takes the allocated key as an
  explicit fourth argument; the `0` default serves a caller with no sibling list to allocate an
  append key from.

## Delete and undo

- `Room::delete_assets` (`ws::room::assets`, `AssetDelete`) writes asset rows, a deleted folder's
  document and the undo record in one command (`data::sqlite::asset_writes`). Files already gone
  are skipped; when no named file is left and no folder is named it answers `NotFound` and writes
  nothing, so the loser of two deletes at once sends no empty command. Inside a program's
  call `commands::call::change_id` names the change when the request does not.
- `data::asset::removal`: `AssetStore`, `AssetWrite`, `RemovedAsset` (the record with both tag
  lists and its trash ids, kept in `UndoRecord.removed`). A delete of files alone keeps no record
  when the trash keeps nothing (`Trash::keeps`).
- `ws::room::undo::assets` restores the rows and files one version up, and a redo deletes them
  again. A file the trash no longer holds is skipped with a `file_gone` warning; a file whose folder
  is not there returns to the top level. Only a GM's undo writes assets. A folder delete that keeps
  its files records `MovedFiles`, and its undo moves them back into the folder.
- Client: `Welcome.keeps_deleted_files` (`WorldSession.keepsDeletedFiles`) says whether a delete
  can be undone; `AppContext.deleteAssets` / `deleteAssetFolder` put it on the undo list. The shell's
  `LiveAssetResolver` (an `AssetResolver` whose URLs a reactive context follows) swaps a picture on
  screen for the placeholder and back.

- **Upload queue placement.** `AssetBrowser` renders `UploadQueue` inside its controls snippet, directly under the upload control (the snippet is rendered by both the horizontal and vertical layouts), not at the bottom of the content area.
