#!/usr/bin/env bash
# Self-test for the codebase-skill reminder hook. Exits non-zero on any failure.
set -u
H="python3 hooks/codebase-skill-reminder.py"
SID="testsession-$$"
mk() { printf '{"session_id":"%s","tool_name":"Edit","tool_input":{"file_path":"%s"}}' "$SID" "$1"; }

# 1) First edit under data/ => emits documents-permissions reminder
out1=$(mk "src/server/src/data/permission.rs" | $H)
echo "$out1" | grep -q "shadowcat-codebase-documents-permissions" || { echo "FAIL: no reminder on first data edit"; exit 1; }

# 2) Second edit same subsystem same session => silent (deduped)
out2=$(mk "src/server/src/data/document.rs" | $H)
[ -z "$out2" ] || { echo "FAIL: not deduped on second data edit: $out2"; exit 1; }

# 3) Unmapped path => silent
out3=$(mk "README.md" | $H)
[ -z "$out3" ] || { echo "FAIL: emitted for unmapped path"; exit 1; }

# 4) Fresh session under data/ => emits again (dedup is per session, not global)
out4=$(printf '{"session_id":"%sb","tool_name":"Edit","tool_input":{"file_path":"src/server/src/data/permission.rs"}}' "$SID" | $H)
echo "$out4" | grep -q "shadowcat-codebase-documents-permissions" || { echo "FAIL: dedup leaked across sessions"; exit 1; }

# 5) Malformed input => silent, exit 0 (fail open)
out5=$(echo 'not json' | $H) ; rc=$?
{ [ -z "$out5" ] && [ $rc -eq 0 ]; } || { echo "FAIL: not fail-open on garbage"; exit 1; }

# 6) A representative path per subsystem maps to the right skill (fresh session each)
check() { # <session-suffix> <path> <expected-skill>
  o=$(printf '{"session_id":"%s%s","tool_name":"Write","tool_input":{"file_path":"%s"}}' "$SID" "$1" "$2" | $H)
  echo "$o" | grep -q "$3" || { echo "FAIL: $2 did not map to $3 (got: $o)"; exit 1; }
}
check m1 "src/modules/asset-browser/src/AssetBrowser.svelte" "shadowcat-codebase-assets"
check m2 "src/modules/actors/src/ActorsPanel.svelte"     "shadowcat-codebase-actors-tokens"
check m3 "src/server/src/scene/vision.rs"                 "shadowcat-codebase-scene-rendering"
check m4 "src/server/src/ws/room.rs"                      "shadowcat-codebase-realtime-sync"
check m5 "src/modules/topbar/src/index.ts"               "shadowcat-codebase-client-shell"
# Routing-order disambiguation: asset files under shared dirs must beat the broader globs.
check m6 "src/server/src/data/asset.rs"                   "shadowcat-codebase-assets"
check m7 "src/server/src/http/assets.rs"                  "shadowcat-codebase-assets"
check m8 "src/server/src/data/permission.rs"             "shadowcat-codebase-documents-permissions"
check m9 "src/modules/conditions/src/index.ts"           "shadowcat-codebase-actors-tokens"
check m10 "src/modules/game-settings/src/index.ts"       "shadowcat-codebase-client-shell"
check m11 "examples/system-minimal/src/index.ts"         "shadowcat-codebase-module-toolchain"
check m12 "src/client/core/src/index.ts"                 "shadowcat-codebase-client-shell"
# Absolute paths: the Edit/Write payload always carries one, so a repo-relative
# assertion alone cannot prove an entry fires in production.
check m13 "C:/Dev/Shadowcat/src/client/core/src/footprints.ts" "shadowcat-codebase-scene-rendering"
check m14 "/home/dev/Shadowcat/src/client/core/src/scene-docs.ts" "shadowcat-codebase-scene-rendering"

# `@shadowcat/formula` is the engine's own expression library and carries its own skill.
check f1 "src/client/formula/src/graph.ts"                "shadowcat-codebase-formula"
check f2 "src/client/formula/src/template.test.ts"        "shadowcat-codebase-formula"

