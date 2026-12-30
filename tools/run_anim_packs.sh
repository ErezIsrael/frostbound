#!/usr/bin/env bash
# DETACHED GPU run: soldier + both hero kits' animation frames (45 images,
# one GPU pass). Fire it detached when the GPU is shared with other services:
#   setsid nohup ./run_anim_packs.sh >> run_anim_packs.log 2>&1 &
# The runner restores the GPU owner automatically when done.
set -u
TOOLS="$(cd "$(dirname "$0")" && pwd)"
SRC="$TOOLS/../art_source"
PIPE="$(dirname "$TOOLS")/../cumfyui/asset_pipeline"
if [ ! -d "$PIPE" ]; then echo "!! asset pipeline not found at $PIPE"; exit 1; fi

echo "== GPU pack run: $(date) =="
python3 "$PIPE/run_asset_pack.py" "$TOOLS/anim_units_pack.json" "$SRC" \
    || echo "!! pack run reported failures — check frames before assembling"

echo "== assembling sheets =="
declare -a JOBS=(
    "soldier_walk soldier walk"
    "soldier_idle soldier idle"
    "soldier_attack soldier attack"
    "hero_frost_walk hero_frost walk"
    "hero_frost_idle hero_frost idle"
    "hero_frost_attack hero_frost attack"
    "hero_storm_walk hero_storm walk"
    "hero_storm_idle hero_storm idle"
    "hero_storm_attack hero_storm attack"
)
for job in "${JOBS[@]}"; do
    # shellcheck disable=SC2086
    set -- $job
    "$TOOLS/.venv/bin/python" "$TOOLS/make_animation.py" "$SRC/$1" "$2" "$3" --height 256 \
        || echo "!! assembly failed for $1"
done
echo "== ALL DONE $(date) — register the sheets in scripts/unit_animations.gd =="