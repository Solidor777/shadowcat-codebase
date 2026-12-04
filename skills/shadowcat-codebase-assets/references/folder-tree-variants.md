# Asset browser folder tree

Read before touching `FolderTree` or the browser's layout switch.

- `FolderTree` takes the `variant` prop (`"tree"` or `"dropdown"`). The tree variant draws the nested folder tree (vertical, with drop targets for asset tiles and OS files); The dropdown variant draws one `Select` listing all assets and every folder, for a layout with no room for the tree.
- `AssetBrowser` renders the `folders` snippet with one variant at a time. Only the `tree` instance is bound (`bind:this`), because it alone has drop targets; a second bound instance would be ambiguous.
- `mutable={false}` (pick mode) hides create, move and delete affordances in both variants. `assetDropHover` is owned by the grid and highlights the row an in-progress tile drag would land on.
