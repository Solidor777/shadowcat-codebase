---
name: shadowcat-codebase-dice-3d
description: "Use when touching Shadowcat's 3D dice overlay: the `STAGE_OVERLAY_CONTRACT` surface `Stage.svelte` renders, the `DiceOverlay`/`DiceEngine` tumble (lazy-imported three + @dimforge/rapier3d-compat, fixed-substep physics, settle-then-freeze), the `remapFaces` label remap that makes the up face always show the server's `DieRecord.value`, the `shapeGeometry` per-shape convex construction, `shapeFor`/`realFaceCountOf` shape resolution, the `mulberry32`/`seedFromRollId` deterministic throw, the document-store trigger (`seedFromSnapshot`/`scanForPlays`/`enqueueRoll`/`dequeueRoll`, `MAX_CONCURRENT_ROLLS`/`MAX_DICE_PER_ROLL`), the `Dice3DBridge` late-binding seam (`AppContext.dice3d`), or the server-side `DieRecord.kind` face-space field it consumes. Covers src/modules/dice-3d/ and src/client/ui-kit/src/dice3dInteraction.ts. Invoke shadowcat-codebase-core first; for the dice engine itself invoke shadowcat-codebase-dice, for the roll wire shapes shadowcat-codebase-chat."
---

# Shadowcat — 3D Dice Overlay

Orientation for the client-side 3D tumble: a roll lands across the stage in 3D and settles
showing exactly the result the server rolled, on every recipient's screen — presentation
only, costing nothing on a device that turns it off.

## Purpose

The server authors every roll outcome; this subsystem renders it. A transparent WebGL
canvas contributed into `STAGE_OVERLAY_CONTRACT` (`shadowcat.stage-overlay`, multi — the
contract this subsystem owns, rendered by `Stage.svelte` as absolutely-positioned children
over the render canvas) tumbles physics dice whose face labels are remapped after settle so
the up face always carries the server's authoritative value. The `three` renderer and the
`@dimforge/rapier3d-compat` physics world are lazy-imported on the first roll, so a device
with 3D dice off never downloads or initializes either.

## Key files & seams

- `src/modules/dice-3d/` — the `@shadowcat/module-dice-3d` package (one contribution:
  `DiceOverlay` into `STAGE_OVERLAY_CONTRACT`).
- `DiceOverlay` (`DiceOverlay.svelte`) — the overlay host: subscribes to the document store
  directly (no dependency on the chat card), manages the tumble queue, owns the engine's
  lazy construct / 60-second-idle dispose lifecycle, resolves theme tokens to css colors
  for the label textures, and exposes the live state as the `data-dice3d-state` /
  `data-dice3d-values` host attributes (the browser-suite observability seam).
- `DiceEngine` (`DiceEngine.ts`) — the ONLY three/rapier-touching class: `init` lazy-imports
  both libraries, `throwDice` spawns one convex-hull rigid body per die with velocities
  seeded from the roll id, steps the world at a fixed substep, detects settle
  (velocity-epsilon hold plus a hard timeout), freezes the bodies, swaps each physical
  face's label texture to the `remapFaces` result, and resolves. `dispose` releases the
  WebGL context and the physics world.
- `geometry.ts` — `shapeGeometry`: ONE analytic construction per standard shape (d4/d6/d8/
  d10/d12/d20) producing the vertex cloud AND its oriented physical faces; the visual
  mesh's triangle soup (one geometry group per face), the collider's convex-hull point
  cloud, and the up-face normal table all derive from it and can never drift apart. The
  Platonic solids group their vertex clouds onto their dual solids' vertex directions; the
  d10 (a pentagonal trapezohedron, not Platonic) lists its ten kite faces explicitly.
- `shapes.ts` — `shapeFor`/`realFaceCountOf`: every `DieKind` resolves to a standard shape
  (the smallest whose face count covers the kind's, unused faces blank; an over-large kind
  renders as a d20 whose every face carries the final value — `ResolvedShape.sameLabel`).
