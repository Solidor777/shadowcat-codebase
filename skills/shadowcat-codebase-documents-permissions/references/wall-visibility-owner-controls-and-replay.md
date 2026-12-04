# Wall visibility, owner token controls and replayed Creates

Read before touching `data::sqlite::wall_visibility`, `SceneEngine::walls_visible`, `OwnerTokenControls`, or `permission::filter_command`'s Create arm.

## Wall readability is a stored role floor, not an egress filter

- `SceneEngine::walls_visible` (`Option<bool>`, absent = off) never reaches an egress path. A wall carries `permissions.default` = `DocRole::None` (GM-only) while its scene does not show walls, and `DocRole::Observer` otherwise; the existing whole-document READ transition in `permission::filter_command` then delivers the wall's add and remove when the flag flips or a door field is set or cleared.
- `wall_default_role(walls_visible, is_door)` is the ONE statement of the mapping. A wall Create, a wall Move, a door edit and a scene-flag change all read it; never restate it.
- A **door** wall (`engine_has_door`: `engine.door` parses as `DoorState`, so a new state counts with no further edit; this is the one authoritative door test, and the client's `isDoorWall` is only its display mirror) stays `Observer` while walls are hidden, because a player opens a door by clicking the wall, which needs the wall document in the store.
- `align_wall_roles` runs ONLY inside `apply_intent`, in the same transaction as the write, so every create, move, update and flag change ends in the rule's state; a GM's direct edit of a wall's permissions is overwritten. `force_floor` rewrites the batch's own change to `/permissions/default` (or the `default` key of a whole `/permissions` value) rather than appending a second Update, because the validation pass checks each change's pre-image against the stored value.
- `realign_stored_walls` applies the same mapping to stored rows at startup and after a world import (`export_import`), so walls stored before the rule and walls arriving in a bundle end in the rule's state. A write path that bypasses `apply_intent` and these two must call it.
- Vision, lighting, movement and audibility read wall documents directly on the server and ignore the flag. Only the client's drawing and picking depend on it (see `shadowcat-codebase-scene-rendering`).

## Replayed Create re-checks the stored document

`filter_command`'s Create arm delivers iff READ at commit AND READ now on the logged image, and then also resolves READ on the **stored** document (`current`) when the stored row is the same generation (`created_seq_at_commit` absent or equal to the row's `created_seq`). A rewrite that wrote no command (startup realignment, an import) leaves the logged image stale; without this check a resync replay would hand a recipient a wall it may no longer read. A reused id of another generation is not this document and is not checked.

## Owner token controls

- `WorldSettingsEngine::owner_token_controls` (`OwnerTokenControls`: `vision`, `movement`, `disposition`, `effects`; each `Option<bool>`, absent = on). `owner_control_pointers` maps each switch to the token override pointers it guards (effects = `aura`, `sound`, `vfx`).
- `owner_control_refused` (Update path) and `owner_control_in_body_refused` (Create path) are **value-aware** like `gm_only_field_touched`: restating the current value is allowed; a whole-overrides replace is refused only when a switched-off field differs. A GM is never refused.
- It is enforced at BOTH ingress doors: `apply_intent` (via `world_owner_token_controls` read once per intent) and the template path's `update_authorized` in `ws::conn::merge_intents`. A client hiding the control is display only.
