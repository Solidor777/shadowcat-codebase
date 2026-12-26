---
name: shadowcat-codebase-backups
description: "Use when touching Shadowcat backups and checkpoints: the server's file store of saved documents, the world and server backup routes and tools, the restore of a world in its open room, automatic checkpoints, the backup-browser module, the Back up menu item or the Backups settings pages. Covers src/server/src/checkpoint, src/server/src/ws/room/restore.rs, src/server/src/http/{world_backups,server_backups}.rs, src/modules/backup-browser, the client's world-backup-rest and server-backup-rest, and ui-kit's backupMenu and BackupNav. Invoke shadowcat-codebase-core first."
---

# Shadowcat — Backups and Checkpoints

## Purpose

A backup is one document as it was; a checkpoint is a named list of backups. Both are files the
server keeps per world, and a restore writes them back into the open room as ordinary changes. Three
kinds reach people: a world backup (the whole world, one type, or picked documents), a settings
backup, and a server backup (one checkpoint in every world, under one id). No kind holds accounts,
passwords, members, invites, agent keys or uploaded files, and no restore touches them.
User view: `docs/site/guides/hosting.md` ("Backup and restore").

## Key files & seams

Read references/key-files-and-seams.md before editing any of these.

| Area | Seam |
| --- | --- |
| Store | `CheckpointStore` (`prepare`/`write`/`make`, `list`, `read`, `read_checkpoint`, `update`, `delete`, `drop_old`, `discard_world`) |
| Restore | `Room::restore` with `RestoreOf`, answering `RestoreReport` |
| Automatic | `Room::checkpoint_before`, `AUTOMATIC_CHECKPOINT_OVER`, `AUTOMATIC_KEPT` |
| Routes and tools | `http::world_backups`, `http::server_backups` |
| Client | `backup-browser` module, `backupMenuItems`, `notifyBackedUp`, `BackupNav`, `world-backup-rest`, `server-backup-rest` |

## Hard invariants

- **Settings are apart.** Documents of `SETTINGS_DOC_TYPES` are saved by the scope `Settings` and
  no other; a scope that names one is refused. `is_document_to_back_up` also leaves out
  `SYSTEM_DEFAULTS_DOC_TYPE`; every other new document type is in world backups unless it is added to
  that exclusion.
- **An id is parsed, never used as a path**, and an item is looked up only in the folder of the
  route's world, so another world's item does not exist. Every file name is ids and a hash.
- **A file under its final name is whole** (temporary name, flush, rename), and a checkpoint exists
  only once its own file is written, after its documents and list.
- **No index.** A list reads the small files; a damaged one shows as a row and no filter hides it.
  The hash of a document is checked whenever it is read.
- **A restore is checked in full before anything is kept**, holds `publish_guard` throughout, and
  first saves what it writes over (`RestoreReport::safety`). Without that save the write is refused
  (`DataError::NoBackup`). It writes as `WriteOrigin::BackupRestore`, sets off no trigger, and
  keeps the table state (active scene, pause).
- **A large change gets a checkpoint first.** A write that changes more than
  `AUTOMATIC_CHECKPOINT_OVER` documents makes one, or is refused; a dry run only says so.
- **A deletion goes to the trash** as one folder; `discard_leftovers` clears what a stop left.
- **Server backups take a password login.** Only an admin signed in with a password makes,
  restores or deletes one, and no key or tool reaches those routes.

## Gotchas

- A version that lies only in a checkpoint has no files of its own: `update` creates them,
  `delete` answers `NotFound`. Renaming or tagging what the server made keeps it for good.
- A part of a server backup cannot be deleted from a world.
- Port forwarding is for an admin signed in with a password (`is_admin_in_person`): a key neither
  saves, sees nor restores it. A tool call hands a route `Caller` with `agent: None`, so a rule that
  refuses keys must also ask `current_call`.
- A settings restore also switches modules (leaving out one that cannot be enabled here) and may
  change port forwarding; `RestoreReport::left_out` names what it did not put back.
- A large restore is written as several commands (`RESTORE_COMMAND_BYTES`).
- A document whose owner's account is gone comes back with no owner.

## Pointers

- Tool side of the same routes: `shadowcat-codebase-commands`.
- Config and trash: `shadowcat-codebase-server-ops`. Undo, a separate mechanism built on the event
  log: `shadowcat-codebase-documents-permissions`.
- Relationships: `graphify query "checkpoint backup restore store"`.

## Reference files

| File | Holds | Read it when |
| --- | --- | --- |
| references/key-files-and-seams.md | File layout, store, restore order, routes, client pages | editing or locating backup code |
