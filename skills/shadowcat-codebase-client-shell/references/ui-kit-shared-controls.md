# ui-kit shared controls and preference helpers

Read before adding a settings page, a toolbar, a roving-focus group, a disabled-reason tooltip, or a per-device display preference.

- **`SettingsSection`** draws one `SettingsCategorySection` (heading, optional description, body). Inside a `SettingsLayout` it filters by the search query; a section whose heading or description matches stays whole, so a manager section with no `SettingsRow` is not hidden. Outside a layout it never filters.
- **`AppContext.tours`** is a `ToursFeed`.
- **`OverflowBar`** takes `OverflowBarItem`s (`id`, `icon`, `label`, `onclick`, `pressed`, `disabled`, `reason`, `attrs`) and moves items that do not fit into a More menu via `overflowLayout`. `attrs` (a `data-testid`, a tour anchor) travels with the item into the menu button.
- **`createArrowGroup`** is the roving-tabindex helper: one Tab stop, arrow keys along `orientation`, Home/End to the first/last enabled item, `wrap` default true, Alt/Ctrl/Meta keys left alone. `attach` watches the container for added, removed and enabled/disabled items. Menus keep `createMenuKeyboard`.
- **`ContextMenuItem.reason`**: a disabled entry carries a reason, shown through `disabledReason`'s `createBubble` (above or below its anchor). Disable WITH a reason whenever the server would refuse the action.
- **`KeybindingOptions.when`** (`(event) => boolean`) gates a binding on the event; with it, a binding yields Enter to a focused control (Cancel, Detect, a step button, a tab, a menu item) instead of consuming it.
- **`StoredPreference<T>`** (`storedPreference.svelte.ts`) is the one per-device display preference: reactive `$state`, persisted to the browser's local storage through a `PreferenceCodec` (`choiceCodec`, `flagCodec`), a rejected or unreadable stored string keeps the fallback. A new preference extends it (`EmoteOverTokenPreference` does) rather than restating storage code. `LAYOUT_CHOICES` / `LayoutChoice` (`"auto" | "vertical" | "horizontal"`) is the single layout choice type every per-device layout preference shares.
- **`pickDropdown` / `pickOption` / `readOptions`** (`__fixtures__/selectFixture`) are the test helpers for driving a `Select`; use them rather than clicking its internals.
