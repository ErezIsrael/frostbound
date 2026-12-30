#!/usr/bin/env bash
# Detached: (1) Z-Image clean 3/4 refs for soldier/worker/creep, (2) TRELLIS2
# image->3D for those + the existing hero ref, (3) decimate into models3d/.
#   setsid nohup ./run_units3d.sh >> run_units3d.log 2>&1 &
set -u
TOOLS="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$TOOLS")"
SRC="$ROOT/art_source"
GAME="$ROOT/game"
PIPE="$(dirname "$ROOT")/cumfyui/asset_pipeline"
BLENDER="${BLENDER:-$HOME/blender/blender}"
if [ ! -d "$PIPE" ]; then echo "!! asset pipeline not found at $PIPE"; exit 1; fi

echo "== phase 1: unit refs $(date) =="
cd "$PIPE"
python3 run_asset_pack.py "$TOOLS/anim_units3d_ref.json" "$SRC" \
    || echo "!! ref run had failures"

echo "== phase 2: TRELLIS2 $(date) =="
cd "$TOOLS"
python3 run_3d_buildings.py --pack units3d.json --run \
    || echo "!! trellis2 run had failures"

echo "== phase 3: decimate $(date) =="
for name in soldier worker creep hero_frost; do
    src="$GAME/art/models3d/$name.glb"
    if [ -f "$src" ]; then
        "$BLENDER" --background --python "$TOOLS/decimate_glb.py" -- "$src" "$src" 0.05 \
            && echo "decimated $name"
    else
        echo "!! missing $src"
    fi
done
echo "== ALL DONE $(date) =="
