# Client shell - buttons, motion, titles, panel padding and touch sizing

Part of shadowcat-codebase-client-shell. Read it before adding a button, a hover rule, an entrance animation, a panel root style, a heading or a touch-size rule.

## Buttons

- **A bare button is quiet.** The shell's global stylesheet gives it a raised fill, a `--text-muted` border and `--font-weight-label`. Variant classes mark intent: `.btn-primary` (the one main action of a view), `.btn-danger` (destructive, outlined), `.btn-danger-filled` (the confirm of a destructive dialog) and `.btn-ghost` (deliberately unboxed). `.btn-ghost` sets a transparent fill and border and no shadow, and may keep a local text color.
- **A module never sets a button's fill.** The fill comes from the bare rule or a variant class; a module-scoped `background` on a button hides the hover and press feedback and the contrast pairings the variants were checked against.
- **The generic hover and press rules sit inside `:where()` at specificity (0,0,1)**, so any class-level fill (a variant or a component's own class) wins and keeps its colors under the pointer. The variant hover and press rules are plain class selectors, and the press rules follow the hover block so a pressed button under a mouse shows the pressed fill. `.btn-danger-filled` has no hover or press rule by design.
- **`--ghost-hover-fill`** is the fill a ghost button takes on hover and press (default `--surface-overlay`). A container painted with `--surface-overlay` (a menu, a toast, an inactive dockview tab) sets `--ghost-hover-fill: var(--surface-base)` so ghost feedback shows. Current setters: `ContextMenu`, `NotificationHost`, `PanelMenu`, `LauncherMenu` and the `.sc-tab` rule in the panels stylesheet.
- **Selected state** is `aria-pressed="true"` or `aria-selected="true"` on a button: an accent border plus an inset bottom bar, in a `:where()` rule, with the hover fill pinned to the resting fill. A ghost button never shows the bar (`.btn-ghost` sets its own `border-color` and `box-shadow`, which outrank the (0,0,1) selected rule). A selectable tile (the asset browser's `AssetGrid` tile) is therefore a plain quiet button with `aria-pressed`, and draws its own overlay ring when the image fills the padding box. `CompactSwitcher`'s tab buttons use `aria-selected` and take the same shared look.

## Motion

- **`data-reduced-motion` on the root element** mirrors the in-app reduce-motion setting. The shell entry's `mirrorReducedMotion` writes it on the main document; each pop-out window's document gets the same attribute from `DockviewEngine`'s own `mirrorReducedMotion` (now and on every performance change), because the global stylesheet is gated on the attribute and a pop-out has its own root.
- **The motion layer is gated twice** (the `prefers-reduced-motion: no-preference` media query and `:root:not([data-reduced-motion])`): button transitions, the press nudge, and the `.sc-enter` / `.sc-enter-drop` entrance animations. Theme tokens are written inline on the root, so CSS cannot zero a `--motion-*` duration; a rule that consumes those tokens must sit inside the gate (`TourOverlay` and `NotificationHost` do).
- **The UX walk's screenshot helper waits** until every `.sc-enter` and `.sc-enter-drop` element has computed opacity 1 before capturing, since an element mid-entrance is translucent.

## Titles, panel padding and tokens

- **Title classes:** `.panel-title` (`--font-size-title`) and `.section-title` (`--font-size-section`) take the shared heading weight and tight leading and drop margins; bare headings keep browser margins, and h1 uses `--font-size-figure`.
- **The panel host insets every panel.** `.panel-slot` carries `padding: var(--panel-padding)`, so a panel's root sets no outer padding. The stage well is not a `.panel-slot` (it is the `STAGE_ID` well), so it stays edge to edge. Details in shadowcat-codebase-panels.
- **Tokens in `THEME_TOKEN_NAMES`** beyond the colors: the type scale (`--font-size-label`, `-section`, `-title`, `-icon`, `-figure`), `--line-height-body` / `-tight`, `--font-weight-label` / `-heading`, the motion set (`--motion-in`, `-out`, `-press`, `-panel`, `-ease`), the spacing rhythm (`--gap-group`, `--gap-row`, `--gap-section`) and `--panel-padding`. `--ghost-hover-fill` is NOT a theme token: it is an optional per-container override with a fallback.
- **`slate-light`'s `success` is `#146b4c`**, darker than the dark themes' value, so success text reaches 4.5:1 on `surface-base` and `surface-raised`. The theme test "success and danger text stay readable on the chat card's surfaces in every built-in theme" runs `wcagContrast` over every built-in theme and both surfaces; a new theme or a changed `success` value must pass it.

## Touch sizing

- A bare button, text field and select get `min-height: var(--input-height-coarse)` (44px) under `@media (pointer: coarse)` at (0,0,1), so a component's own min-height wins.
- **A scoped min-height under 44px sits in `@media (pointer: fine)`, or the component adds its own coarse override** (`ToolRail`'s controls follow this).
- **The status bar row grows on a coarse pointer:** `Layout`'s grid rows use `max(var(--statusbar-height), var(--input-height-coarse))` in both the expanded and the compact grid. The tour offer and hint offset themselves by the same expression.
