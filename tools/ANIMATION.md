# Frostbound — sprite animation workflow

How the 2.5D "animate the current sprites" path works. **The framework, tool,
and headless test are built and passing** (`scripts/unit_animations.gd`,
`scripts/unit.gd`, `tools/make_animation.py`, `tests/anim_test.tscn`). What's
left is *generating the actual frames*, which needs a ComfyUI machine with a
spare GPU. Frame generation is a deliberate, detached step on the render
machine (see the caveats below) — never fired blindly.

## How playback works (already live)

`unit.gd` picks an animation from game state every frame and plays it from a
horizontal sprite sheet via `Sprite3D.hframes`:

- in attack range of a target → **attack** (plays once, holds last frame)
- actually moving → **walk** (loops)
- otherwise → **idle** (loops)

A unit type/state with **no entry** in `unit_animations.gd` falls back to the
static sprite + the procedural bob/breath/pulse — so shipping an empty table
regresses nothing. The table is keyed by unit type:

```gdscript
"worker": {
    "idle":   {"sheet": "res://art/anim/worker/idle.png",   "frames": 4, "fps": 6.0,  "loop": true},
    "walk":   {"sheet": "res://art/anim/worker/walk.png",   "frames": 8, "fps": 10.0, "loop": true},
    "attack": {"sheet": "res://art/anim/worker/attack.png", "frames": 5, "fps": 9.0,  "loop": false},
},
```

## Generating the frames

Two routes, in order of preference. Both produce a folder of frame images per
state; `make_animation.py` assembles + background-removes them.

### Route 1 — image-to-video on the render machine (best temporal consistency)
A ComfyUI machine with video models (**LTX-2.5 / joyLTX / H3**) can take a
unit's sprite as the first frame and generate a short in-place cycle:

1. Run the video generation **detached** on the render machine (when the GPU
   is shared with other services, hand it over for the run and restore the
   GPU owner when done).
2. Extract frames from the clip:
   `ffmpeg -i clip.mp4 -vf "select='not(mod(n,2))'" -vsync vfr frames/worker_walk/frame_%03d.png`
   (every 2nd frame → ~8–12 frames for a 2 s clip; trim to a clean loop.)
3. Assemble (from the repo's `tools/` directory):
   `.venv/bin/python make_animation.py frames/worker_walk worker walk`
4. Register the sheet in `unit_animations.gd` (the tool prints the exact line).

### Route 2 — multi-frame Z-Image (no video model needed)
Generate N poses per unit with a Z-Image asset-pack runner (part of the asset
pipeline, kept outside this repo; `tools/run_anim_packs.sh` shows how the
generated frames are assembled here). Consistency is the risk: keep the
**same seed**, add a fixed pose/angle clause per frame, and expect to curate.
Use the same style prefix as the starter pack.

## Prompt templates (append to the starter style_prefix)

- **walk:** `full-body side-view game unit, walking in place, mid-stride, alternating legs, arms swinging, consistent character design, plain dark background, no camera motion`
- **idle:** `full-body side-view game unit, standing idle, subtle breathing, slight weight shift, consistent character design, plain dark background`
- **attack:** `full-body side-view game unit, swinging weapon in an attack, wind-up to strike, consistent character design, plain dark background`

Per unit, swap the subject to match its existing sprite (worker dwarf, footman,
frostwarden hero, …) so the animation matches the art already generated.

## Caveats

- **Consistency** is the hard part. Video (Route 1) keeps the character stable;
  multi-frame image gen (Route 2) drifts unless seeded + curated.
- **Loopability:** generate a few extra frames and trim so frame 0 ≈ frame N.
- **VRAM:** video models are heavy — don't run them while other GPU services
  need the card.
- **Headless machines can't show results** — eyeball every assembled sheet on
  a machine with a display before registering it.
- If video/multi-frame frames look bad, the honest fallback is the **CC0 rigged
  pack** route (Quaternius/Kenney) — real 3D, real animations, at the cost of
  the painterly style.

## Current status

- Framework + tool + test: **done, headless-verified** (`anim_test.tscn` PASS).
- `unit_animations.ANIM`: **worker idle (4f) + walk (6f) registered** — frames generated via Z-Image (`anim_worker.json`, same-seed strategy), assembled with `make_animation.py --height 256`, verified in the real scene tree (walk plays while moving).
- GPU frame generation: **worker done** (10/10 frames, good consistency). For other units, copy `anim_worker.json` and swap the character description. H3 image-to-video (`PK_MiniMaxH3Combined`, takes a first_frame) is the upgrade path for cleaner limb motion — needs a dedicated runner.