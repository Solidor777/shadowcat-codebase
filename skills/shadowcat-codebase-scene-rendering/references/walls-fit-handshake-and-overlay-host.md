# Walls drawing, camera fit handshake, overlay host and grid preview

Read before touching the render engine's first-fit logic, wall drawing or picking, the stage overlay host, or the grid-setup draft.

## Wall drawing and picking follow `sceneShowsWalls`

- `sceneShowsWalls(engine)` (`@shadowcat/core`) is the ONE definition of "this scene draws its walls unaided": `wallsVisible === true`. The render engine's wall layer and the select tool's wall pick both read it. While it is `false`, a plain wall is drawn only for the wall tool and is not hit-testable by the select tool.
- `isDoorWall(engine)` (`door != null`) keeps a door drawn and pickable while walls are hidden, so a player can still open and close it. The server mirrors this by keeping a door wall readable (see `shadowcat-codebase-documents-permissions`, wall visibility).
- `WALL_COLOR` is exported once from the render layer's wall view and imported by scene-tools; the wall tool's preview stroke and the drawn wall share it. Never restate the colour.
- The wall tool's pick is scoped to the viewed level, and a click on empty canvas clears the pick.

## First camera fit waits for vision, per scene

- `RenderEngine.fitOnFirstFrame` fits once per viewed scene (`fittedScene`), on the first ticker frame with a viewport, the scene document and, when `subscribeScene` is wired and `RenderEngineOpts.fitWaitsForVision` is not `false`, `visionSeen`.
- `visionSeen` means the held vision input belongs to the viewed scene. A `vision` frame (applied or watermark-deferred) sets it. `reapplyViewedScene` resets it on a scene switch to "a payload exists and its mode is `all`": an unfogged payload is complete for any scene, so a GM roaming to another scene (who gets no new frame) must not wait.
- A host whose viewer is never fogged (the GM) passes `fitWaitsForVision: false`, so the fit cannot wait on a frame that never comes.
- `fitRect` reads a watermark-deferred frame (`pendingDerived`) rather than waiting for the watermark, so a viewer who joins a quiet world still fits. Order: unfogged = scene bounds; masked = bounding box of revealed polygons, else own tokens, else scene bounds.

## Tokens and the backend

- `TokenNodeSpec.fallbackVisual` is the generated composition drawn when the token's picture fails to load; a token whose picture fails stays shown.
- The backend's `setDefaultTokenArt` is OPTIONAL: until supplied, or on a backend that does not implement it, no default image is drawn.
- `PixiBackend` creates its application with `preserveDrawingBuffer: true`. The engine draws only on change and idles; WebKit recomposites an idle canvas from the live drawing buffer, which a presented frame leaves cleared otherwise, so a capture shows no map or walls. Do not remove it.
- `BackgroundSpec` (`url`, `x`, `y`, `scale`, absent = 0/0/1) is the single statement of the map picture's placement; `PixiBackend` and `MockBackend` reference it. `GridSpec.opacity` (`0..1`, absent = `DEFAULT_GRID_OPACITY`) hides the lines at 0.

## Overlay host and level inset

- `STAGE_OVERLAY_CONTRACT` children are either absolutely positioned over the stage or in-flow items of a flex column host; the GM control row sits below an in-flow overlay.
- The host sets `--stage-level-inset` (`0px`, or the level buttons' height when the `has-levels` class is on). An in-flow overlay uses it as its top margin so it starts below the level buttons.

## Grid setup (scene-tools)

- `SceneToolHost.previewGrid` draws a `GridPreview` (`size`, `offsetX`, `offsetY`, `scale`) before it is kept; cancel clears it.
- `"grid"` is in `GM_ONLY_TOOLS`; `toolAllowed` is the one role check.
- The Detect button runs `detectGridPeriod` over the picture. `gridDetect` is `"idle" | "busy" | "none"`; `#detectRun` counts runs and mode exits so a stale result is dropped.
- `edgeArrows` at a zero-size viewport places the arrow at the centre (no `0 / 0` NaN).
