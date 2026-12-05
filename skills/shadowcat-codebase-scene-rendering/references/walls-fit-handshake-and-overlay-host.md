# Walls drawing, camera fit handshake, overlay host and grid preview

Read before touching the render engine's first-fit logic, wall drawing or picking, the stage overlay host, or the grid-setup draft.

## Wall drawing and picking follow `sceneShowsWalls`

- `sceneShowsWalls(engine)` (`@shadowcat/core`) is the ONE definition of "this scene draws its walls unaided": `wallsVisible === true`. The render engine's wall layer and the select tool's wall pick both read it. While it is `false`, a plain wall is drawn only for the wall tool and is not hit-testable by the select tool.
- `isDoorWall(engine)` (`door != null`) keeps a door drawn and pickable while walls are hidden, so a player can still open and close it. It is the display mirror of the server's door test, which is the authority (`engine_has_door`, see `shadowcat-codebase-documents-permissions`, wall visibility); the two differ on a `door` value that is no `DoorState`, so keep the door states they accept the same.
- `SceneTool.revealsWalls` (set only by the GM-only wall tool) makes the render engine's `wallsShown` draw every wall while that tool is active, whatever `sceneShowsWalls` says; the wall layer reconciles on the tool change. A new tool that needs the walls drawn sets it instead of editing the scene flag.
- `WALL_COLOR` is exported once from the render layer's wall view and imported by scene-tools; the wall tool's preview stroke and the drawn wall share it. Never restate the colour.
- The wall tool's pick is scoped to the viewed level, and a click on empty canvas clears the pick.

## First camera fit waits for vision, per scene

- `RenderEngine.fitOnFirstFrame` fits once per viewed scene AND background (`fittedScene`, `fittedBackground`: picking a different background picture on the viewed scene refits like a scene switch), on the first ticker frame with a viewport, the scene document and, when `subscribeScene` is wired and `RenderEngineOpts.fitWaitsForVision` is not `false`, `visionSeen`.
- `visionSeen` means the held vision input belongs to the viewed scene. A `vision` frame (applied or watermark-deferred) sets it. `reapplyViewedScene` resets it on a scene switch to "a payload exists and its mode is `all`": an unfogged payload is complete for any scene, so a GM roaming to another scene (who gets no new frame) must not wait.
- A host whose viewer is never fogged (the GM) passes `fitWaitsForVision: false`, so the fit cannot wait on a frame that never comes.
- `fitRect` reads a watermark-deferred frame (`pendingDerived`) rather than waiting for the watermark, so a viewer who joins a quiet world still fits. Order: unfogged = scene bounds; masked = bounding box of revealed polygons, else own tokens, else scene bounds.

## Tokens and the backend

- `TokenNodeSpec.fallbackVisual` is the generated composition drawn when the token's picture fails to load; a token whose picture fails stays shown.
- The backend's `setDefaultTokenArt` is OPTIONAL: until supplied, or on a backend that does not implement it, no default image is drawn.
- `PixiBackend` creates its application with `preserveDrawingBuffer: true`. The engine draws only on change and idles; WebKit recomposites an idle canvas from the live drawing buffer, which a presented frame leaves cleared otherwise, so a capture shows no map or walls. Do not remove it.
- `BackgroundSpec` (`url`, `x`, `y`, `scale`, absent = 0/0/1) is the single statement of the map picture's placement; `PixiBackend` and `MockBackend` reference it. `GridSpec.opacity` (`0..1`, absent = `DEFAULT_GRID_OPACITY`) hides the lines at 0.

## Reveal wait and fit-to-visible

- On each scene load the engine hides the content while the background and first-frame token pictures load, then shows it and reports through `RenderEngine.onReveal` with a `RevealOutcome`: `"loaded"`, `"failed"` (failed parts draw their fallback) or `"timeout"` after `STAGE_REVEAL_TIMEOUT_MS`. `onHold` reports the start of a hold. `Stage` registers both before `start`, because `start` can hold or reveal synchronously, and notifies the user on a non-`"loaded"` outcome.
- `SceneToolHost.fitToVisible` (`RenderEngine.fitToVisible`) snaps the camera to `fitRect`'s rectangle (the rule in the section above), scale clamped to `FIT_MIN_SCALE`..`FIT_MAX_SCALE`; `fitOnFirstFrame` calls it once per viewed scene and per change of its background picture.

## Scene-tool bridge and the inspector (scene-tools)

- Another module turns a tool on through `ctx.scene.requestTool(id)` (ui-kit `sceneInteraction`); exactly one handler answers, set with `onToolRequest` (a later call replaces it). `ToolRail` registers it, calls `ToolController.requestTool`, and opens `scene-tools:options` on success; `requestTool` returns `false` when no handler is registered or the tool is refused. Callers: the scene browser's levels button (`"levels"`) and the scene settings' Edit grid button (`"grid"`).
- `ToolOptionsPanel` (panel `scene-tools:options`) renders `ToolOptions` for the rail's controller; `LevelsEditor` (the scene's floors, committed as the whole array) lives in scene-tools and shows in `ToolOptions` while the GM's active tool is `"levels"`.
- `InspectorPanel` (panel `scene-tools:inspector`, docked right in group `inspector` with `startClosed: true`, so it is registered and launchable but absent from the default layout) shows the selected object: the entity the controller is editing, else `effectiveTokenFor(ctx)`. It renders every `INSPECTOR_SECTION_CONTRACT` contribution (`inspectorSection.appliesTo`: token, wall, light, region, drawing or template, ordered by `order`). scene-tools contributes one `SelectionInspector` per scene entity type; the actors module contributes the token section.

## Overlay host and level inset

- `STAGE_OVERLAY_CONTRACT` children are either absolutely positioned over the stage or in-flow items of a flex column host; the GM control row sits below an in-flow overlay.
- The host sets `--stage-level-inset` (`0px`, or the level buttons' height when the `has-levels` class is on). An in-flow overlay uses it as its top margin so it starts below the level buttons.

## Grid setup (scene-tools)

- Keep also rewrites the scene's bounds to the picture as drawn (`drawnPictureBounds`); see references/regions-portals-placements-and-bounds.md.
- `SceneToolHost.previewGrid` draws a `GridPreview` (`size`, `offsetX`, `offsetY`, `scale`) before it is kept; cancel clears it.
- `"grid"` is in `GM_ONLY_TOOLS`; `toolAllowed` is the one role check.
- The Detect button runs `detectGridPeriod` over the picture. `gridDetect` is `"idle" | "busy" | "none"`; `#detectRun` counts runs and mode exits so a stale result is dropped.
- `edgeArrows` at a zero-size viewport places the arrow at the centre (no `0 / 0` NaN).
