#!/usr/bin/env bash
# Detached: (1) generate a clean A-pose 3/4 reference image of the frost hero,
# (2) feed it through TRELLIS2 image->3D. One log, two GPU phases.
#   setsid nohup ./run_hero3d_v2.sh >> run_hero3d_v2.log 2>&1 &
set -u
TOOLS="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$TOOLS")"
PIPE="$(dirname "$ROOT")/cumfyui/asset_pipeline"
if [ ! -d "$PIPE" ]; then echo "!! asset pipeline not found at $PIPE"; exit 1; fi
echo "== ref image $(date) =="
cd "$PIPE"
python3 run_asset_pack.py "$TOOLS/anim_hero_ref.json" "$ROOT/art_source" \
    || echo "!! ref image run had failures"
echo "== trellis2 3d $(date) =="
cd "$TOOLS"
python3 run_3d_buildings.py --pack anim_hero3d_test.json --run
echo "== ALL DONE $(date) =="