# THE REAL PAYLOAD SHAPE. Edit/Write always deliver an ABSOLUTE `file_path`; a repo-relative
# fixture alone cannot distinguish a live entry from an inert one, because a `^src/` anchor
# satisfies every relative fixture and matches nothing in production. The prefixes below are
# deliberately arbitrary: routing must not depend on what the checkout directory is called.
check f3 "C:/checkouts/anything/src/client/formula/src/evaluate.ts" "shadowcat-codebase-formula"
check f4 "/srv/checkouts/anything/src/client/formula/src/lexer.ts"  "shadowcat-codebase-formula"
# Backslash payload: the hook normalizes `\` to `/` before matching. The backslashes MUST be
# doubled so the JSON stays valid — an unescaped `\c` is a JSON syntax error, the hook fails open
# and emits nothing, which an assertion on absence would silently read as a pass.
check f5 'C:\\checkouts\\anything\\src\\client\\formula\\src\\parser.ts' "shadowcat-codebase-formula"
check a7 "/srv/checkouts/shadowcat/src/server/src/data/permission.rs" "shadowcat-codebase-documents-permissions"

# `client-shell` claims `src/client/core/src/(contributions|index)` explicitly, so the barrel and
# its neighbour reach the shell skill rather than any broader glob.
check n7 "src/client/core/src/contributions.ts"           "shadowcat-codebase-client-shell"
check n12 "C:/checkouts/shadowcat/src/client/core/src/contributions.test.ts" "shadowcat-codebase-client-shell"

# `combat` precedes `documents-permissions` (shared src/server/src/data/) — absolute paths
# per the real Edit/Write payload shape. No scene-docs.ts assertion here: that file is
# already claimed by `scene-rendering`'s existing, unchanged glob (see m14 above), so `combat`
# deliberately carries no glob of its own for it — first-match-wins would otherwise mis-
# attribute the whole file to one subsystem.
check c1 "C:/Dev/Shadowcat/src/server/src/data/engine/combat.rs"      "shadowcat-codebase-combat"
check c2 "/srv/checkouts/shadowcat/src/server/src/data/engine/combat/tests.rs" "shadowcat-codebase-combat"

# `src/server/src/combat/` (the transition/intent pipeline, distinct from
# `src/server/src/data/engine/combat`, the document types) routes to the same skill.
check c3 "C:/Dev/Shadowcat/src/server/src/combat/transition.rs"       "shadowcat-codebase-combat"
check c4 "/srv/checkouts/shadowcat/src/server/src/combat/mod.rs"      "shadowcat-codebase-combat"

# `src/modules/combat-tracker/` (the default combat tracker panel UI) also routes to `combat`,
# ahead of `client-shell`'s own module list.
check c5 "C:/Dev/Shadowcat/src/modules/combat-tracker/src/CombatTrackerPanel.svelte" "shadowcat-codebase-combat"
check c6 "/srv/checkouts/shadowcat/src/modules/combat-tracker/src/model.ts" "shadowcat-codebase-combat"

# `tables-notes` precedes `documents-permissions` (shared src/server/src/data/) — absolute
# paths per the real Edit/Write payload shape.
check t1 "C:/Dev/Shadowcat/src/server/src/data/engine/table.rs"       "shadowcat-codebase-tables-notes"
check t2 "/srv/checkouts/shadowcat/src/server/src/data/engine/table/tests.rs" "shadowcat-codebase-tables-notes"
check t3 "C:/Dev/Shadowcat/src/server/src/tables/draw.rs"             "shadowcat-codebase-tables-notes"
check t4 "/srv/checkouts/shadowcat/src/client/core/src/table-docs.ts" "shadowcat-codebase-tables-notes"

# The `note` half of `tables-notes`: the note engine/tree/client-module globs must route here,
# never to documents-permissions, and must never fall through unmatched.
check t5 "C:/Dev/Shadowcat/src/server/src/data/engine/note.rs"        "shadowcat-codebase-tables-notes"
check t6 "/srv/checkouts/shadowcat/src/server/src/data/engine/note/tests.rs" "shadowcat-codebase-tables-notes"
check t7 "C:/Dev/Shadowcat/src/server/src/data/sqlite/notes.rs"       "shadowcat-codebase-tables-notes"
check t8 "/srv/checkouts/shadowcat/src/client/core/src/note-docs.ts"  "shadowcat-codebase-tables-notes"

