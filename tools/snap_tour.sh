#!/usr/bin/env bash
# Autonomous screenshot tour: run the game's --selftest-tour on a target
# machine (cycles fixed camera poses, saves user://tour_*.png), then pull the
# shots back so the agent can review the game WITHOUT the user F12-ing.
# Per-machine targets are env-configurable (no real IPs/paths committed).
#   LAPTOP=user@host GAME_DIR=... UDIDIR=... tools/snap_tour.sh [outdir]
set -u
LAPTOP="${LAPTOP:-user@lan-host}"
KEY="${KEY:-$HOME/.ssh/id_ed25519}"
GAME_DIR="${GAME_DIR:-C:\\games\\<game>}"
UDIDIR="${UDIDIR:-AppData/Roaming/Godot/app_userdata/<project>}"
OUT="${1:-/tmp/tour}"
mkdir -p "$OUT"
echo "== tour on $LAPTOP =="
ssh -i "$KEY" -o BatchMode=yes "$LAPTOP" \
    "cd /d \"$GAME_DIR\\export\" && frostbound.exe --selftest-tour" 2>/dev/null
scp -i "$KEY" -o BatchMode=yes "$LAPTOP:$UDIDIR/tour_*.png" "$OUT/" 2>/dev/null
ls -la "$OUT"/tour_*.png 2>/dev/null | awk '{print $9, $5}'
echo "shots in $OUT"