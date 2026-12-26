#!/usr/bin/env python3
"""PreToolUse(Edit|Write|MultiEdit): remind the agent which shadowcat-codebase-* skill
covers the file being edited. Deduped once per (session, subsystem). Fails open.

Ordering: most-specific subsystems first — a `tls` entry for `http/assets/permits` precedes
`assets` (the permit pool is the connection-lifecycle skill's seam, and `assets` owns the rest
of `http/assets/`); `assets` precedes `documents-permissions`
(shared `src/server/src/data/`) and `realtime-sync` (shared `src/server/src/http/`) so
asset files route to `assets`, not the broader globs. `combat` and `tables-notes` precede
`documents-permissions` for the same reason (shared `src/server/src/data/`). Per the
multi-subsystem-file note below, `combat` deliberately carries NO glob for
`src/client/core/src/scene-docs.ts` even though it now also holds the combat client
builders (`buildCombatDoc` etc.) alongside the scene-rendering builders that file already
held — first-match-wins would mis-attribute the whole file to one subsystem. First match
wins."""
import sys, json, os, tempfile, re

# (subsystem-id, [path regexes]). Order = priority; first match wins.
SUBSYSTEMS = [
    ("dice",                 [r"src/server/src/dice/"]),
    ("formula",              [r"src/client/formula/"]),
    ("vfx",                  [r"src/client/render/src/vfx-view", r"src/modules/vfx/", r"src/client/core/src/vfx\.ts", r"src/server/src/ws/vfx", r"src/server/src/chat/fx"]),
    ("chat",                 [r"src/server/src/chat/", r"src/client/core/src/chat-docs\.ts", r"src/modules/chat/", r"src/modules/chat-composer/", r"src/modules/chat-card/"]),
    ("audio",                [r"src/server/src/data/engine/audio\.rs", r"src/server/src/audio/", r"src/server/src/scene/audibility(\.rs|/)", r"src/server/src/data/asset/process/audio\.rs", r"src/client/audio/", r"src/client/core/src/(audio|audibility|playlist-docs)\.ts", r"src/modules/audio/", r"src/modules/sheet-playlist/", r"src/modules/ducking/"]),
    ("portmap",              [r"src/server/src/portmap/", r"src/server/src/http/port_forward\.rs"]),
    ("tls",                  [r"src/server/src/http/assets/permits"]),
    ("commands",             [r"src/server/src/commands/", r"src/server/src/agent/", r"src/server/src/ws/tabs", r"src/server/src/http/agent_keys", r"src/client/core/src/(tab-tools|agent-rest)", r"src/client/core/src/e2e/tools/", r"coretabtools", r"agentkeys", r"scripts/check-command-tests", r"examples/agent-python/"]),
    ("backups",              [r"src/server/src/checkpoint/", r"src/server/src/ws/room/restore", r"src/server/src/http/(world_backups|server_backups)", r"src/server/src/http/tests/world_backups", r"src/modules/backup-browser/", r"src/client/core/src/(world|server)-backup-rest", r"src/modules/settings/src/(serverbackupsection|backupform|settingsbackupsection|worldbackupsection|backuprun)", r"src/client/ui-kit/src/backup(menu|nav)"]),
    ("server-ops",           [r"src/server/src/trash\.rs", r"src/server/src/http/trash\.rs", r"src/server/src/main\.rs", r"src/server/src/config\.rs", r"src/server/src/db\.rs", r"src/server/src/audio_monitor/"]),
    ("assets",               [r"src/modules/asset-browser/", r"src/server/src/data/asset(\.rs|/)", r"src/server/src/data/sqlite/assets\.rs", r"src/server/src/data/engine/asset_folder\.rs", r"src/server/src/http/assets(\.rs|/)", r"src/server/src/http/world_bundle", r"src/client/core/src/asset[-a-z]*\.ts"]),
    ("combat",               [r"src/server/src/data/engine/combat", r"src/server/src/combat/", r"src/modules/combat-tracker/"]),
    ("tables-notes",         [r"src/server/src/data/engine/table\.rs", r"src/server/src/data/engine/table/", r"src/server/src/tables/", r"src/client/core/src/table-docs\.ts", r"src/server/src/data/engine/note\.rs", r"src/server/src/data/engine/note/", r"src/server/src/data/sqlite/notes\.rs", r"src/server/src/data/sqlite/tables\.rs", r"src/server/src/data/engine/table_folder\.rs", r"src/server/src/notes/", r"src/client/core/src/note-docs\.ts", r"src/modules/notes/", r"src/modules/tables/"]),
    ("sandbox",              [r"src/server/src/sandbox/", r"examples/validator-rust/", r"src/server/tests/sandbox\.rs"]),
    ("module-toolchain",     [r"src/server/src/modules\.rs", r"src/server/src/http/module_routes\.rs", r"src/client/core/src/(loader|module-rest)\.ts", r"src/modules/settings/src/ModuleManager", r"examples/"]),
    ("documents-permissions", [r"src/server/src/data/", r"src/client/core/src/wire\.ts"]),
    ("actors-tokens",        [r"src/modules/actors/", r"src/modules/factions/", r"src/modules/conditions/", r"src/client/core/src/actor\.ts"]),
    ("scene-rendering",      [r"src/server/src/scene/", r"src/modules/stage/", r"src/modules/scene-tools/", r"src/modules/scene-browser/", r"src/client/render/", r"src/client/core/src/(scene-docs|footprints|gesture-notice)\.ts"]),
    ("tls",                 [r"src/server/src/tls/", r"src/server/src/http/conn_serve", r"src/server/src/http/peer_slots", r"src/server/src/http/scheme", r"src/server/src/fd_budget\.rs", r"src/server/src/ws/tunnel_gate\.rs", r"src/server/src/ws/bounded_sink", r"vendor/h2/", r"scripts/check-vendor", r"src/server/test-support/src/(throughput|egress|observed|h2c|h2_session|measure|tls|bin/egress_measure)", r"src/server/test-support/tests/(vendored_h2|bare_one_buffer)", r"src/server/tests/(egress_|h2_send_buf_gate|media_range_stall|ws_h1_stalled_session|tls_|conn_serve_h2|h2_drain_kill|h2_ws_drain|h2_ws_tunnel_memory|h2_ws_tunnel_backpressure|accept_error_pause|cap_exemption|peer_slots_refusal_log|shutdown_session_wait|graceful_shutdown)"]),
    ("realtime-sync",        [r"src/server/src/ws/", r"src/server/src/http/", r"src/server/src/auth/", r"src/client/core/src/(store|optimistic|ws-client|ruler|uuid)\.ts"]),
    ("panels",               [r"src/modules/panels/", r"src/client/ui-kit/src/panelsBridge"]),
    ("templates",            [r"src/client/core/src/(merge|templates)\.ts", r"src/client/ui-kit/src/(templatesController|TemplateControls|TemplateModalHost|MergeConflictModal|SheetHost)"]),
    ("sheets",               [r"src/client/core/src/sheets\.ts", r"src/client/ui-kit/src/(sheetsController|sheetEdit|SystemTreeEditor)", r"src/modules/sheet-(fallback|actor|item|note|table)/"]),
    ("performance",          [r"src/client/core/src/performance\.ts", r"src/client/ui-kit/src/performance\.svelte\.ts", r"src/modules/settings/src/PerformanceEditor", r"src/modules/statusbar/src/PerfStats"]),
    ("dice-3d",               [r"src/modules/dice-3d/", r"src/client/ui-kit/src/dice3dInteraction"]),
    ("client-shell",         [r"src/modules/entry/", r"src/modules/core-ui/", r"src/modules/topbar/", r"src/modules/statusbar/", r"src/modules/settings/", r"src/modules/game-settings/", r"src/modules/onboarding/", r"src/client/shell/", r"src/client/ui-kit/", r"src/client/core/src/(contributions|index)(\.test)?\.ts$", r"src/client/core/src/(tour|dnd|keybindings|base-path)\.ts"]),
]


