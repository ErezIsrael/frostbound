#!/usr/bin/env python3
"""Generate HUD crest plates (chunk 6 insignia): heraldic shield + chevron.

Pure numpy/PIL — no GPU. Writes RGBA PNGs into game/art/ui/.

Usage: python3 make_hud_art.py   (from gaming/tools/)
"""
import os

import numpy as np
from PIL import Image, ImageDraw

SIZE = 128
ROOT = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(ROOT, "..", "game", "art", "ui")


def crest(field: tuple, chevron: tuple) -> Image.Image:
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # Shield outline: rounded top corners, pointed bottom.
    pts = [(14, 10), (114, 10), (114, 62), (64, 120), (14, 62)]
    d.polygon(pts, fill=field + (255,), outline=(20, 16, 8, 255))
    # Chevron band.
    d.polygon([(20, 46), (64, 78), (108, 46), (108, 60), (64, 92), (20, 60)],
              fill=chevron + (255,))
    # Top band highlight.
    d.rectangle((20, 16, 108, 24), fill=chevron + (180,))
    return img


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    rng = np.random.default_rng(7)
    crest((38, 78, 168), (208, 214, 224)).save(os.path.join(OUT_DIR, "crest_ally.png"))
    crest((152, 42, 34), (32, 26, 24)).save(os.path.join(OUT_DIR, "crest_enemy.png"))
    print("wrote crest_ally.png + crest_enemy.png")


if __name__ == "__main__":
    main()