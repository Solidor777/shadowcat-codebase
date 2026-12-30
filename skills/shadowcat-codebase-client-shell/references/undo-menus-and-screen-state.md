Part of the shadowcat-codebase-client-shell skill; read it before touching undo in the client, a field that writes a document, a document's right-click menu, or state that both the screen and a tab tool change.

# Undo, menus and state shared with tab tools

## Undo

- `AppContext.undo` (`UndoApi`, from `WorldSession`'s `undo` getter) is per tab. `UndoStack` (core
  `undo-stack.ts`) holds it: `dropRedos` after a new change, `dropMovesOf` when another write
  changed a token's position. A request kind that changes documents must register its request id with the
  session, or its change is not listed.
- One entry is one change: a move request (all its tokens), a template push (all its copies), and
  an asset or folder delete through `AppContext.deleteAssets`/`deleteAssetFolder`, which module
  code uses instead of the core REST calls. With `keepsDeletedFiles()` false a file delete is
  final, so it is not listed and drops the redo entries. A move entry of a non-GM lists its tokens
  (`UndoItem.playerMoveOf`): `dropMovesOf` takes a displaced token out of it and drops an emptied
  entry.
- `labelOf` and `labelName` (core `undo-label.ts`) with `tokenDisplayName` are the one naming rule
  for an entry and its warnings. `docTypeLabel` names a document type, so a module that adds one
  adds its singular and plural message keys.
- The History panel, the Undo and Redo buttons and their shortcuts are in the top bar module
  (`KeybindingOptions.byLetter`, `isApplePlatform`). Notices keep line breaks.

## Fields and menus

- A number or text field that writes a document uses the `saveOnLeave` action with the
  document's id as `target`, never `onchange` or `bind:value`: it saves once, to the document the
  edit began on. An editor's callbacks therefore take `(target, change)`.
- `changeField` reads the stored value by document id at call time, maps it and writes it with
  the read value as the pre-image.
- Delete in a menu is `deleteMenuItems` (embedded: `deleteEmbeddedMenuItems`), confirmed through
  `confirmDelete`, named by `documentName`; a list row opens its menu with
  `createRowMenuTriggers`. A menu with Delete for a document of its own also has
  `backupMenuItems` (`shadowcat-codebase-backups`; `AppContext.backupNav`).
- `CopyField` is the read-only value with a copy button.

## One state for the screen and tab tools

A tab tool changes what the screen changes, through the same object, never a second path
(`shadowcat-codebase-commands`).

- View controls: `StageView` (`stageView.svelte.ts`, with `viewAsCandidates`).
- Tours: `ToursApi` (`AppContext.tours`), with the onboarding module's `replayableTours` and
  `replayTour`.
- User settings: `userSettings.svelte.ts` (`builtinPages`, `userSections`, `userPageIds`,
  `userSettingRows`, `fieldAccepts`, `writeUserSetting`), read by the settings window, the settings
  file (`createUserSettingsTransfer`) and the tools.
- Audio: `listeningAs`. Keybindings and tab tools: `WorldSession`'s `keybindings` and `tabTools`.
- `AppContext.agents`: the members a program is working for.
- A test that mocks the ui-kit entry point does not reach ui-kit's own internal imports.