# The shipped note/table sheets route to `sheets`, ahead of `client-shell`'s own module
# list — absolute Windows-style paths per the real Edit/Write payload shape.
check s1 "C:/Dev/Shadowcat/src/modules/sheet-note/src/NoteSheet.svelte"   "shadowcat-codebase-sheets"
check s2 "C:/Dev/Shadowcat/src/modules/sheet-table/src/TableSheet.svelte" "shadowcat-codebase-sheets"

# The notes/tables PANELS route to `tables-notes` (beside the note/table engine doc-type globs
# above), ahead of `client-shell`'s own module list.
check t9 "C:/Dev/Shadowcat/src/modules/notes/src/NotesPanel.svelte"   "shadowcat-codebase-tables-notes"
check t10 "C:/Dev/Shadowcat/src/modules/tables/src/TablesPanel.svelte" "shadowcat-codebase-tables-notes"

# `performance` precedes `client-shell` (whose broad module globs would otherwise claim these
# paths) — absolute Windows-style paths per the real Edit/Write payload shape.
check p1 "C:/Dev/Shadowcat/src/client/core/src/performance.ts"        "shadowcat-codebase-performance"
check p2 "C:/Dev/Shadowcat/src/client/ui-kit/src/performance.svelte.ts" "shadowcat-codebase-performance"
check p3 "C:/Dev/Shadowcat/src/modules/settings/src/PerformanceEditor.svelte" "shadowcat-codebase-performance"
check p4 "C:/Dev/Shadowcat/src/modules/statusbar/src/PerfStats.svelte" "shadowcat-codebase-performance"

# `sandbox` precedes `module-toolchain` (whose `examples/` glob would otherwise claim the
# validator example crate) — absolute paths per the real Edit/Write payload shape.
check v1 "C:/Dev/Shadowcat/src/server/src/sandbox/mod.rs"            "shadowcat-codebase-sandbox"
check v2 "/srv/checkouts/shadowcat/examples/validator-rust/src/lib.rs" "shadowcat-codebase-sandbox"
check v3 "C:/Dev/Shadowcat/src/server/tests/sandbox.rs"              "shadowcat-codebase-sandbox"

# `vfx` precedes `chat`, `scene-rendering` (whose broad `src/client/render/` glob would
# otherwise claim the view), and `realtime-sync` (likewise for `src/server/src/ws/`) —
# absolute paths per the real Edit/Write payload shape.
check x1 "C:/Dev/Shadowcat/src/client/render/src/vfx-view.ts"        "shadowcat-codebase-vfx"
check x2 "/srv/checkouts/shadowcat/src/modules/vfx/src/index.ts"     "shadowcat-codebase-vfx"
check x3 "C:/Dev/Shadowcat/src/server/src/ws/vfx.rs"                 "shadowcat-codebase-vfx"
check x4 "/srv/checkouts/shadowcat/src/server/src/chat/fx.rs"        "shadowcat-codebase-vfx"
check x5 "C:/Dev/Shadowcat/src/client/core/src/vfx.ts"               "shadowcat-codebase-vfx"

# `dice-3d` precedes `client-shell` (whose broad `src/client/ui-kit/` glob would otherwise
# claim the bridge) — absolute Windows-style paths per the real Edit/Write payload shape.
check d1 "C:/Dev/Shadowcat/src/modules/dice-3d/src/DiceOverlay.svelte" "shadowcat-codebase-dice-3d"
check d2 "C:/Dev/Shadowcat/src/client/ui-kit/src/dice3dInteraction.ts" "shadowcat-codebase-dice-3d"