# Paths that belong to a second skill as well: the first-match `SUBSYSTEMS` skill is always
# reminded, and each skill listed here is reminded too when its pattern matches.
ALSO_SUBSYSTEMS = [
    ("sheets", [r"src/modules/sheet-playlist/"]),
]


def main():
    try:
        d = json.loads(sys.stdin.read())
    except Exception:
        return  # fail open on any parse error
    # SAFETY: routing keys purely on file_path; tool_name is intentionally not checked.
    # Read-exclusion is enforced by the settings.json matcher (Edit|Write|MultiEdit) — that
    # matcher scoping is load-bearing; widening it would fire reminders on reads.
    t = d.get("tool_input", d) or {}
    path = str(t.get("file_path") or "").replace(chr(92), "/").lower()
    session = str(d.get("session_id") or "nosession")
    if not path:
        return
    sub = None
    for name, pats in SUBSYSTEMS:
        if any(re.search(p.lower(), path) for p in pats):
            sub = name
            break
    if sub is None:
        return
    subs = [sub] + [s for s, pats in ALSO_SUBSYSTEMS
                    if s != sub and any(re.search(p.lower(), path) for p in pats)]
    msgs = [m for m in (_reminder(session, s) for s in subs) if m]
    if not msgs:
        return
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse", "additionalContext": "\n".join(msgs)}}))


def _reminder(session, sub):
    """The reminder text for one subsystem, or None when this session already saw it."""
    # Per-(session, subsystem) dedup via marker file; fire once per subsystem per session.
    try:
        mdir = os.path.join(tempfile.gettempdir(), "shadowcat-skill-markers")
        os.makedirs(mdir, exist_ok=True)
        marker = os.path.join(mdir, "%s-%s.seen" % (re.sub(r"[^A-Za-z0-9_.-]", "_", session), sub))
        if os.path.exists(marker):
            return None
        with open(marker, "w") as f:
            f.write("1")
    except Exception:
        pass  # if dedup bookkeeping fails, still emit (a repeat beats silence)
    skill = "shadowcat-codebase-%s" % sub
    # A consuming repo reaches these skills through the `shadowcat-codebase` plugin, where the
    # listing shows them prefixed (`shadowcat-codebase:shadowcat-codebase-core`). Naming only the
    # bare id would read as "skill unavailable" on what is just a prefix difference.
    return ("You are editing the %s subsystem. Consider invoking the `%s` skill "
            "(plus `shadowcat-codebase-core`) for invariants and pointers before changing it. "
            "In a repo that consumes these skills through the `shadowcat-codebase` plugin they are "
            "listed under a plugin prefix (`shadowcat-codebase:%s`) — take the exact name from the "
            "skill listing before concluding the skill is unavailable."
            % (sub, skill, skill))


if __name__ == "__main__":
    main()
