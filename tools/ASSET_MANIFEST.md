# Asset manifest — provenance & licenses

One row per asset family: what generated it, from which seed/job, how it was
processed, and under which license it may ship. House rule: **open-source-only
stack** — generated assets from open models are fine; closed-source code or
third-party-installed binaries never enter the project. Update this file
whenever a new asset family lands in `game/art/`.

## Licenses of the tools involved

| Tool | License | Ships in the game? |
|---|---|---|
| Z-Image / Z-Image Turbo (Tongyi-MAI) | Apache-2.0 | No — generator only |
| TRELLIS.2 (Microsoft) | MIT (repo deps nvdiffrast/nvdiffrec carry their own terms) | No — generator only |
| ComfyUI | GPL-3.0 | No — pipeline tool only |
| rembg / U²-Net | MIT | No — pipeline tool only |
| Blender (headless decimate/render) | GPL | No — pipeline tool only |
| Mixamo clips (Adobe) | Adobe terms: royalty-free to USE in games, **not** redistributable as standalone assets | Rig GLBs are gitignored and never exported; if a future build ever bundles Mixamo-derived data, re-check Adobe's terms first |

## 2D art (Z-Image Turbo via ComfyUI → `make_sprites.py` / `make_animation.py`)

Raw generations live in `art_source/<category>/` (1024², dark bg); processed
RGBA sprites land in `game/art/<category>/`. Seeds are fixed per pack so any
generation is reproducible.

| Pack (tools/*.json) | Seeds | Output |
|---|---|---|
| `anim_units_pack.json` | 616161-636163, 717171-737173 | soldier / hero sheets (walk 6f, idle 4f, attack 5f) |
| `anim_worker.json` | 424242, 515151 | worker walk + idle sheets |
| `anim_deco_pack.json` | 474747, 585858 | creep + tree sprites |
| `anim_mine_items_pack.json` | 818181-868686 | gold mine + 4 item sprites |
| `anim_icons_pack.json` | 717171-767676 | ability icons (36 px downscaled for export) |
| `anim_hero_ref.json` | 313131 | A-pose reference image for the 3D hero pass |
| `anim_buildings_ref.json` | 616161-666666 | 3/4-view reference images for TRELLIS.2 |
| `anim_ornaments_ref.json` | 717171-757575 | ornament reference images |
| `anim_rocks_ref.json` | 818181-838383 | rock reference images |
| `anim_units3d_ref.json` | 919191-939393 | unit reference images |
| `anim_units3d_bright.json` | 919191-939393 | BRIGHT-variant unit refs (soldier/worker/creep; saturated/high-contrast palette, plain-bg 3/4 view — the TRELLIS2 input-quality rule) |
| `anim_hero_bright.json` | 616161 | BRIGHT hero ref (hero_frost frost knight, A-pose; same input-quality rule) |
| `hero3d_bright.json` | — | hero TRELLIS2 driver (hero_frost.png -> art/units3d_bright/hero_frost.glb; run_hero_bright.sh decimates into models3d, same filename → no code change) |
| `anim_units_detail_ref.json` | — | DETAIL-variant unit refs (soldier/worker/creep; visible faces/hands, painted heraldry, per-unit color accents instead of uniform team color — same input-quality rule) |
| `anim_townhall_palette.json` | 737373 | Town-hall palette ref (sandstone/bone masonry + dark basalt trim + teal Warden-glow seams, no ice/snow/blue crystal — same input-quality rule) |
| `townhall_palette.json` | — | Town-hall TRELLIS2 driver (town_hall.png -> art/townhall_palette/town_hall.glb; run_townhall_palette.sh decimates into models3d, same filename → no code change) |

## 3D art (TRELLIS.2 image-to-3D → headless Blender decimate)

Refs above feed TRELLIS.2; output GLBs are decimated (0.05-0.08 ratio) into
`game/art/models3d/` and loaded by `visuals.gd`. Jobs: `buildings3d.json`
(6 building kinds), `ornaments3d.json` (5 props), `rocks3d.json`
(boulder/rock/pebbles), `units3d.json` (4), `units3d_bright.json` (3 — bright art-regen of soldier/worker/creep over the SAME models3d filenames, 12-28, no code change), `hero3d_bright.json` (1 — bright hero over the SAME models3d filename hero_frost.glb, 12-29, no code change), `units_detail.json` (3 — detail art-regen of soldier/worker/creep over the SAME models3d filenames, 12-29, no code change), `townhall_palette.json` (1 — sandstone/basalt/teal town-hall palette over the SAME models3d filename town_hall.glb, 12-30, no code change), hero volume (1). TRELLIS.2 GLB
textures are EMBEDDED — sidecar `*_Image_*.png` are converter leftovers,
gitignored, never shipped.

## Procedural art (own code, no external license)

`make_ground.py` (tileable ground), `make_deco.py` (trees/rocks/grass/
flowers/crate/tent), `make_hud_art.py` (crests), `make_fx_sprites.py`,
`make_path_tiles.py` — pure numpy, deterministic.

## Rules

- No reference-game company names, art, or assets anywhere (public-repo rule).
- Verify rendered size on the target GPU before shipping any rigged GLB
  (FBX pipelines carry scale inconsistencies — a ~200x incident happened).
- Every new pack gets a row here before the gate push that carries it.
