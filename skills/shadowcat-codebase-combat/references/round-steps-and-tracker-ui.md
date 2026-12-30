# Combat — round steps, history bounds and the tracker UI

Read before editing `combat::transition`'s round steps, `combat::history`'s retention, or `@shadowcat/module-combat-tracker`.

## Intents

- `combat::handle_combat_intent` dispatches **twelve** `ClientMsg::Combat*` variants: `CombatStart`, `CombatPause`, `CombatEnd`, `CombatAdvance`, `CombatRewind`, `CombatAdvanceRound`, `CombatRewindRound`, `CombatRoll`, `CombatResource`, `CombatSort`, `CombatSetTurn`, `CombatSetOrder`. `run_intent` and `ws::conn`'s routing match both name all twelve; adding another means editing both (and the request-id match the session pause reads).
- `CombatStart`, `CombatPause`, `CombatEnd`, `CombatRewind`, `CombatAdvanceRound`, `CombatRewindRound` and `CombatSort` are GM-only in `combat::authorize` (its catch-all arm, which consults no combatant). The two round intents never take the `TurnControl::OwnerMayEnd` owner path: an owner may end their own turn, never skip or rewind a round. A refused command commits nothing and writes no history.
- `transition::advance_round_with_trigger_plan` walks to the first turn of the next round and writes one history record per turn crossed, in ONE command. After a turn picked by hand only the entries with no turn record this round get their turn (`owed_turns`), those behind the current one included. `CombatAdvanceRound` is one of the three intents (with `CombatStart` and `CombatAdvance`) that return crossed boundaries for `Room::commit_combat_and_fire`.

## Rewind by round

- `transition::rewind_round` restores the first turn of the current round, or of the previous round when the clock already sits on a first turn, through `rewind_to_cursor` (the body `rewind` shares).
- A round's first turn is the first record of the unbroken run of same-round records that `auto_resolves` does not skip. `auto_resolves` is the ONE rule `settle_turn` walks forward by and `round_first_turn` reads records by, so a step back never stops on an entry a step forward skips. Keep both on it.
- Every `TurnRecord` carries `round_start` (set by `history::bounded_push`: true when the record before it is of another round or absent; serde default `false`). A run that starts at record 0 counts as complete when that record has `round_start`, or while `CombatHistoryEngine::dropped == 0`; otherwise `RewindUnreachable`, never a mid-round landing. So after drops "Previous round" reaches the oldest kept round and is refused only when that round's start was dropped; stored records without the mark keep the `dropped` rule. `Unrewindable` on the first turn of round 1 or with no history.

## History retention

- `bounded_push` applies two bounds (`MAX_TURN_HISTORY` count, `evict_to_fit` serialized bytes against `HISTORY_BYTE_BUDGET`, 90% of the system-size cap) and adds every evicted record to `CombatHistoryEngine::dropped` (`u32`, saturating).
- `HISTORY_ENVELOPE_BYTES` is 55: `{"records":[` + `],"cursor":` + ten digits + `,"dropped":` + ten digits + `}`. It is an over-estimate on purpose. Adding a field to `CombatHistoryEngine` means recounting it (a `TurnRecord` field is sized per record by `evict_to_fit`), or an evicted result can still breach the cap.
- The test-only builder `buildCombatHistoryDoc` (`@shadowcat/core/test`) mirrors `dropped` (default 0); a test fixture that omits it fails the shape check.

## Start, Delete

- `transition::start` also **resumes**: a combat that already has a turn gets only `active = true` (no re-snapshot, no recovery). The tracker's middle slot therefore offers Start for any combat that is not the scene's active one.
- The tracker's Delete encounter runs `ctx.combat.end` (`combat_end`) for a combat with a turn, so combat-end effects expire before the delete, and `deleteCombat` outright for one with none.

## Tracker UI (`@shadowcat/module-combat-tracker`)

- `CombatHeader` (two rows; a panel without room for two real list rows moves the secondary actions into a "More actions" menu, and one without room even for that scrolls as a single column, see the client-shell skill's ui-module-packages reference) and `CombatBottomBar` (five slots; a player sees only end-my-turn in the Next turn slot). Tracker configuration calls `ctx.settingsNav.open("game-settings:panel", "combat")` then `ctx.panels.open(...)`.
- `IconButton` is 44px on touch with the `longPressLabel` action. `npcRollTargets` treats a combatant with `owner === null` as an NPC.
- `combatMenuItems` (`combatMenu.ts`) builds one entry list for right-click, long press and the `RowMenuButton`: GM gets Update, Clear initiative, Re-roll, Group (only while the combat holds a group; it opens the row's group picker), Remove; an owner gets Update and Re-roll; others none (no menu button). Remove on the current turn is disabled WITH a `ContextMenuItem.reason`, because the server refuses it. A row drag and a long press share the row: the menu trigger's `canOpen` is false while a drag is active.
- `CombatApi.clearInitiative(combatId, ids)` is one `buildUpdate` per combatant, one dispatch. Initiative may be typed into the row's box; steppers stay.

## Set turn, set order, and order after a rewind

- `CombatSetTurn` (`set_turn_with_trigger_plan`) and `CombatSetOrder` (`set_order`: every id of
  the present order exactly once, the turn stays) are called by tools and by the client
  (`CombatApi.setTurn`; `CombatSetOrder` has no client control). The GM's row menu offers "Set turn",
  greyed with its reason while the turn cannot be given (not running, already their turn), never on
  an event row; the round does not change. Errors: `EventTurn`, `BadOrder`,
  `NotInCombat`.
- History records hold no present order. `order_after` sorts (`rebuild_order`) when initiative or
  tiebreak differ, else keeps the present order (`keep_order`) and puts a brought-back combatant
  where history places it. A replay needs the recorded turn to follow the current one, or to have been
  picked by hand in the order that still stands (`TurnRecord::picked_in`); rewind and
  replay skip creatures that are gone.
