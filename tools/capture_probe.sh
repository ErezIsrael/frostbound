#!/usr/bin/env bash
# Screenshot QA-gate driver (advisor #8). Runs the SSH-SAFE selftest poses on
# the laptop, pulls the shots back, and prints where they landed for review.
#
#   tools/capture_probe.sh            # base + unit3d + opening (ssh-safe)
#
# NOT covered here (documented, user-only): full-map overview and mid-lane
# clash — wide/edge camera poses HANG the laptop's session-0 GPU renderer when
# driven over ssh, so those two reads must come from the user's in-game F12
# (or their desktop session). See tools/QA-CAPTURES.md.
set -u
# Per-machine targets are env-configurable, NOT hardcoded (public-repo rule:
# no real LAN IPs / home paths). Set LAPTOP / GAME_DIR / UDIR for your box.
LAPTOP="${LAPTOP:-user@lan-host}"
KEY="${KEY:-$HOME/.ssh/id_ed25519}"
GAME_DIR="${GAME_DIR:-C:\\games\\<game>}"
UDIR="${UDIR:-AppData/Roaming/Godot/app_userdata/<project>}"
OUT="$(cd "$(dirname "$0")" && pwd)/captures"
mkdir -p "$OUT"

run_pose() { # $1=exe-arg  $2=remote-png  $3=local-name
    ssh -i "$KEY" -o BatchMode=yes "$LAPTOP" \
        "cd \"$GAME_DIR\" && start /wait frostbound.exe $1 >nul 2>&1" 2>/dev/null
    scp -i "$KEY" -o BatchMode=yes \
        "$LAPTOP:$UDIR/$2" "$OUT/$3" 2>/dev/null \
        && echo "got $OUT/$3" || echo "!! missing $2 (pose $1)"
}

# start /wait over ssh can die silently (documented trap); run synchronously.
echo "== QA capture probe $(date) =="
run_pose "--selftest"        selftest.png        qa_base.png
run_pose "--selftest-unit3d" selftest_unit3d.png qa_units.png
run_pose "--selftest-opening" selftest_opening.png qa_opening.png 2>/dev/null || true
echo
echo "Full-map + mid-lane clash: use the user's F12 (wide poses hang ssh GPU)."
echo "Shots in: $OUT"