- `remapFaces.ts` — the pure cyclic label shift: `remapFaces(upFaceIndex, faceCount,
  targetIndex)` is a bijection placing `targetIndex` on the settled up face.
- `rng.ts` — `seedFromRollId`/`mulberry32`: the throw is deterministic per roll id, so
  every recipient sees the same tumble (the server's authority is over the VALUE, not the
  animation).
- `trigger.ts` — the store-subscription trigger: `seedFromSnapshot` seeds the seen-set from
  the cold-start snapshot, `scanForPlays` returns new/recalculated rolls exactly once,
  `createRollQueue`/`enqueueRoll`/`dequeueRoll` cap concurrent tumbles at
  `MAX_CONCURRENT_ROLLS` and per-roll dice at `MAX_DICE_PER_ROLL` (the remainder is a "+N"
  badge on the chat card path — the card is the source of truth, the overlay a courtesy).
- `DiceEngine.setAppearance(look: DiceLook)` — the look (`color`, `labelColor`, `material`: plastic, metal or glass)
  that dice thrown from then on take; dice already on the table keep theirs. `DiceOverlay` pushes
  `resolveDeviceColors()` (the device's `settings.ts` values over theme tokens) into it, and the settings-panel section
  `DiceAppearance.svelte` edits them (`cssColor.ts`'s `cssColorToHex`). `dieColors.ts` derives text colours, so the user
  never picks one for contrast: `readableNumberColor` (the WCAG contrast ratio, `contrastRatio`, picks black or white) and `highlightColorFor`
  (the lit face's fill).
- **The lit result face.** A die other than a d4 shows its rolled face filled in the highlight colour with the number in
  `readableNumberColor` of that fill; a d4 (read at a corner) lights each face meeting the rolled corner with the number
  on a highlight disc. `litMaterial` renders it: the texture is the only light (emissive at full strength, opaque,
  taking nothing from scene lights or the reflection map), so contrast holds on every material and tilt.
- `restPose.ts` (rest-pose maths: `lowestFace`, `FLAT_TOLERANCE_RAD`; a die that ends leaning is blended flat over the
  last `SETTLE_BLEND_FRAMES`), `labelLayout.ts` (`fitLabel`, `LABEL_TEXTURE_SIZE`: sizes each label to its face polygon),
  `underline.ts` (`needsUnderline`: underlines a 6/9-style label only when the die also has its turned reading).
- **Camera.** The camera looks straight down from `BASE_CAMERA_HEIGHT` (17.2) times `cameraDistanceScale(heightPx)` with
  `CAMERA_FOV` 50 degrees; the scale is 1 until an overlay is tall enough that a die would pass `MAX_DIE_SCREEN_PX`
  (100 CSS px), then pulls back. `setReservedTop(px)` keeps dice below the stage's own controls (and the banner); it
  takes effect on the next throw or `resize`.
- **Result banner.** `bannerFor` (`banner.ts`) builds `BannerData` from the roll's `RollOutcome`: `total` is
  `successes ?? total`, `target` is `outcome.target ?? null`, `verdict` comes from `outcome.pass` (`null` when
  there is no target). `ResultBanner.svelte` draws it (an emblem shows only when `target` is set; it is `aria-hidden`
  because the chat card already announces the result), `bannerHeightPx` sizes it, and `DiceOverlay` adds its height to
  `setReservedTop`. It leaves with the roll's dice.
- `settings.ts` / `performanceSeam.ts` / `audioSeam.ts` — the per-device appearance override
  (`readDice3DSettings`/`writeDice3DSettings`, localStorage) and two seam functions
  (`dice3dEnabled`/`reducedMotionPreferred`/`antialiasPreferred`, `playThrowSound`) reading the
  real merged `AppContext.performance`/`AppContext.audio`. **Each
  takes its `AppContext` slice as an explicit parameter** (`Pick<AppContext, "performance">` /
  `Pick<AppContext, "audio">`) rather than calling `getAppContext()` internally — Svelte 5's
  `getContext()` (which `getAppContext()` wraps) is only valid during a component's SYNCHRONOUS
  initialization, and every real call site fires from inside a post-mount `$effect`/document-
  store-subscription callback (`DiceOverlay.svelte`'s `handlePlay`/`playQueued`/`ensureEngine`),
  where Svelte's own runtime throws a lifecycle error if `getContext()` is called there. `DiceOverlay.svelte`
  resolves `const ctx = getAppContext()` exactly ONCE at its own top level (synchronous, inside
  component init) and threads that single `ctx` to every seam call. **Any future seam function
  meant to be called from an async/deferred callback anywhere in this codebase needs the same
  shape — resolve `AppContext` synchronously at the call site's owning component's top level,
  thread it down, never call `getAppContext()` lazily from inside a callback.**
- `Dice3DBridge` (`src/client/ui-kit/src/dice3dInteraction.ts`) — the late-binding
  `SceneInteractionBridge`-pattern seam exposed as `AppContext.dice3d`
  (`Dice3DInteraction` = `Dice3DHost` + `attach`): a system module that rolls outside chat
  calls `roll(outcome, rollId)`/`clear()` unconditionally; every call no-ops before the
  overlay attaches.
- `DieRecord.kind` (server: `dice::outcome::DieRecord`; client mirror: `chat-docs.ts`) —
  the every-recipient face-space fact this subsystem reads to pick each die's physical
  shape; absent on a roll stored before the field existed, which renders no 3D dice
  (fail closed). See `shadowcat-codebase-dice`.

## Hard invariants

- **The server's `DieRecord.value` always wins.** The remap is cosmetic — a bijective
  relabeling of the physical faces after the physics settles — never a reroll and never a
  second source of randomness. The remap target derives from the record's FINAL
  `DieRecord.value`, never `DieRecord.natural` (a reroll/explode leaves `natural` at the
  pre-reroll draw). Only the texture swaps after settle; no motion after the last frame
  moves (the settled body is frozen).
- **The cold-start snapshot IS history.** `seedFromSnapshot` runs once, before the first
  `scanForPlays`; a roll already in the store at mount never plays. A roll plays exactly
  once, and a recalculated `roll_embed` re-plays only under a HIGHER `recalc_history`
  length — the seen-set keys on (roll id, recalc count), and `scanForPlays` marks a play
  seen even when the overlay is disabled at the call site, so re-enabling never replays
  history.
- **A roll with no `outcome` never tumbles and is never marked seen.** A blind roll the server
  withheld from this reader arrives with its `roll_embed`/`table_draw` outcome absent; the trigger's
  `rollsIn` skips it in `seedFromSnapshot` and `scanForPlays` alike, so the roll plays if its
  outcome later arrives (for instance a reveal) rather than being consumed as history.
- **`MAX_CONCURRENT_ROLLS` / `MAX_DICE_PER_ROLL` are hard caps** — at most three rolls
  tumble at once (the rest queue), and a roll past thirty dice renders thirty plus a "+N"
  badge.
- **Every `DieKind` renders.** `shapeFor` has no failure mode: small kinds pad a larger
  standard shape with blank faces; an over-large kind becomes the d20 value chip
  (`ResolvedShape.sameLabel`), so no face can ever show a wrong label.
- **One geometry construction per shape.** The visual mesh, the physics collider, and the
  up-face normal table all read `shapeGeometry`'s output; nothing re-derives a shape's
  vertices or face normals from a second source.

## Gotchas

- **`three`/`@dimforge/rapier3d-compat` must stay lazy-imported** — the only references are
  `DiceEngine`'s dynamic import calls (plus type-only imports, which erase at build).
  A static import anywhere in the module's graph drags both chunks into the eagerly-loaded
  bundle for every device, including ones with 3D dice off.
- **The d10's constants are load-bearing geometry, not proportions to taste.** Its kite
  faces are planar only when apex/ring-height equals `(2+φ)/(2−φ)` (φ the golden ratio),
  and each kite is {apex, two adjacent near-ring vertices, one far-ring vertex} — the
  alternative decomposition cannot be planar for equal-radius rings. `geometry.test.ts`
  pins planarity, containment, face counts, and outward unit normals for every shape in a
  node environment; do not "round" the constants.
- **Unit tests mock both native-touching libraries** — `vi.mock("three")` and
  `vi.mock("@dimforge/rapier3d-compat")` in `DiceEngine.test.ts`, `vi.mock("./DiceEngine")`
  in `DiceOverlay.test.ts`; the package's `vitest.setup.ts` stubs the canvas 2D context to
  `null` (the stage module's precedent), which `DiceEngine`'s label-texture builder guards
  on. Real pixel/physics behavior is browser-suite territory, never jsdom.
- **The overlay never covers the stage.** The host, canvas and the keyboard dismiss button are all
  `pointer-events: none`; no element sits over the stage to hit-test. `trackPointerDown` (a window
  capture-phase listener) decides each press: while dice show, a primary press (button 0: left
  mouse, touch, pen tip) on the stage canvas of the overlay's own `.stage-host`, with no earlier
  primary pointer still down, is taken by a one-shot capture listener it adds to `.stage-host`.
  That listener clears the dice, stops default action and propagation, and `swallowTakenClick`
  drops the click release still synthesizes. Taking it at the stage host, not the window, keeps
  every window and document capture listener (an open panel menu's outside-press closer) seeing the
  press; only the stage canvas and later bubble listeners miss it. A right or middle press, and its
  contextmenu, are never touched and reach the stage's own handlers unchanged. A primary pointer
  that went down and was not taken (`earlyPointerIds`; cleared on pointerup, pointercancel and
  window blur) means a gesture began before the dice appeared, so no press is taken until it ends.
  Right/middle presses are never recorded there, since a native context menu can swallow their
  pointerup.
- **Pixel ratio and camera distance.** `DiceEngineOpts.pixelRatio` is optional (the engine uses 1 when omitted); `DiceOverlay` sets it to the device pixel ratio capped at 2, times the performance budget's render scale. That value is `dicePixelRatio`, and the render scale comes from `renderScalePreferred`, which takes the resolved `AppContext`. `cameraDistanceScale`(height) pulls the camera back (a multiplier of at least 1) once the overlay is tall enough that a die would pass `MAX_DIE_SCREEN_PX` (100 CSS px). `DiceEngine.resize` applies that distance, and `ensureEngine` calls it once after `init` because the overlay's ResizeObserver fires before the engine exists and again only on a size change.
- **A `table_draw` tumbles too** — its `TableDrawSegment.outcome` carries the same
  `DieRecord` shape as a `roll_embed`, and nested draws recurse; a table draw is not
  recalculable, so it keys at recalc count 0.

- **`DiceEngine.init` is built once and shared.** It memoizes the one in-flight construction, so concurrent callers (overlapping rolls, `throwDice`) await the same promise; constructing twice would split dice across two physics worlds and leave dice `clearDice` cannot free. A `dispose` racing the import makes the construction a no-op.

- **The settings have one reactive reader and one transfer**: `readDice3DSettings`, and
  `dice3dTransfer` for the settings file and tab tools. `scanForPlays` takes the server time: a
  message new to the page and older than `NEW_MESSAGE_MS` plays nothing; a recalculation or a
  reveal on a message the page already holds still plays.

## Pointers

- User-facing module page: `docs/site/modules/dice-3d.md`.
- Dependency/licensing rationale: `docs/design/ARCHITECTURE.md` §3 (the three/rapier rows).
- Generated API: `/api/ts/modules/_shadowcat_module-dice-3d.html`. Produce with
  `pnpm build:all`.
- Relationships: `graphify query "3D dice stage overlay tumble settle remap"`.
