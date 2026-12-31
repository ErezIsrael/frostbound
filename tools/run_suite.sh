#!/usr/bin/env bash
# Trialground headless test suite. Run: tools/run_suite.sh
# Prints one verdict line per test; the LAN arena pair needs the client to
# join EARLY (a late-joining client finds the lane creeps already
# combat-locked and fails the move check — see game/README.md,
# "Headless checks").
# Since 12-27 the test loop is SHARDED across cores (JOBS env, default 6):
# verdict lines land in COMPLETION order, not array order; each test gets its
# own XDG_DATA_HOME so user:// config writes can't race. The import pass and
# the LAN pairs stay serial. For SHA-pinned gating use tools/gate.sh instead
# (this script tests the WORKING TREE — fine for manual dev checks).
set -u
GAME="$(cd "$(dirname "$0")/../game" && pwd)"
GODOT="$HOME/bin/godot"
JOBS="${JOBS:-6}"
LOG="${1:-/tmp/trialground_suite.log}"
exec 9>/tmp/frostbound_suite.lock
flock -n 9 || { echo "another suite run holds the lock" >&2; exit 1; }
: > "$LOG"

echo "== import pass ==" >> "$LOG"
$GODOT --headless --path "$GAME" --import >> "$LOG" 2>&1
echo "import exit=$?" >> "$LOG"

TESTS=(ai_blacksmith_test ai_combat_test ai_difficulty_test ai_side_fairness_test ai_v_ai_test ambient_zone_test anim_test brazier_ambient_test
buildings3d_test camera_follow_test combat_impact_test construction_test edge_pan_test edge_framing_test elevation_visibility_test escort_test fx_test framing_material_test ground_narration_test ground_units_test light_anchors_test map_structure_test pathfinding_test perimeter_ruins_test melee_readability_test minimap_ping_test placement_test plaza_packing_test ground_paths_test hud_test zone_palette_test playreport_test
lobby_test lane_test mode_test model3d_test motion_test music_test onboarding_test opening_test horizon_test ornaments3d_test pause_test cast_target_test hud_chrome_test hud_insignia_test
props_test rematch_test respawn_chamber_test stuck_test respawn_test separation_test shop_test siege_test solid_buildings_test solo_test sound_test
spell_test squad_test terrain_test trial_report_test tutorial_test unit_bars_test visual_settings_test win_test wild_test)

run_one() {
	local t="$1" xdg rc verdict out
	xdg="$(mktemp -d /tmp/suite_xdg.XXXXXX)"
	out=$(XDG_DATA_HOME="$xdg" timeout 120 "$GODOT" --headless --path "$GAME" "res://tests/$t.tscn" 2>&1)
	rc=$?
	rm -rf "$xdg"
	verdict=$(echo "$out" | grep -E "TEST (PASS|FAIL)" | tail -1)
	[ $rc -eq 124 ] && verdict="TIMEOUT(120s)"
	printf '%-24s rc=%s | %s\n' "$t" "$rc" "$verdict" >> "$LOG"
}
export -f run_one
export GAME GODOT LOG

printf '%s\n' "${TESTS[@]}" | xargs -P "$JOBS" -I{} bash -c 'run_one "$@"' _ {}

echo "== ENet smoke pair (raw) ==" >> "$LOG"
timeout 60 $GODOT --headless --path "$GAME" res://tests/lan_host.tscn >> "$LOG" 2>&1 &
SMOKE_HOST=$!
sleep 2
timeout 60 $GODOT --headless --path "$GAME" res://tests/lan_client.tscn >> "$LOG" 2>&1
SMOKE_CLIENT=$?
wait $SMOKE_HOST; SMOKE_RC=$?
echo "smoke pair: host rc=$SMOKE_RC client rc=$SMOKE_CLIENT" >> "$LOG"

echo "== LAN arena pair (real two-process) ==" >> "$LOG"
timeout 90 $GODOT --headless --path "$GAME" res://tests/lan_host_game.tscn -- --clients 1 >> "$LOG" 2>&1 &
HOST_PID=$!
sleep 2   # TRAP: client must join early; creeps combat-lock mid-map after ~8 s
timeout 90 $GODOT --headless --path "$GAME" res://tests/lan_client_game.tscn -- --side 1 >> "$LOG" 2>&1
CLIENT_RC=$?
wait $HOST_PID; HOST_RC=$?
echo "arena pair: host rc=$HOST_RC client rc=$CLIENT_RC" >> "$LOG"

echo "== SUITE RUN DONE ==" >> "$LOG"
