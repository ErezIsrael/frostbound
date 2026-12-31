#!/usr/bin/env bash
# Detached 3-phase HERO bright chain (mirrors run_units3d_bright.sh, hero-only):
# (1) Z-Image bright hero ref, (2) TRELLIS2 -> art/units3d_bright/hero_frost.glb,
# (3) decimate @0.05 -> art/models3d/hero_frost.glb (same filename, no code change).
# Run detached:  setsid nohup ./run_hero_bright.sh >> run_hero_bright.log 2>&1 &
set -u
TOOLS="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$TOOLS")"
GAME="$ROOT/game"
SRC="$ROOT/art_source"
PIPE="$(dirname "$ROOT")/cumfyui/asset_pipeline"
BLENDER="${BLENDER:-$HOME/blender/blender}"
if [ ! -d "$PIPE" ]; then echo "!! asset pipeline not found at $PIPE"; exit 1; fi

echo "== phase 1: bright hero ref $(date) =="
cd "$PIPE"
python3 run_asset_pack.py "$TOOLS/anim_hero_bright.json" "$SRC" \
    || echo "!! ref image run had failures"

echo "== phase 2: TRELLIS2 hero image->3d $(date) =="
cd "$TOOLS"
python3 run_3d_buildings.py --pack hero3d_bright.json --run \
    || echo "!! trellis2 run had failures"

echo "== phase 3: decimate -> models3d/hero_frost $(date) =="
mkdir -p "$GAME/art/models3d"
src="$GAME/art/units3d_bright/hero_frost.glb"
dst="$GAME/art/models3d/hero_frost.glb"
if [ -f "$src" ]; then
    "$BLENDER" --background --python "$TOOLS/decimate_glb.py" -- "$src" "$dst" 0.05 \
        && echo "decimated hero_frost"
else
    echo "!! missing $src — skip hero_frost"
fi

echo "== ALL DONE $(date) =="