# `audio` precedes `assets` (shared `data/asset(\.rs|/)`), `documents-permissions` (shared
# `data/`), and `scene-rendering` (shared `scene/`) — absolute paths per the real Edit/Write
# payload shape.
check au1 "C:/Dev/Shadowcat/src/server/src/data/engine/audio.rs"         "shadowcat-codebase-audio"
check au2 "/srv/checkouts/shadowcat/src/server/src/audio/transport.rs"   "shadowcat-codebase-audio"
check au3 "C:/Dev/Shadowcat/src/server/src/scene/audibility.rs"          "shadowcat-codebase-audio"
check au4 "/srv/checkouts/shadowcat/src/server/src/data/asset/process/audio.rs" "shadowcat-codebase-audio"
check au5 "C:/Dev/Shadowcat/src/client/audio/src/engine.ts"             "shadowcat-codebase-audio"
check au6 "/srv/checkouts/shadowcat/src/client/core/src/audio.ts"        "shadowcat-codebase-audio"
check au7 "C:/Dev/Shadowcat/src/client/core/src/audibility.ts"           "shadowcat-codebase-audio"
check au8 "/srv/checkouts/shadowcat/src/client/core/src/playlist-docs.ts" "shadowcat-codebase-audio"
check au9 "C:/Dev/Shadowcat/src/modules/audio/src/AudioPanel.svelte"     "shadowcat-codebase-audio"
check au10 "/srv/checkouts/shadowcat/src/modules/sheet-playlist/src/PlaylistSheet.svelte" "shadowcat-codebase-audio"

check am1 "C:/Dev/Shadowcat/src/server/src/audio_monitor/server.rs" "shadowcat-codebase-server-ops"
check am2 "C:/Dev/Shadowcat/src/modules/ducking/src/keySource.ts" "shadowcat-codebase-audio"

check rl1 "C:/Dev/Shadowcat/src/client/core/src/ruler.ts"      "shadowcat-codebase-realtime-sync"
check rl2 "/srv/checkouts/shadowcat/src/client/core/src/uuid.ts" "shadowcat-codebase-realtime-sync"
check rl3 "C:/Dev/Shadowcat/src/client/core/src/gesture-notice.ts" "shadowcat-codebase-scene-rendering"

# `tls` precedes `realtime-sync` (shared `http/` and `ws/` globs) and `server-ops` — absolute paths
# per the real Edit/Write payload shape.
check tl1 "C:/Dev/Shadowcat/src/server/src/http/conn_serve/egress/table.rs" "shadowcat-codebase-tls"
check tl2 "/srv/checkouts/shadowcat/src/server/src/tls/listener.rs"         "shadowcat-codebase-tls"
check tl3 "C:/Dev/Shadowcat/src/server/src/http/conn_serve.rs"              "shadowcat-codebase-tls"
check tl4 "/srv/checkouts/shadowcat/src/server/src/ws/tunnel_gate.rs"       "shadowcat-codebase-tls"
check tl5 "C:/Dev/Shadowcat/vendor/h2/src/server.rs"                        "shadowcat-codebase-tls"
check tl6 "C:/Dev/Shadowcat/src/server/test-support/src/throughput.rs"      "shadowcat-codebase-tls"
check tl7 "/srv/checkouts/shadowcat/src/server/src/fd_budget.rs"            "shadowcat-codebase-tls"
check tl8 "C:/Dev/Shadowcat/src/server/src/http/peer_slots.rs"              "shadowcat-codebase-tls"
check tl11 "C:/Dev/Shadowcat/src/server/test-support/src/bin/egress_measure.rs" "shadowcat-codebase-tls"
check tl12 "/srv/checkouts/shadowcat/src/server/tests/h2_ws_tunnel_memory.rs"  "shadowcat-codebase-tls"
check tl13 "C:/Dev/Shadowcat/src/server/tests/graceful_shutdown.rs"            "shadowcat-codebase-tls"
# `ws/bounded_sink` and `http/assets/permits` belong to `tls`; the `permits` entry sits before
# `assets` (first match wins), so these two absolute-path cases fail if that order flips.
check tl14 "C:/Dev/Shadowcat/src/server/src/ws/bounded_sink.rs"                       "shadowcat-codebase-tls"
check tl15 "/srv/checkouts/shadowcat/src/server/src/ws/bounded_sink/tests.rs"         "shadowcat-codebase-tls"
check tl16 "C:/Dev/Shadowcat/src/server/src/http/assets/permits.rs"                   "shadowcat-codebase-tls"
# `portmap` precedes `realtime-sync` (shared `http/` glob), so the admin route resolves to it.
check pm1 "C:/Dev/Shadowcat/src/server/src/portmap/runtime.rs"                       "shadowcat-codebase-portmap"
check pm2 "/srv/checkouts/shadowcat/src/server/src/http/port_forward.rs"              "shadowcat-codebase-portmap"
check tl17 "/srv/checkouts/shadowcat/src/server/src/http/assets/permits/tests.rs"     "shadowcat-codebase-tls"
# Neighbours of the `tls` globs stay with their own skills.
check tl18 "C:/Dev/Shadowcat/src/server/src/http/assets/file_response.rs"             "shadowcat-codebase-assets"
check tl19 "/srv/checkouts/shadowcat/src/server/src/auth/session.rs"                  "shadowcat-codebase-realtime-sync"
check tl9 "C:/Dev/Shadowcat/src/server/src/ws/room.rs"                      "shadowcat-codebase-realtime-sync"
check tl10 "C:/Dev/Shadowcat/src/server/src/http/routes.rs"                 "shadowcat-codebase-realtime-sync"

