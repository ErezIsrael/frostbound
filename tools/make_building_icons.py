#!/usr/bin/env python3
"""Procedural building icons for the icon-first command cards (advisor #4).

Draws simple, recognizable 64px glyphs (the on-disk downscale convention;
Button has no icon scale in Godot 4.8) on transparent backgrounds with PIL.
Open-source only; no GPU. Run: tools/.venv/bin/python tools/make_building_icons.py
"""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parent.parent / "game" / "art" / "icons"
S = 64
STONE = (150, 150, 160, 255)
STONE_D = (90, 92, 104, 255)
WOOD = (140, 100, 60, 255)
GOLD = (230, 190, 80, 255)
RED = (200, 80, 60, 255)
BLUE = (90, 140, 220, 255)
GREEN = (110, 180, 90, 255)


def new():
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)


def town_hall():
    im, d = new()
    d.rectangle([18, 26, 46, 56], fill=STONE)          # keep
    d.rectangle([14, 20, 50, 28], fill=STONE_D)        # crenel band
    for x in (16, 26, 36, 46):
        d.rectangle([x, 14, x + 4, 20], fill=STONE_D)
    d.rectangle([29, 40, 35, 56], fill=WOOD)           # door
    d.line([32, 6, 32, 14], fill=STONE_D, width=2)     # flag pole
    d.polygon([(32, 6), (44, 9), (32, 12)], fill=BLUE)
    return im


def farm():
    im, d = new()
    d.polygon([(14, 30), (32, 16), (50, 30)], fill=RED)   # roof
    d.rectangle([18, 30, 46, 54], fill=WOOD)              # barn
    d.rectangle([29, 38, 35, 54], fill=STONE_D)           # door
    d.line([20, 58, 20, 46], fill=GOLD, width=2)          # wheat
    d.line([44, 58, 44, 46], fill=GOLD, width=2)
    return im


def barracks():
    im, d = new()
    d.line([(16, 48), (48, 16)], fill=STONE, width=5)     # crossed swords
    d.line([(48, 48), (16, 16)], fill=STONE, width=5)
    d.line([(14, 40), (24, 50)], fill=WOOD, width=4)
    d.line([(50, 40), (40, 50)], fill=WOOD, width=4)
    return im


def tower():
    im, d = new()
    d.rectangle([24, 22, 40, 56], fill=STONE)             # shaft
    for x in (22, 30, 38):
        d.rectangle([x, 16, x + 4, 22], fill=STONE_D)    # crenels
    d.rectangle([28, 34, 36, 42], fill=STONE_D)           # window
    return im


def blacksmith():
    im, d = new()
    d.rectangle([18, 26, 46, 34], fill=STONE_D)           # anvil top
    d.polygon([(26, 34), (38, 34), (34, 46), (30, 46)], fill=STONE_D)
    d.rectangle([24, 46, 40, 52], fill=STONE_D)           # base
    d.line([(40, 14), (50, 24)], fill=WOOD, width=4)      # hammer
    d.rectangle([46, 10, 54, 18], fill=STONE)
    return im


def altar():
    im, d = new()
    d.polygon([(32, 10), (44, 30), (32, 50), (20, 30)], fill=BLUE)  # crystal
    d.polygon([(32, 16), (40, 30), (32, 44), (24, 30)],
              fill=(160, 200, 250, 255))
    d.rectangle([22, 52, 42, 56], fill=STONE_D)           # plinth
    return im


ICONS = {
    "town_hall": town_hall, "farm": farm, "barracks": barracks,
    "tower": tower, "blacksmith": blacksmith, "altar": altar,
}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, fn in ICONS.items():
        im = fn()
        im.save(OUT / ("building_%s.png" % name))
        print("wrote building_%s.png" % name)


if __name__ == "__main__":
    main()