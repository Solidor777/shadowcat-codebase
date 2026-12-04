# Tab strip fit and named layouts

Read before touching `engine/tabStrip` or the controller's named-layout store.

- `TabStripFit` keeps one dockview group's `data-sc-tabs-icons` attribute in step with its tab strip: set while tab labels no longer fit, removed while they do. The room it measures is the header's width minus its action containers (`.dv-tabs-and-actions-container`), NEVER the strip's own width: the strip is content-sized and would shrink with the icons, so it could never report that labels fit again. When the icons alone do not fit, dockview's own tab overflow list shows the rest. Widths are re-read when the header resizes and when tabs, actions or their text change.
- Each tab reports its two widths through a `TabSizer` (`fullWidth`, `iconWidth`) registered in `tabSizers`, keyed by the tab's content element (`PanelTabRenderer.element`).
- Named layouts: the controller reads and writes the account's saved layouts through `getNamedLayouts` / `setNamedLayouts` (a record of name to `encodeLayout` blob) and `listNamed` / `saveNamed` / `removeNamed`. `layouts.list` is reactive through a revision counter every change bumps. Applying a name replaces the live layout, drops panels not registered now (the pruning a stale per-world layout gets), floats any saved pop-out, runs through the reducer, and so persists as the world's last layout.
