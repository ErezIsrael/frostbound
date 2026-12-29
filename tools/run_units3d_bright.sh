#!/usr/bin/env bash
# Detached 3-phase chain (mirrors run_buildings3d.sh): (1) Z-Image BRIGHT
# unit reference images (plain-bg 3/4 view — TRELLIS2 input-quality rule,
# saturated/high-contrast palette so the meshes don't come out muddy),
# (2) TRELLIS2 image->3D per unit into art/units3d_bright/ (intermediate),
# (3) headless-Blender decimate @0.05 into art/models3d/ under the SAME
# filenames (soldier/worker/creep), so unit.gd/visuals.gd need no change.
# Each GPU phase hands the GPU to ComfyUI and restores the owner in finally.
# Run detached:  setsid nohup ./run_units3d_bright.sh >> run_units3d_bright.log 2>&1 &
set -u
TOOLS="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$TOOLS")"
GAME="$ROOT/game"
SRC="$ROOT/art_source"
PIPE="$(dirname "$ROOT")/cumfyui/asset_pipeline"
BLENDER="${BLENDER:-$HOME/blender/blender}"
if [ ! -d "$PIPE" ]; then echo "!! asset pipeline not found at $PIPE"; exit 1; fi

echo "== phase 1: bright unit ref images $(date) =="
cd "$PIPE"
python3 run_asset_pack.py "$TOOLS/anim_units3d_bright.json" "$SRC" \
    || echo "!! ref image run had failures"

echo "== phase 2: TRELLIS2 image->3d $(date) =="
cd "$TOOLS"
python3 run_3d_buildings.py --pack units3d_bright.json --run \
    || echo "!! trellis2 run had failures"

echo "== phase 3: decimate -> models3d $(date) =="
mkdir -p "$GAME/art/models3d"
for name in soldier worker creep; do
    src="$GAME/art/units3d_bright/$name.glb"
    dst="$GAME/art/models3d/$name.glb"
    if [ -f "$src" ]; then
        "$BLENDER" --background --python "$TOOLS/decimate_glb.py" -- "$src" "$dst" 0.05 \
            && echo "decimated $name"
    else
        echo "!! missing $src — skip $name"
    fi
done

echo "== ALL DONE $(date) =="