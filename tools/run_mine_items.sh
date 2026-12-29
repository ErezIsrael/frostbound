#!/usr/bin/env bash
# Detached: (1) Z-Image gold-mine + item icons, (2) rembg crop/downscale into
# game/art/units/. The runner restores the GPU owner in its finally block.
#   setsid nohup ./run_mine_items.sh >> run_mine_items.log 2>&1 &
set -u
TOOLS="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$TOOLS")"
SRC="$ROOT/art_source"
PIPE="$(dirname "$ROOT")/cumfyui/asset_pipeline"
if [ ! -d "$PIPE" ]; then echo "!! asset pipeline not found at $PIPE"; exit 1; fi

echo "== phase 1: mine + item icons $(date) =="
cd "$PIPE"
python3 run_asset_pack.py "$TOOLS/anim_mine_items_pack.json" "$SRC" \
    || echo "!! generation had failures"

echo "== phase 2: make_sprites $(date) =="
cd "$TOOLS"
.venv/bin/python make_sprites.py \
    || echo "!! make_sprites had failures"

echo "== ALL DONE $(date) =="