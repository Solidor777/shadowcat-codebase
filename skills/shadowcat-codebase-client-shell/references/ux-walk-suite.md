# UX walk suite

The optional UX audit walk: Playwright specs that drive each user flow at every device profile and record per-step screenshots, video and a `run.json`. It is never a gate: absent from the gate manifest and CI.

## Layout

- Specs: `src/client/shell/ux-walk/flows/*.spec.ts` (plus `checks/` harness and seed checks); config `ux-walk/playwright.config.ts` (one project per `WALK_PROFILE_IDS` entry, one worker, no `webServer`). Rest-state flows (`rest-*.spec.ts`) run only on the `REST_MATRIX` profiles.
- Support code: `src/client/shell/e2e-support/ux-walk/` (`input.ts` `createWalkInput`, `session.ts` `WalkSession`, `stage-cells.ts`, `walk-fixture.ts`, `seed-world.ts`, `profiles.ts`, `records.ts`, `geometry.ts`, `steps.ts`).
- Run: `pnpm --filter @shadowcat/shell ux:walk <flowId>`; it runs `e2e:build:release` first. The walk starts the RELEASE binary (`startServer` with `profile: "release"`), so a stale or missing release build is the first thing to check.

## Owner input rule

A walk proves a user can reach a control, so it uses coordinate input only (mouse, touchscreen, keyboard through `WalkInput`). Banned in walk sources: every Playwright locator action (`click`, `fill`, `press`, `focus`, scrollIntoViewIfNeeded, ...). Banned in every tracked e2e spec and support file: `force: true`, dispatchEvent and evaluate-clicks (`findBypasses`); the locator-action ban is checked by `findLocatorActions` over the tracked walk sources. The one exception is selectOption in `src/client/shell/e2e-support/ux-walk/input.ts`, called only after a coordinate tap proved the select reachable. `click-rule.test.ts` (in `src/client/shell/e2e-support/`) enforces these rules.

## Server kinds, labels, media

- `WalkServerKind` (`walkServerKind` option, `test.use`): `seeded` (default, tour offers off), `seeded-with-tours`, `empty-with-tours` (first-run, no admin). Each test gets its own data folder.
- UX_WALK_LABEL (`resolveWalkLabel`, `[a-z0-9-]+`, default `latest`) names the media folder; media lands in `docs/ux-audit/media/<label>/<flow>/<profile>/<role>/` (`mediaDir`, `stepFileName`). Media is regenerated, not committed.
- UX_WALK_IPAD_ENGINE (`IPAD_ENGINE_ENV`, `resolveIpadEngine`): webkit (default) or `chromium` for the iPad profiles; anything else throws.

## Gotchas

- Every Playwright locator call in a walk spec, a probe or `e2e-support/ux-walk` that waits (`waitFor`, `boundingBox`, text reads, ...) takes an explicit timeout. One without it waits for the whole test timeout (900 s) and hangs the walk step, and the dispatcher's harness holds every later walk invocation behind that run; an `expect` on a locator is bounded by the config's 15 s expect timeout, and `count` does not wait.
- `chooseFromLauncher` (`e2e-support/ux-walk/steps.ts`) dismisses every visible notice (`.sc-notify-dismiss`) before it taps the launcher trigger, because a notice from an earlier action sits where the open launcher's items are and a user closes it first; it records a session note each time.
- `aimAt` (the walk input helpers, `e2e-support/ux-walk/input.ts`) opens with `target.waitFor({ state: "attached" })` and no timeout, so an aim at a control that never attaches waits for the whole test timeout; wait for the control with an explicit timeout first.
- `watchPixels` reads the stage canvas's drawing buffer (toDataURL), never a page screenshot: Playwright WebKit on Windows stops capturing a WebGL canvas after it is resized, while the buffer stays correct. It is a weak signal (a hover preview also repaints).
- Scroll-aim budget: `MAX_AIM_WHEELS` is 10 wheel steps of up to 400 px. A control further down raises `UnreachableControlError` (offscreen) and the step is recorded blocked; that is a usability finding, never a reason to widen the budget.
- `viewCentreCell` reads the stage host's `data-camera-center`; flows anchor authored cells there, because the camera fits the whole map and the map origin can lie outside the view.
