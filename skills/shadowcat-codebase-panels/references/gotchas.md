# Panel Manager: Gotchas

Part of the shadowcat-codebase-panels skill. Read it before changing engine wiring, pop-out windows, floating geometry or registration, and when a panel behaves unexpectedly.

## Gotchas

- **`compact.order` is also the known-panels set.** `placeNewRegistrations` treats an id already in `compact.order` as placed, so a closed panel stays in the order and is never re-defaulted by a later registration; `prune` drops an id only when it is unregistered. Close moves `compact.activeView` through `leaveCompact` to the nearest open panel after the closed one in `compact.order`, else the nearest before it, else `null`; opening a panel makes it the view. `prune` keeps a `null` `activeView` (it records that the user closed every panel; only a non-null view whose panel was dropped falls back to the first survivor). `placeNewRegistrations` seeds a null view from `persistedSource`'s view, else the first panel in `compact.order` the default layout opens docked or floating, else the first id, only when the layout had no known panels; a view seeded from that fallback that rests on a closed panel moves to the first panel a later call opens (registrations arrive in more than one batch at boot). It leaves the view `null` when the layout already has panels, or when `persistedSource` records a null `activeView` over a non-empty order, so a reload with every panel closed stays closed.
- **An absent saved layout is not a reset.** `decodeLayout` returns the fallback with `reset: false` and `source: null` for `null`, `undefined` and `{}` (a world with no stored `panelLayout` blob); a present but malformed blob, an empty array included, sets `reset` and fires the `onReset` toast. A layout whose encoding equals the default for the registered panels and the viewport is persisted as `null` (`PanelsControllerDeps.setPanelLayout(null)` removes the world's stored key; `#persist` skips this while a saved layout that differs from the default is still the restore source, because a tree that momentarily equals the default is then a partial restore; a world that loaded such a layout and is later arranged back to the default keeps storing the blob until Reset layout or a named-layout load clears the source, and the next save stores `null` for a stored layout that equals the default), so a default layout never grows the account's UI state; the default is rebuilt on load, on the first layout change that departs from it, or when `PanelsController.syncRegistrations` places a late registration.

- `register()` runs once per world entry (fresh ModuleRegistry per WorldSession) — one
  DockviewEngine per session, not app-wide. **FakeEngine reaches NO production path**: it is the
  default only when a caller mounts `PanelHost` WITHOUT an `engine` prop
  (`PanelHost`'s `engine ?? new FakeEngine()`), and the shipped module's `register()` always
  supplies a `DockviewEngine` — so that branch is taken today only by the test suite. It remains a
  real fallback SEAM any bespoke host could use; it is not dead code, and it is not production code.
- **`EngineAdapter.focus` is wired at `PanelHost`'s `onOp` callback, not inside `PanelsController`
  itself** — the controller holds no engine reference (only `PanelHost` does), so `PanelHost` calls
  `eng.focus(op.id)` for every `LayoutOp.open` its `PanelsController` construction-time `onOp`
  callback observes, alongside the existing `describeOp` live-region narration. This reaches
  `PanelsController.focus(id)` (→ `this.open(id)` → `dispatch`) from ANY caller of the reachable
  chain — `sheetsController` → `PanelsBridge` → `PanelsController.focus`, the topbar launcher's
  `open`, and an engine-originated reopen gesture alike. `dispatch`'s same-reference no-op contract
  means `onOp` (and so `eng.focus`) never fires for an "open" that changed nothing (e.g. an
  already-active docked tab or already-topmost floating window) — there is nothing to raise in
  that case. `DockviewEngine.focus` and `FakeEngine.focus` both early-return on `STAGE_ID`
  (structurally identical guard, not a coincidence of neither being called). The same
  no-engine-reference split shapes the restore gesture: the controller only DECLARES the
  `PanelsNoticeAction`; `PanelHost`'s `onNotice` callback assembles the actual `run` from
  `EngineAdapter.restorePopouts` + `PanelsController.restorablePopouts` host-side.
- Panel modules `requires` `PANEL_CONTRACT`, which topologically activates `panels` FIRST —
  late panel registration is the ROUTINE order, not an edge case.
- dockview's `onDidRemovePanel` fires synchronously inside `removePanel` — transition guards
  must be armed before the call.
- FakeEngine sizes its zones explicitly, because a zone `<div>` with no width of its own stretches
  to `host`'s full cross-size under `align-items: stretch`: `init()` nests a `row` flex container
  (left/center/right) with `bottom` full-width below it, and `apply()` applies `ZoneNode.size` as
  each zone's actual px width/height on every reconcile, with `min-width: 0`/`overflow: auto` on
  the zone and `width: 100%; min-width: 0` on each group `<div>` so oversized content scrolls
  within the zone instead of escaping it.
- jsdom cannot simulate a real pointer-drag gesture — `dockview.test` unit-tests
  `DockviewEngine` directly under jsdom (init/apply/DOM adoption) with duck-typed
  `DockviewWillDropEvent`s standing in for drops. NO e2e test exercises a real dockview tab
  drag either (`panels.spec` covers launcher-open→dock→reload-survival, re-toggle→
  minimize-to-chip, and the compact/expanded 48rem axis — launcher-closed defaults mean
  there is no chip on a fresh world until a panel is minimized); real-pointer drop-position
  classification fidelity is a known manual-QA gap — missing e2e coverage for an
  otherwise-correct path, not a defect in the logic itself.
- On any dockview-core version bump, re-verify `--z-popover` (1000, defined in `_semantic.scss`)
  still clears dockview's floating-overlay z-index (`--dv-overlay-z-index`, 999 at 7.0.2) — the
  popover menus stack above floating panel groups only by that numeric margin.
- Dragging a panel into an already-open popout group emits `LayoutOp.popOutInto` (never a
  pseudo-edge dock): `DockviewEngine.#handleWillDrop` and `#handleGroupWillDrop` classify a
  target group found in `#popoutWindowKeys` directly, ahead of `#toDropSite`, and delegate to
  `#handlePopoutWillDrop` — flat placement semantics (every dockview group-model will-drop
  kind — tab, header space, content — means "into this window"; the tree's flat panel list
  cannot represent a sub-window split anyway), an imperative per-panel `PanelApiImpl.moveTo` under the
  moving lock (mirroring `restorePopouts`'s joins, so no spurious `LayoutOp.close` ops),
  floating-source a11y teardown, and a fail-closed veto (preventDefault, no op) when no
  subject resolves to a live panel. A subject already living in the target window skips the
  move but still emits its op — the reducer's `LayoutOp.popOutInto` case is a same-reference no-op
  for an already-listed id, so it self-heals desync. The sync side:
  `DockviewEngine.#popoutGroupSubs` wires the popout group's own `onWillDrop` (closing the veto
  bypass, mirroring `#groupWillDropSubs`'s per-zone-group wiring) plus `onDidAddPanel`/
  `onDidRemovePanel` (keeping `#poppedOutGroupPanels`'s per-group array in sync with dockview's
  own nested-gridview drop target) the moment a pop-out succeeds, in `#popOutPanel`'s success
  branch — the single chokepoint every popout-group creation funnels through (the menu's
  `#requestPopOut` and `restorePopouts` alike), since `apply()`'s zone loop never
  touches one. Disposed in `#handleRemovePopoutGroup` (unconditionally, alongside the existing
  `#poppedOutGroupPanels`/`#poppedOutOriginGroups` cleanup) and in bulk by `destroy()`.
- `restorePopouts` re-opens each saved window on ONE user gesture (the notice action's click
  covers every `window.open` inside): the first restorable panel pops out through
  `#popOutPanel` under the window's ORIGINAL key — the reducer's `LayoutOp.popOut` case treats a
  repeat key as reviving the retained dormant record, redefining its panel list — at the
  window's saved rect, and each remaining panel then joins that window via dockview's own
  panel move-to API (its internal moving lock brackets the move, so no component-level
  add/remove events fire and no spurious `LayoutOp.close` ops result) plus a `LayoutOp.popOutInto`
  op. Partial records are tolerated: panels with no live panel (unregistered since the save)
  or already living in a popout are skipped, and a window with no restorable panel is
  skipped whole. A menu pop-out always mints a FRESH key (`randomUuid` from `@shadowcat/core`, the secure-context-safe
  id source) — a dormant
  record the panel belonged to stays intact for its remaining panels until a restore
  gesture revives it.
- A gesture-time pop-out reuses the panel's saved geometry when a dormant record carries
  one (`#savedPopoutRect`), clamped to the CURRENT screen's available bounds by
  `clampScreenRectToAvailable` before reaching the driver — the machine that saved the rect
  may have had a different display set, and a window reopened fully off-screen is lost UI.
  A degenerate zero-area `screen` read (headless test DOMs report all-zero screens) means
  the bounds are UNKNOWN: the saved rect passes through unchanged rather than clamping to a
  useless 1px box.
- The popped-out window's theme follows every later swap: the popout `Document` is captured
  via the on-did-open callback in the driver's `DockviewPopoutGroupOptions` (fired
  synchronously once `window.open`
  succeeds, before the driver's promise settles) and registered with the ui-kit theme
  controller (`theme.registerDocument`, tracked in `#popoutDocumentUnsubs`); inline theme
  application beats the stylesheets dockview clones into the popup on its later `load`
  event, so registering at that callback's time is not racy. Consequence for tests: an injected
  `popoutDriver` that actually opens a window MUST forward its options argument (including
  that callback) to `addPopoutGroup`, or the popped-out window silently stops following theme
  swaps.
- `DockviewEngine.#expandGroupDockOp`'s "new group" index computation assumes the dragged whole
  group is not already a member of the target zone — a same-zone whole-group reorder is a
  KNOWN, code-documented index-computation gap (an inline `TODO` beside that method),
  distinct from the real-pointer-drop-fidelity manual-QA gap above: that one is about missing
  e2e coverage for an otherwise-correct path, this one is a specific case the logic itself
  doesn't handle correctly yet.
- Popped-out windows never survive a page reload AS WINDOWS — `#rehydratePoppedOut` floats
  every live window's panels at construction (a page load has no user gesture to reopen a
  popup with) — but the ARRANGEMENT does: each window's entry is retained
  `PopoutWindowLayout.dormant`, and the `panels.popoutRestoredFloating` notice's action runs
  `restorePopouts`, the gesture-gated reopen that revives the record under its original key.
  A late-registering panel whose persisted location was popped-out gets the same treatment
  from `placeFromPersistedLocation`'s popped-out branch: floated at the cascade rect, with
  the window's dormant record restored from `source` (repairing what the boot-trickle prune
  dropped — without it the next persist would erase the saved grouping/rect for good; a
  same-keyed LIVE entry is never touched, since the user already re-opened that window this
  session).
- `jsdom` cannot exercise the real `window.open`/`addStyles`/`onDidRemovePopoutGroup` DOM path —
  unit tests drive the translation logic via the injected `popoutDriver` and fire dockview's
  real event emitters directly (e.g. `api.component._onDidRemovePopoutGroup.fire(...)`,
  verified against the vendored source) rather than simulating a real popup; the actual
  cross-window re-parent + stylesheet clone is dockview's own machinery plus a manual-QA item,
  same class as the real-pointer-drag gap above.
- **The default stub `popoutDriver` (`() => Promise.resolve(true)`) never actually moves the
  panel to a new group** — after a "successful" stub pop-out, `api.getPanel(id)?.group.id` still
  resolves to the panel's ORIGINAL, already-`#groupWillDropSubs`-tracked group, not a genuinely
  distinct popout group. A test targeting `#popoutGroupSubs`'s OWN wiring (not the
  zone-managed one) needs a driver that behaves like real `addPopoutGroup` and actually relocates
  the panel — `dockview.test`'s `popOutToRealGroup` helper does this via `api.addGroup` +
  `api.removePanel`, then a fresh `addPanel` into that new group, synchronously inside the driver.
