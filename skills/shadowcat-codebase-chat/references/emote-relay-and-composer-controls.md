# Emote relay and composer controls

Read before touching `ClientMsg::Emote`/`ServerMsg::Emote`, the composer's controls group, or the composer's per-device preferences.

- `ClientMsg::Emote { token, emote }` is a transient, out-of-band relay: 1..=16 bytes (1-4 emoji graphemes), the token must be effectively owned by the sender, per-user rate budget separate from ping and messages. `ServerMsg::Emote` echoes to the sender too. It is not a stored document and never enters the resync buffer. The server-authored region overlay is a separate frame with its own bound (see `shadowcat-codebase-realtime-sync`).
- `EmoteOverTokenPreference` (extends ui-kit's `StoredPreference`, key `EMOTE_OVER_TOKEN_STORAGE_KEY`, default on) decides whether sending an emoji-only message also emits the emote over the sender's token. A per-device display preference, not a world policy.
- The composer's layout is a `LayoutChoice` (`LAYOUT_CHOICES`: auto, vertical, horizontal) chosen from a `Popover` menu (`chooseLayout`). Its controls form ONE `createArrowGroup` (a single Tab stop, arrows move) over the `button, select` elements of the host, excluding the primary send button and anything inside the layout menu, emoji grid or a `Select` list. A control added to the composer must fall inside that selector or it is skipped by arrow keys.
- `EXPLICIT_ROLL_AUDIENCE_COMMANDS` and `withRollMode` in the composer decide when the roll-mode picker rewrites a roll command; a command that names its own audience is left alone.
