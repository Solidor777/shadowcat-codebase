Part of the shadowcat-codebase-backups skill.

# Backups and checkpoints: key files and seams

## Files on disk

`Config::world_backups_path` is `worlds/` under `backups_dir` (default `backups/` beside the
database), one folder per world with `backups/` (each single backup's content and facts) and
`checkpoints/` (documents, list, own file). Checkpoints share no files with each other or with
single backups. An unpacked list, backup or document line is at most 64 MiB.

## Server

- `checkpoint` (`mod`): `BackupId` (document plus content hash), `SavedId`, `BackupScope`, the
  view types, `AutomaticReason` (large change, before restore).
- `checkpoint::store`: `CheckpointStore`, one lock per world. `prepare` checks and reads in one
  transaction, `write` makes the files, so a refused write leaves nothing. `drop_old` keeps the
  newest `AUTOMATIC_KEPT` of each kind the server made.
- `checkpoint::names`: the name a GM knows a token or chat message by.
- `Room::checkpoint_step` (inside a commit, files written after every check passed) and
  `Room::checkpoint_before` (callers that do not hold `publish_guard`, such as a template push).
- `ws::room::restore`: `Room::restore`, `RestoreOf` (documents, a whole world, settings),
  `RestoreReport`. With a whole world, a document the backup lacks is deleted. Deleting orders
  combatants first, since deleting a creature takes its combatant along.
- `http::world_backups`: `create`, `list`, `types`, `documents`, `document`, `update`,
  `restore`, `delete` under `/api/worlds/{id}/backups`; each handler is also a tool. A
  restore reads every backup it needs before writing.
- `http::server_backups`: `/api/admin/backups`. A create that fails in one world deletes the
  others it made; a restore reports each world and goes on past a refused one.
- Deleting a world calls `discard_world`; startup calls `discard_leftovers`.

## Client

- `backup-browser` module: the Backups panel (`backup-browser:panel`, `BACKUP_PANEL`): list,
  filters, rename, tag, restore, delete, new backup.
- `backupMenuItems` (ui-kit): every menu that offers `deleteMenuItems` for a document of its own
  offers Back up above it. `notifyBackedUp` is the one notice.
- `BackupNav` (`AppContext.backupNav`): `open` a document's saved versions, or the world or
  settings list; the panel reads `pending` and `consume`s it.
- Settings pages World, Settings and Server (`settings` module; `ServerBackupSection`).
- REST wrappers: core `world-backup-rest`, `server-backup-rest`.
