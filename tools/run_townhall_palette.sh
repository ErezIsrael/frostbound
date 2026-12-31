#!/usr/bin/env bash
# Detached 3-phase TOWN-HALL palette chain (mirrors run_hero_bright.sh,
# single asset): (1) Z-Image sandstone/basalt/teal ref, (2) TRELLIS2 ->
# art/townhall_palette/town_hall.glb, (3) decimate @0.05 ->
# art/models3d/town_hall.glb (same filename, no code change).
# Run detached via gpu_job_watch.sh fire (never ad-hoc mid-chat).
set -u
TOOLS="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$TOOLS")"
GAME="$ROOT/game"
SRC="$ROOT/art_source"
PIPE="$(dirname "$ROOT")/cumfyui/asset_pipeline"
BLENDER="${BLENDER:-$HOME/blender/blender}"
if [ ! -d "$PIPE" ]; then echo "!! asset pipeline not found at $PIPE"; exit 1; fi

echo "== phase 1: town-hall palette ref $(date) =="
cd "$PIPE"
python3 run_asset_pack.py "$TOOLS/anim_townhall_palette.json" "$SRC" \
    || echo "!! ref image run had failures"

echo "== phase 2: TRELLIS2 town_hall image->3d $(date) =="
cd "$TOOLS"
python3 run_3d_buildings.py --pack townhall_palette.json --run \
    || echo "!! trellis2 run had failures"

echo "== phase 3: decimate -> models3d/town_hall $(date) =="
mkdir -p "$GAME/art/models3d"
src="$GAME/art/townhall_palette/town_hall.glb"
dst="$GAME/art/models3d/town_hall.glb"
if [ -f "$src" ]; then
    "$BLENDER" --background --python "$TOOLS/decimate_glb.py" -- "$src" "$dst" 0.05 \
        && echo "decimated town_hall"
else
    echo "!! missing $src — skip town_hall"
fi

echo "== ALL DONE $(date) =="