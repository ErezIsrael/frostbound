#!/usr/bin/env bash
# Detached 3-phase chain for the R3 ornament props (richness pass):
#   (1) Z-Image ornament reference images (plain-bg 3/4 view — the
#       TRELLIS2 input-quality rule),
#   (2) TRELLIS2 image->3D per ornament (run_3d_buildings.py --pack
#       ornaments3d.json --run; OUT_DIR is hardcoded to art/buildings_3d,
#       ornaments coexist with buildings by distinct name),
#   (3) headless-Blender decimate into game/art/models3d/<name>.glb where
#       the game loads them.
# Each GPU phase hands the GPU to ComfyUI and restores the GPU owner in its
# finally block. Run detached (gpu_job_watch fire wraps this):
#   setsid nohup ./run_ornaments3d.sh >> run_ornaments3d.log 2>&1 &
set -u
TOOLS="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$TOOLS")"
GAME="$ROOT/game"
SRC="$ROOT/art_source"
PIPE="$(dirname "$ROOT")/cumfyui/asset_pipeline"
BLENDER="${BLENDER:-$HOME/blender/blender}"
if [ ! -d "$PIPE" ]; then echo "!! asset pipeline not found at $PIPE"; exit 1; fi

echo "== phase 1: ornament ref images $(date) =="
cd "$PIPE"
python3 run_asset_pack.py "$TOOLS/anim_ornaments_ref.json" "$SRC" \
    || echo "!! ref image run had failures"

echo "== phase 2: TRELLIS2 image->3d $(date) =="
cd "$TOOLS"
python3 run_3d_buildings.py --pack ornaments3d.json --run \
    || echo "!! trellis2 run had failures"

echo "== phase 3: decimate -> models3d $(date) =="
mkdir -p "$GAME/art/models3d"
for name in warden_crystal ruin_fragment statue fountain banner_pole; do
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
