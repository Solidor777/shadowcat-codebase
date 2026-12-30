Part of the shadowcat-codebase-documents-permissions skill; read it before touching undo and redo, what a delete takes with it, or a new engine type that links to another document.

# Undo, redo and cascades

## Undo and redo

- Each tab has its own list, and each agent key its own history. `data::undo_record`
  (`UndoRecord`, `UndoKind`, `UNDO_KEPT` over all tabs, or one key's changes, together) records what
  a change did, and is never sent to a client. The wire is `undo_change`, `change_undo`,
  `change_redo`, `undo_result`, `undo_error`. It covers document writes and deleted asset rows and
  files (`shadowcat-codebase-assets`). Writes through the HTTP document routes (`Room::publish`) keep
  no record.
- `Room::put_back` (`ws::room::undo`) puts back only what the change touched, in one write under
  `WriteOrigin::Undo`, logged with its own record; redo is the undo of the undo. Everyone, a GM
  too, undoes only their own change. `StoredCommand.key` names the agent key a write was made with:
  a person's undo never takes a key's change, nor a key another's, and work of another key of the
  same account warns as another person's does (`of_another`).
- `Room::put_back_own` (`ws::room::undo::own`, behind `change_undo` / `change_redo`) derives the
  caller's history from the event log, so it outlasts a restart; a new change leaves nothing to redo.
  A change that cannot go back, or has nothing left to write, is passed over with a `passed_over`
  warning and the one before it is taken.
- **Rights are the plan's own.** `WriteOrigin::Undo` skips the per-operation capability gates
  (`skips_capability_gates`); `Room::put_back` checks only what `Plan` lists in `needs` (a move asks
  `may_move`). What the server changed for the person goes back without their right while nobody else
  has changed it since. An operation added to an undo plan without a `Need` is written with no
  permission check.
- A value changed by someone since is put back anyway and named in a warning. A thing that is gone
  is left out, and so is a document that would fail a check. Warnings speak only of what the person
  may read. An unknown, foreign or spent change gets one shared text; a move of a passed turn says
  so.
- A move undo leaves a token someone else or a region has displaced, warns `MovedSince`, returns the
  rest, and refuses when all are displaced. What each token spent is in `UndoRecord.spent`.
- A move, a door toggle, a redone placement and a portal step are asked their own rules again. A
  player's token goes back only to where their own move began, and not if another write has
  displaced it since.
- It draws nothing random, posts no message, fires no region trigger and sets off no turn trigger
  (`Room::settle_put_back`; `WriteOrigin` `keeps_saved_state`).
- A push of a template is one change (`UndoKind::Push`), its copies going back together. Undoing a
  pull or revert asks `may_still_merge` first, a push `may_still_push`; either admits `/base` and
  never writes `property_overrides`, root or embedded.
- An encounter's turn and round are put back only when no later write still stands, and a deleted
  combatant returns at its old place. Effects removed because they counted that combatant's turns
  (`LeftFights::counted`) go back even when the rest the server wrote beside the encounter is skipped.

## What a delete takes with it

- One walk under the delete (`data::sqlite`'s transaction documents): the children, the tokens
  linked to a deleted actor, the encounters whose scene is deleted. A token relinked in the same
  command stays.
- A combatant leaves its encounter when it is deleted or its creature is (`leave_fights`): it goes
  with its token, or with its actor when it names no token. The deleter needs no right on the
  encounter, and a turn that passes on fires its triggers.

## Links

- Every engine type has a row in `data::links` `LINK_TABLE`. A link a player may not see reads the
  same as a missing one.