- jsdom never runs real layout, so the overlay element's `getBoundingClientRect` (the
  outer-frame box `#handleFloatingLayoutChange` reads via `#floatingOverlayRect`) always
  reads all-zero unless a test stubs it — `dockview.test`'s live floating re-drag/resize sync tests assign a replacement
  `getBoundingClientRect` directly onto the floating window's overlay element, then fire
  `(api as any).component._bufferOnDidLayoutChange.fire()` and `await Promise.resolve()` twice
  (the `AsapEvent` microtask hop) rather than simulating a real resize-handle/title-bar drag.
- Floating-window keyboard move/resize lives in `DockviewEngine.#handleFloatingKeydown`
  (wired per floating dialog by `#wireFloatingA11y`): plain arrows MOVE the window by
  `FLOATING_KEY_STEP` (8px; `FLOATING_KEY_STEP_LARGE`, 32px, with Shift), Ctrl+arrows RESIZE
  it from the bottom/right edges with the same steps, floored at `FLOATING_MIN_SIZE` (100px —
  a zero/negative size would fail `isRect`'s non-negativity guard on the next persist, and a
  tiny window is unreachable UI besides). Every accepted keystroke emits ONE
  `LayoutOp.resizeFloating` through the same op channel a drag uses (auto-repeat included),
  and the op's round trip back through `apply()` is what actually moves the widget — the
  engine never mutates it directly. The handler only acts when the event TARGET is the
  dialog wrapper itself: a keydown bubbled from an input inside the dialog belongs to that
  control, not to window movement. Pointer resize hit targets are CSS, not dockview's
  defaults: `panels.scss` enlarges dockview's transparent `.dv-resize-handle-*` elements to a
  24px floor (44px under a coarse-pointer media query), centered on the same edge so the
  visible border is untouched — re-verify the handle class names against dockview-core's
  stylesheet on any version bump.
