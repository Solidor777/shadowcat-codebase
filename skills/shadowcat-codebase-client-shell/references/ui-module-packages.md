# Client shell - UI module packages

Part of shadowcat-codebase-client-shell: per-package notes for entry, core-ui, panels, stage, topbar, statusbar, settings, game-settings, scene-browser, chat, combat-tracker, notes and tables; read it before changing one of those modules or the layout grid.

- `src/modules/{entry,core-ui,panels,stage,topbar,statusbar,settings,game-settings,scene-browser,
  chat,chat-composer,chat-card,combat-tracker,notes,tables}/` — entry = `@shadowcat/module-entry` (login + world mgmt, behind
  `<Entry onEnterWorld>`); core-ui owns the layout grid + region surfaces into the singleton
  `root` (its main region hosts `shadowcat.surface:panel-host`; BOTH cells of the `1fr` row —
  `.main` AND `.toolrail` — carry the growth cap (`min-height: 0` + a non-visible `overflow-y`),
  because a grid row is at least as tall as its tallest item's minimum contribution: one
  uncapped cell grows the row, the grid and every sibling past 100vh, the document becomes
  scrollable, and a canvas rect measured before a scroll lands raw-coordinate gestures off the
  canvas — which is how a `ToolRail` taller than the row once broke token placement. `.main`
  hides overflow (the panel host owns inner scrolling); `.toolrail` scrolls its stacked
  contributions itself (`overflow-y: auto`, `overflow-x: hidden`). `Layout.test` enumerates
  the row's cells against the cap, reading component styles through jsdom's cascade — core-ui's
  vitest config compiles them with `emitCss: false`, since vitest never attaches an emitted CSS
  asset to the document); the grid's compact/expanded
  switch is keyed SOLELY off `sizeClass()` (48rem, `ui-kit`'s single breakpoint axis) — no
  media query; `grid-template-rows` reserves a status bar row of `var(--statusbar-height)` (default `2rem`) in both states, which grows to `max(var(--statusbar-height), var(--input-height-coarse))` on a coarse pointer (see references/buttons-motion-and-touch-styling.md).
  panels = the panel manager ([[shadowcat-codebase-panels]]); stage = the canvas stage well
  (inviolable — never docked/floated/minimized); the panel modules each contribute one
  `shadowcat.panel`; defaults are launcher-closed for every panel except chat (docked right
  by default); game-settings gmOnly. `topbar` = `@shadowcat/module-topbar`: hosts
  `LauncherMenu` (open/close any registered panel by id via `AppContext.panels.toggle` — a
  TOGGLE that minimizes a panel already in front but brings a docked background tab, a covered
  floating window or a non-shown compact view forward instead; each item is a `role="menuitemcheckbox"`
  whose `aria-checked` reads `AppContext.panels.isOpen(id)` live, `launcher-item-{panelId}`
  testids, a11y menu + focus management; the shell e2e suite's ONE idempotent `openPanel`
  helper in `fixtures.ts` reads that attribute and the panel slot's visibility (an open panel is given a short settle wait to appear, because clicking an open panel about to appear would minimize it) and clicks only when the panel is not on screen, dismissing the
  dropdown with Escape otherwise because the full-viewport launcher backdrop intercepts a second
  trigger click) + `Presence` (member
  roster; each badge's title and accessible label read `name (pronouns)` when the member's
  `ctx.memberProfiles` entry carries pronouns) + a standing settings-entry button that toggles `settings:panel` through the same
  `AppContext.panels` seam — imports NOTHING from `@shadowcat/module-panels` (seam boundary by
  design: topbar's package.json declares no module-panels dependency and the launcher talks to
  panels only through `AppContext.panels`; NOT lint-enforced — the repo's sole
  `no-restricted-imports` rule covers `dockview-core` only, and .svelte files are unlinted).
  Below 48rem the
  topbar drops the world-name label and the scene-tools `ToolRail` collapses from a vertical
  side rail into a horizontal bottom strip (`sizeClass()`-driven, same axis).
  `game-settings` = `@shadowcat/module-game-settings` (GM-only): EDITS the world's singleton
  config-docs (every one server-seeded at world creation/join) — the vision/lighting trio
  (`world-settings`/`light-gradation`/`vision-modes`, resolved by
  `resolveSceneSettings`/`resolveGradation`/`resolveVisionModes`),
  plus `dice-settings` and `chat-settings` (the `hyperlinks` +
  `link_previews` tri-state toggles). World-defaults inputs display the provenance-resolved
  EFFECTIVE value while writes carry the RAW stored overlay leaf as the OCC pre-image, and the
  reset control CLEARS the leaf (writes null) so resolution falls through — never a
  client-resolved literal. The chat/dice server resolvers + segments are covered by
  `shadowcat-codebase-chat`/`-dice`. `game-settings` also carries three combat editors
  (`CombatSettings`/`CombatSceneOverrides`/`ResourceRegistryEditor`) and `combat-tracker` =
  `@shadowcat/module-combat-tracker` (the default combat tracker panel, order 2, launcher-closed)
  — both own end-to-end here (`CombatController`/`AppContext.combat` in references/appcontext-i18n-and-session-seams.md is their dispatch
  layer); the document/resolver shapes they read and write are `shadowcat-codebase-combat`'s.
  `notes`/`tables` (order 3, launcher-closed, neither `gmOnly`) = `@shadowcat/module-notes`/
  `-tables` — `NotesPanel`'s tree comes from `buildNoteTree` (`tree.ts`, a pure helper: a child
  whose parent is absent from the recipient's own view promotes to root rather than hiding, and
  every level orders by `(engine.sort, created_at)`); `NoteTree` rows keep the name on one line (the full name is the button's `title`) and put the actions in a row `RowMenuButton` (label "Actions", `rowMenuItems`: Move to and Delete only, under the same gates as the right-click menu, which also holds Open); `TablesPanel` is a flat name-sorted list.
  Both live-search via `docTypes: ["note"|"table"]` (no client-side re-filter), gate Create on
  `canCreate`/Delete on `canDelete`, and are the panel-level consumers of `buildNoteDoc`/
  `buildTableDoc`/`buildMoveOp`/`firstChannel` in references/session-state-theming-and-chat-seams.md. The doc_type sheets these panels open into
  (`NoteSheet`/`TableSheet`) belong to `shadowcat-codebase-sheets`, not here.

- **Skip links and landmarks.** `Layout`'s `SKIP_TARGETS` lists the skip links in Tab order: `sc-stage` (map), `sc-panels`, `sc-chat` and `sc-tools` (`layout.skipToTools`). A link shows only while its target element is rendered (no ancestor `display: none` or `visibility: hidden`, read from computed styles), because a closed, minimized or compact-hidden panel keeps its element in the document. `sc-panels` and `sc-tools` are the layout's own cells; the map and chat ids belong to other modules. The tool rail cell is an `<aside id="sc-tools">` landmark labelled `tools.title`.
- **Short-dock combat tracker and table-sheet labels.** `CombatTrackerPanel`'s scroll region `.body` keeps `min-height: var(--input-height-coarse)` so one 44px row stays visible on a short dock. The panel picks one of three layouts from its own height (one measurement pass of rects and computed styles on mount and on every resize of the panel or its children, with no feedback loop): the full header when the full header, two 44px rows, the other in-flow children (title, paused notice, bottom bar) and the gaps fit; the short header (`short`) when they do not but the short header and one row do; otherwise the `column` layout, where the section itself scrolls as one column (it carries `use:scrollFade`, `.body` takes its natural height) so the header, rows and bottom bar stay reachable in a narrow dock or the Float window. `CombatHeader` renders two hidden, inert, `aria-hidden` copies, one of each header layout, at the live header's width in every layout and reports their heights through the bindable `fullHeight` and `shortHeight` props, so switching layouts changes none of the inputs; a scroll bar in the column layout only narrows the width, which keeps or raises the measured heights, so there is no flip-flop and the root reserves no `scrollbar-gutter`. A zero height keeps the full header. Coupling: the pass skips the `.header-frame` child (counted by the copies), any span child (the busy text) and `display: none` children, and takes the row height from `.body`'s `min-height`, so a new root-level `<span>` is left out of the budget and renaming `.header-frame` or `.body` breaks the choice. jsdom has no layout, so the panel tests fake rects by the copies' `probe` and `short-probe` classes. The current-turn scroll moves `scrollTop` of whichever element scrolls (the root in the column layout, `.body` otherwise). The header's meta line (turn label + Notation) is a wrapping flex row, so the turn label takes its own line whenever the Notation field does not fit beside it (a long name, or a narrow dock). Header tests query `header button`, because the copies also hold buttons. `CombatHeader` keeps one list of `HeaderAction` descriptors: the full header draws them as buttons in their `ActionArea`, the short header draws the switcher, the round counter and Roll all inline and the rest as entries of one "More actions" `RowMenuButton` + `ContextMenu` (a player gets no menu). A layout switch closes an open menu. `TableSheet` stacks each field's label text above its control (a flex column on `label`, matched through `:global` for the row and entry editor children).
- **`LauncherMenu`'s menu is `width: max-content` with `min-width: 12rem` and `max-width: calc(100vw - var(--space-4))`**, so a long panel name widens it without leaving the screen. Rows are single-line (`white-space: nowrap`) and the name ellipsizes once the menu reaches its cap, so the `Hide`/`Open` word stays in view.
- **Scene browser and scene settings write bounds with the picture.** `SceneBrowserPanel.setBackground` writes `engine.background` and, when the picked asset has a known size, `/engine/bounds` (`boundsEditForPicture`) and removes `backgroundOffset` and `backgroundScale` in the same update (the new picture starts at the origin at scale 1). `SceneSettings.setGrid` (game-settings) looks the picture up first (a failed lookup resolves to no picture), reads the grid AFTER that await so an edit that lands during the lookup is its base, and always applies the grid edit; bounds are added through `drawnPictureBounds` with the stored offset and scale, only when the picture size is known. See references/regions-portals-placements-and-bounds.md in `shadowcat-codebase-scene-rendering`.
- **Scene naming and Configure.** `sceneDisplayName(name, index, t)` (ui-kit) is the one scene label (own name, else "Scene N" from list position); the scene list, the `SceneSettings` picker and the `GameSettingsPanel` section heading all use it. The scene browser's Configure runs `ctx.sceneSelection.select`, `ctx.settingsNav.open("game-settings:panel", "scene")` and `ctx.panels.open`; `SettingsLayout` records the page a `requestedCategory` opened and hands `SettingsSection` a `landed` flag (class `landed`, `data-landed`, an accent ring) that clears when another page opens. `SceneSettings` inherit rows add "Inherited: {layer}" to the row description while the scene has no value of its own (`resolveSettingProvenance` with its own subscriber). A newly created scene scrolls into view and takes a `fresh` ring for a moment. The created-scene notice names the scene with `sceneDisplayName` at the list index read BEFORE `ctx.dispatchIntent`: the store applies the create optimistically at once, so reading `scenes.length` afterwards would count the new scene and number it one too high.
- **Entry screens.** `WorldSelect`: Create world and Join disable and read a pending label (`Creating...`, `Joining...`) while the request runs, Join shows a `role="status"` line before entering, a row click shows an "Entering" status and disables the enter buttons (the shell navigates away), rows carry a decorative chevron (the accessible name stays the world name and role), and a GM row's Delete lives in a per-row outlined `RowMenuButton` (label "Actions", `outlined` draws the control-edge border so it reads as a control on the card) opening a `ContextMenu` whose danger item arms the unchanged typed-name confirmation. `Entry`'s loading step is a card-shaped `main.entry.loading` box (`aria-busy`) so the login card does not shift the layout; `Login` focuses its first field on mount on every device class. `WorldSelect` puts the Create and Join forms in sections with headings (`worlds.createHeading`, `worlds.joinHeading`); once the first world list request has settled, an empty list puts the invitation form first and primary with Create quiet, while a non-empty list keeps Create first and primary, and world rows are `btn-primary` too (so a populated screen has more than one primary button).
- **Topbar rows.** `LauncherMenu` rows carry a visible muted `Hide` or `Open` text (an `aria-hidden` span: the accessible name stays the panel name), a check mark slot and a `Hide {name}` / `Open {name}` title. `Presence` falls back to a deterministic fill (an FNV-1a hash of the user id to a hue, fixed saturation and lightness, glyph via `glyphOn`) when a member has no profile colour. The pause prompt passes `labelKey` to `promptDialog` and its label is the one word "Note".
- **Notes and asset browser rows.** `NoteTree.deleteNote` awaits a danger `confirmDialog` naming the note before dispatching (the context-menu Delete uses the same function); Move to and Delete sit behind the row's `RowMenuButton`, and `NotesPanel` caps `.notes` at 40rem. `PreviewPane` takes an optional `onClose` and draws a close button; Escape closes it through the coordinator at `ESCAPE_PRIORITY.TOOL`, filtered to keystrokes inside the asset browser or on an element that holds it (a tap on WebKit leaves focus on the panel container) so menus, overlays, modals and the inline rename win. `AssetBrowser.fileAssets` raises a notice naming the destination after a successful move. The regex toggle in `FilterBar` has an accessible name (`aria-label`) and is unboxed and muted when off.
