#!/usr/bin/env bash
# Detached 3-phase chain: (1) Z-Image building reference images (plain-bg
# 3/4 view — TRELLIS2 input-quality rule), (2) TRELLIS2 image->3D per
# building, (3) headless-Blender decimate into art/models3d/ where the game
# loads them. Each GPU phase hands the GPU to ComfyUI and restores the GPU
# owner in its finally block. Run detached from this directory:
#   setsid nohup ./run_buildings3d.sh >> run_buildings3d.log 2>&1 &
set -u
TOOLS="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$TOOLS")"
GAME="$ROOT/game"
SRC="$ROOT/art_source"
PIPE="$(dirname "$ROOT")/cumfyui/asset_pipeline"
BLENDER="${BLENDER:-$HOME/blender/blender}"
if [ ! -d "$PIPE" ]; then echo "!! asset pipeline not found at $PIPE"; exit 1; fi

echo "== phase 1: building ref images $(date) =="
cd "$PIPE"
python3 run_asset_pack.py "$TOOLS/anim_buildings_ref.json" "$SRC" \
    || echo "!! ref image run had failures"

echo "== phase 2: TRELLIS2 image->3d $(date) =="
cd "$TOOLS"
python3 run_3d_buildings.py --pack buildings3d.json --run \
    || echo "!! trellis2 run had failures"

echo "== phase 3: decimate -> models3d $(date) =="
mkdir -p "$GAME/art/models3d"
for name in town_hall farm barracks tower blacksmith altar; do
    src="$GAME/art/buildings_3d/$name.glb"
    dst="$GAME/art/models3d/$name.glb"
    if [ -f "$src" ]; then
        "$BLENDER" --background --python "$TOOLS/decimate_glb.py" -- "$src" "$dst" 0.05 \
            && echo "decimated $name"
    else
        echo "!! missing $src — skip $name"
    fi
done

echo "== ALL DONE $(date) =="