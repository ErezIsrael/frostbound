#!/usr/bin/env python3
"""Assemble generated animation frames into a horizontal sprite sheet.

Input : a folder of frame images (sorted by filename), e.g. frame_000.png ...
        Frames come from a generated clip (extract with ffmpeg) or from a
        multi-frame image generation. One folder per animation state.
Output: game/art/anim/<type>/<state>.png — every frame background-removed
        (rembg/U²-Net), cropped to a COMMON bounding box so figures align,
        bottom-aligned (feet on the ground), and laid out side by side as an
        N-frame horizontal strip the game plays via Sprite3D.hframes.

Usage:
  .venv/bin/python make_animation.py <frames_dir> <type> <state> [--height N]
Example:
  .venv/bin/python make_animation.py clips/worker_walk worker walk --height 256

--height N rescales every frame to N px tall (aspect kept) BEFORE layout. Use
the same N as the unit's static sprite (256 for units, 512 for buildings) so
the in-game Sprite3D pixel_size renders the sheet at the correct world size.

After it runs, register the sheet in game/scripts/unit_animations.gd, e.g.:
  "worker": {"walk": {"sheet": "res://art/anim/worker/walk.png",
                      "frames": 8, "fps": 10.0, "loop": true}},
"""
import glob
import os
import sys


def _parse_height(argv):
    if "--height" in argv:
        i = argv.index("--height")
        return int(argv[i + 1]), [a for j, a in enumerate(argv) if j not in (i, i + 1)]
    return 0, argv

import numpy as np
from PIL import Image
from rembg import new_session, remove

ROOT = os.path.dirname(os.path.abspath(__file__))
OUT_ROOT = os.path.join(ROOT, "..", "game", "art", "anim")


def main() -> None:
    if len(sys.argv) < 4:
        print(__doc__)
        sys.exit(1)
    target_h, rest = _parse_height(sys.argv[1:])
    frames_dir, utype, state = rest[0], rest[1], rest[2]

    paths = sorted(
        glob.glob(os.path.join(frames_dir, "*.png"))
        + glob.glob(os.path.join(frames_dir, "*.jpg"))
        + glob.glob(os.path.join(frames_dir, "*.jpeg"))
    )
    if not paths:
        print(f"!! no frame images in {frames_dir}")
        sys.exit(1)

    session = new_session("u2net")

    # 1) Background-remove + crop each frame.
    cutouts = []
    for p in paths:
        im = Image.open(p).convert("RGB")
        out = remove(im, session=session)
        alpha = np.asarray(out.getchannel("A"))
        bbox = Image.fromarray((alpha > 16).astype(np.uint8) * 255, "L").getbbox()
        if bbox is None:
            print(f"   (warn: {os.path.basename(p)} has no subject, keeping full frame)")
            cutouts.append(im.convert("RGBA"))
        else:
            l, t, r, b = bbox
            cutouts.append(out.crop((l, t, r, b)))

    # 1b) Optionally rescale each frame to a common height (match the static
    #     sprite so the game's pixel_size renders the sheet correctly).
    if target_h > 0:
        scaled = []
        for c in cutouts:
            s = target_h / c.height
            scaled.append(c.resize((max(1, round(c.width * s)), target_h), Image.LANCZOS))
        cutouts = scaled

    # 2) Common cell size so every frame aligns in the strip.
    cell_w = max(c.width for c in cutouts)
    cell_h = max(c.height for c in cutouts)

    # 3) Lay out horizontally, each centered + bottom-aligned.
    n = len(cutouts)
    sheet = Image.new("RGBA", (cell_w * n, cell_h), (0, 0, 0, 0))
    for i, c in enumerate(cutouts):
        x = i * cell_w + (cell_w - c.width) // 2
        y = cell_h - c.height  # bottom-align: feet stay on the ground line
        sheet.paste(c, (x, y), c)

    out_dir = os.path.join(OUT_ROOT, utype)
    os.makedirs(out_dir, exist_ok=True)
    out_path = os.path.join(out_dir, f"{state}.png")
    sheet.save(out_path)

    print(
        f"wrote {os.path.normpath(out_path)}: {n} frames @ {cell_w}x{cell_h}, "
        f"sheet {sheet.width}x{sheet.height}"
    )
    print(
        f'\nregister in unit_animations.gd:\n'
        f'  "{utype}": {{"{state}": {{"sheet": "res://art/anim/{utype}/{state}.png", '
        f'"frames": {n}, "fps": <F>, "loop": <true/false>}}}},'
    )


if __name__ == "__main__":
    main()