- **A new floating window is laid out at its real box before the first paint.** Dockview sizes a floating window's nested gridview from a resize observer (after paint), so content would paint once at a placeholder width and then jump. `DockviewEngine.#layoutFloatingContent` measures the gridview's element and calls its `layout` synchronously after `addPanel` in `apply()`'s floating loop (`FloatingWindowEntry` carries the gridview slice: a coupling to the vendored dockview-core internals, re-verify on a version bump). A floating dialog and the restored invoker are focused with `preventScroll: true`, so focus never scrolls the page.
- **The dock sash is a plain div that cannot take focus.** Dockview's sash has no tabindex, role or key handler, so there is no focus highlight to style. `panels.scss` gives a side-by-side (`dv-horizontal`) sash a centred grip and an accent on hover and active; on a coarse pointer only a stage-tagged sash grows to the 44px touch floor, and only toward the stage (next bullet). A sash between two groups stacked in one column ends its coarse-pointer area at the line, so the whole reach goes up into the group above and never covers the lower group's tab strip. The drawer sash (`sc-drawer-sash`) is 34px with a mouse and 44px on a coarse pointer, all of the extra reach up into the stage, with a centred grip. `dockSash.test.ts` pins the rule text because jsdom has no layout.
- **A sash beside the stage widens its touch area only toward the stage.** `DockviewEngine.#markStageSashes` (run after every `apply()` and layout change, because dockview recreates sash elements) tags each side-by-side sash that borders the stage with `data-sc-stage-side`: `"end"` when the stage lies after the sash, `"start"` when it lies before. The stage group draws no tab strip, so the stylesheet extends the coarse-pointer area only that way; an area on the dock side would cover the first tab and the header buttons. The walk up from the stage stops at the first ancestor split that is vertical and stacks the stage's subtree with another view (the bottom drawer): a sash outside it spans the drawer's rows too and keeps dockview's own area.
- **Dock chrome is touch-sized and ringed.** On a coarse pointer `panels.scss` sets `--dv-tabs-and-actions-container-height` to `--input-height-coarse`, so the tab strip and every group header are 44px tall. `.dv-tab:focus-visible` and the header button classes (`.sc-group-collapse-btn`, `.sc-group-menu-btn`, `.sc-group-close-btn`) carry the focus ring.
- **Floating windows move by dockview's tab-bar drag handle** (`floatingGroupDragHandle: "tabbar"` in `DockviewEngine.init`): the empty space of the tab row moves a window, so there is no `.dv-floating-titlebar` and `Overlay.headerHeight` is 0. A walk or e2e test that drags a floating window grabs `.dv-void-container` (the tab row's empty area), never a title bar.
- **Dockview's root is laid out to the host size before a floating group is created** (`api.layout` with the measured host size in the floating loop of `DockviewEngine.apply`): the root holds a placeholder size until its resize observer first fires, and `Overlay` clamps a new window's box to that root, which pins a saved rect to the origin. The zone-group creation path does the same before it opens a group at its px size, and only on creation, because laying out on every reconcile resets a dragged sash.
- **Pop-out windows mirror reduced motion:** `DockviewEngine`'s `mirrorReducedMotion` toggles `data-reduced-motion` on each pop-out document's root now and on every `performanceController` change. The global stylesheet gates all motion on that attribute, so a pop-out without it would animate regardless of the setting.
- **Every `PanelHost` slot sits in a `.panel-slot-home` wrapper that no host moves.** The registration list inserts a late registration's home before the next home, so a home left in staging keeps its place; the slot inside is what `CompactSwitcher` or an engine adopts. `CompactSwitcher`'s root takes no pointer events while no view is open (the stage canvas behind it keeps them) and gets an opaque `--surface-base` background with `.open`; its tab bar always takes pointer events.
- **Panel padding belongs to the host:** `.panel-slot` (the slot every panel mounts into, docked, floating or in `CompactSwitcher`'s `.active-view`) carries `padding: var(--panel-padding)` and is the scroll container, so a panel root sets no outer padding; it also carries `use:scrollFade`, so a panel's own scroller is a second, inner one only when the panel draws it (a panel that must keep a pinned region fills its slot with `min-height: 0` and scrolls an inner body). The stage content mounts in the `STAGE_ID` well, not a `.panel-slot`, so it is unpadded.
- **The default right dock gives its main group two thirds.** `placeNewRegistrations(l, regs, persistedSource, viewport)` gives the right zone's main group `MAIN_GROUP_SHARE` (2/3) of the zone's height at any landscape viewport, through `giveMainGroupShare`. It applies after a pass that placed registrations, only with no `persistedSource` and only while the zone's groups still hold the equal split a group insert leaves, so a resized group keeps its size; the other groups split the remainder equally. `defaultLayout` is `placeNewRegistrations` on the empty tree, and `PanelsController.syncRegistrations` passes `PanelsControllerDeps.viewport`, so late registrations get the share too. With no viewport the groups keep their even default. The share is sized so Options (one third of the 696px zone at 1366x768, 232px) still holds the place tool's options.
- **New dockview groups take the tree's fractions.** Dockview splits a group added below another evenly and a live group resize only flows from the layout to the tree, so a fraction already in the tree (the default main-group share, a saved layout) reaches the screen through `DockviewEngine.#applyGroupFractions`. `apply`'s zone loop calls it only when that pass created a group in the zone (a dragged sash is never reset); the stack's extent is the host height for a side zone and `clampZoneSize`'s px for the bottom zone, and the last group takes the remainder.