# `server-ops` claims the trash and its admin route ahead of `realtime-sync`
check so2 "/srv/checkouts/shadowcat/src/server/src/trash.rs"                "shadowcat-codebase-server-ops"
check so4 "/srv/checkouts/shadowcat/src/server/src/http/trash.rs"           "shadowcat-codebase-server-ops"
# `commands` and `backups` precede the broader server, client and module globs
check cm1 "C:/Dev/Shadowcat/src/server/src/commands/call.rs"                "shadowcat-codebase-commands"
check cm2 "/srv/checkouts/shadowcat/src/server/src/ws/tabs.rs"              "shadowcat-codebase-commands"
check cm3 "C:/Dev/Shadowcat/src/server/src/http/agent_keys.rs"              "shadowcat-codebase-commands"
check cm4 "/srv/checkouts/shadowcat/src/client/core/src/tab-tools.ts"       "shadowcat-codebase-commands"
check cm5 "C:/Dev/Shadowcat/src/modules/settings/src/AgentKeys.svelte"      "shadowcat-codebase-commands"
check cm6 "/srv/checkouts/shadowcat/examples/agent-python/example.py"       "shadowcat-codebase-commands"
check bk1 "C:/Dev/Shadowcat/src/server/src/checkpoint/store.rs"             "shadowcat-codebase-backups"
check bk2 "/srv/checkouts/shadowcat/src/server/src/ws/room/restore.rs"      "shadowcat-codebase-backups"
check bk3 "C:/Dev/Shadowcat/src/server/src/http/server_backups.rs"          "shadowcat-codebase-backups"
check bk4 "/srv/checkouts/shadowcat/src/modules/backup-browser/src/index.ts" "shadowcat-codebase-backups"
check bk5 "C:/Dev/Shadowcat/src/client/ui-kit/src/backupMenu.ts"            "shadowcat-codebase-backups"
# `client-shell` owns the onboarding module and the interaction-primitive core files.
check cs1 "C:/Dev/Shadowcat/src/modules/onboarding/src/index.ts"            "shadowcat-codebase-client-shell"
check cs2 "/srv/checkouts/shadowcat/src/client/core/src/tour.ts"            "shadowcat-codebase-client-shell"
check cs3 "C:/Dev/Shadowcat/src/client/core/src/dnd.ts"                     "shadowcat-codebase-client-shell"
check cs4 "/srv/checkouts/shadowcat/src/client/core/src/keybindings.ts"     "shadowcat-codebase-client-shell"
check cs5 "C:/Dev/Shadowcat/src/client/core/src/base-path.ts"               "shadowcat-codebase-client-shell"
check pl1 "C:/Dev/Shadowcat/src/modules/sheet-playlist/src/PlaylistSheet.svelte" "shadowcat-codebase-sheets"
check wb1 "C:/Dev/Shadowcat/src/server/src/http/world_bundle.rs"             "shadowcat-codebase-assets"
check dt1 "/srv/checkouts/shadowcat/src/server/src/http/detach.rs"           "shadowcat-codebase-realtime-sync"

echo "ALL HOOK TESTS PASS"
