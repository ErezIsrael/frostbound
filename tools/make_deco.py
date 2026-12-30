#!/usr/bin/env python3
"""Generate the small deco sprites (grass tuft, rock) for prop scatter.

Pure numpy/PIL — no GPU. Writes RGBA PNGs with transparent backgrounds into
game/art/units/ so Visuals can billboard them like the other unit art.

Usage: python3 make_deco.py   (from gaming/tools/)
"""
import os

import numpy as np
from PIL import Image, ImageFilter

SIZE = 256
ROOT = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(ROOT, "..", "game", "art", "units")


def grass_tuft(rng) -> Image.Image:
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    px = img.load()
    # A fan of blades from the base centre.
    for blade in range(26):
        angle = rng.uniform(-1.25, 1.25)          # radians from vertical
        length = rng.uniform(70, 150)
        lean = rng.uniform(0.2, 0.6)
        x0 = SIZE / 2 + rng.uniform(-14, 14)
        y0 = SIZE - 12
        shade = rng.uniform(0.75, 1.15)
        r = int(70 * shade)
        g = int(150 * shade)
        b = int(50 * shade)
        for t in range(int(length)):
            f = t / length
            x = x0 + np.sin(angle) * lean * t + rng.uniform(-1.5, 1.5)
            y = y0 - np.cos(angle) * t
            w = max(1, int(3 * (1.0 - f)))
            for dx in range(-w // 2, w // 2 + 1):
                xi = int(x) + dx
                yi = int(y)
                if 0 <= xi < SIZE and 0 <= yi < SIZE:
                    alpha = int(255 * (1.0 - f * 0.55))
                    px[xi, yi] = (r, g, b, alpha)
    return img.filter(ImageFilter.GaussianBlur(0.6))


def rock(rng) -> Image.Image:
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    px = img.load()
    # Irregular boulder polygon: radius varies with angle + noise.
    cx, cy = SIZE / 2, SIZE * 0.62
    pts = []
    for i in range(14):
        a = i / 14 * 2 * np.pi
        rad = rng.uniform(52, 86) * (0.8 if np.sin(a) < 0 else 1.0)
        pts.append((cx + np.cos(a) * rad, cy + np.sin(a) * rad * 0.72))
    for y in range(SIZE):
        for x in range(SIZE):
            # Point-in-polygon (crossing number).
            inside = False
            j = len(pts) - 1
            for i in range(len(pts)):
                xi, yi = pts[i]
                xj, yj = pts[j]
                if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
                    inside = not inside
                j = i
            if not inside:
                continue
            # Shade: lighter top-left, darker bottom-right + speckle.
            shade = 1.0 - (x / SIZE * 0.25 + (y - cy + 80) / SIZE * 0.35)
            shade += rng.uniform(-0.08, 0.08)
            r = int(120 * shade)
            g = int(122 * shade)
            b = int(128 * shade)
            px[x, y] = (r, g, b, 255)
    return img.filter(ImageFilter.GaussianBlur(0.8))


def flowers(rng) -> Image.Image:
    """A small wildflower cluster: green stems with warm-colored petal dots."""
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    px = img.load()
    palette = [(235, 230, 210), (240, 200, 80), (225, 130, 160), (190, 90, 120)]
    for stem in range(9):
        x0 = SIZE / 2 + rng.uniform(-60, 60)
        y0 = SIZE - 8
        length = rng.uniform(60, 130)
        lean = rng.uniform(-0.35, 0.35)
        for t in range(int(length)):
            f = t / length
            xi = int(x0 + lean * t)
            yi = int(y0 - t)
            if 0 <= xi < SIZE and 0 <= yi < SIZE:
                g = int(120 + 60 * (1 - f))
                px[xi, yi] = (g // 2, g, g // 3, 255)
        hx = int(x0 + lean * length)
        hy = int(y0 - length)
        col = palette[int(rng.integers(0, len(palette)))]
        for _ in range(int(rng.integers(3, 6))):
            dx, dy = rng.uniform(-7, 7), rng.uniform(-7, 7)
            for oy in range(-2, 3):
                for ox in range(-2, 3):
                    xi, yi = hx + int(dx) + ox, hy + int(dy) + oy
                    if 0 <= xi < SIZE and 0 <= yi < SIZE:
                        px[xi, yi] = (col[0], col[1], col[2], 255)
    return img.filter(ImageFilter.GaussianBlur(0.5))


def crate(rng) -> Image.Image:
    """Wooden supply crate: plank faces + edge trim (chunk 5 plaza props)."""
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    px = img.load()
    x0, y0 = SIZE * 0.22, SIZE * 0.35
    x1, y1 = SIZE * 0.78, SIZE * 0.92
    for y in range(int(y0), int(y1)):
        for x in range(int(x0), int(x1)):
            shade = 0.9 + 0.2 * rng.uniform(-0.5, 0.5)
            # horizontal plank lines
            if (y - y0) % 14 < 2:
                shade *= 0.7
            px[x, y] = (int(150 * shade), int(110 * shade), int(70 * shade), 255)
    for x in range(int(x0), int(x1)):
        for y in list(range(int(y0), int(y0) + 4)) + list(range(int(y1) - 4, int(y1))):
            px[x, y] = (90, 65, 40, 255)
    return img.filter(ImageFilter.GaussianBlur(0.5))


def tent(rng) -> Image.Image:
    """Canvas field tent: triangle with a dark door slit (chunk 5)."""
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    px = img.load()
    apex = (SIZE * 0.5, SIZE * 0.18)
    base_y = SIZE * 0.9
    for y in range(int(apex[1]), int(base_y)):
        f = (y - apex[1]) / (base_y - apex[1])
        half = f * SIZE * 0.36
        for x in range(int(SIZE * 0.5 - half), int(SIZE * 0.5 + half)):
            shade = 0.85 + 0.3 * (1 - f) + rng.uniform(-0.06, 0.06)
            px[x, y] = (int(190 * shade), int(175 * shade), int(140 * shade), 255)
    # door slit
    for y in range(int(base_y - 40), int(base_y)):
        for x in range(int(SIZE * 0.47), int(SIZE * 0.53)):
            px[x, y] = (70, 60, 45, 255)
    return img.filter(ImageFilter.GaussianBlur(0.5))


def bush(rng) -> Image.Image:
    """A rounded leafy shrub: overlapping dark-green blobs, lighter on top
    (R2 density — jungle ground cover, smaller/denser than a tree)."""
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    px = img.load()
    cx, cy = SIZE / 2, SIZE * 0.64
    blobs = []
    for _ in range(int(rng.integers(5, 8))):
        blobs.append((cx + rng.uniform(-44, 44), cy + rng.uniform(-28, 16),
                      rng.uniform(26, 46)))
    top = cy - 52
    for y in range(SIZE):
        for x in range(SIZE):
            best = 0.0
            for (bx, by, rad) in blobs:
                d = np.hypot(x - bx, y - by)
                if d < rad:
                    best = max(best, 1.0 - d / rad)
            if best <= 0.0:
                continue
            shade = 0.5 + 0.55 * best + rng.uniform(-0.06, 0.06)
            shade *= 1.0 - max(0.0, (y - top)) / SIZE * 0.32
            px[x, y] = (int(46 * shade), int(106 * shade), int(44 * shade), 255)
    return img.filter(ImageFilter.GaussianBlur(0.8))


def log(rng) -> Image.Image:
    """A fallen log: horizontal bark cylinder, lighter cut end with rings
    (R2 — jungle-floor detail)."""
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    px = img.load()
    y0, y1 = SIZE * 0.44, SIZE * 0.70
    x0, x1 = SIZE * 0.14, SIZE * 0.86
    for y in range(int(y0), int(y1)):
        f = (y - y0) / (y1 - y0)
        shade = 0.55 + 0.5 * np.sin(f * np.pi)  # rounded cylinder
        for x in range(int(x0), int(x1)):
            bark = 0.85 + 0.3 * rng.uniform(-0.5, 0.5)
            s = shade * bark
            px[x, y] = (int(98 * s), int(68 * s), int(42 * s), 255)
    ecx, ecy = x1 - 7, (y0 + y1) / 2
    for y in range(int(y0) - 3, int(y1) + 3):
        for x in range(int(x1) - 18, int(x1) + 4):
            d = np.hypot(x - ecx, (y - ecy) * 2.1)
            if d < 15:
                ring = 0.82 + 0.18 * np.sin(d * 1.5)
                px[x, y] = (int(152 * ring), int(114 * ring), int(72 * ring), 255)
    return img.filter(ImageFilter.GaussianBlur(0.6))


def flower_drift(rng) -> Image.Image:
    """A wide drift of small wildflowers (R2 ground cover — spread wider and
    denser than the single flowers cluster)."""
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    px = img.load()
    palette = [(240, 210, 90), (228, 140, 165), (235, 232, 215),
               (200, 110, 150), (168, 132, 218)]
    for stem in range(int(rng.integers(16, 24))):
        x0 = SIZE / 2 + rng.uniform(-104, 104)
        y0 = SIZE - 6
        length = rng.uniform(38, 108)
        lean = rng.uniform(-0.3, 0.3)
        for t in range(int(length)):
            f = t / length
            xi = int(x0 + lean * t)
            yi = int(y0 - t)
            if 0 <= xi < SIZE and 0 <= yi < SIZE:
                g = int(110 + 60 * (1 - f))
                px[xi, yi] = (g // 2, g, g // 3, 255)
        hx = int(x0 + lean * length)
        hy = int(y0 - length)
        col = palette[int(rng.integers(0, len(palette)))]
        for _ in range(int(rng.integers(2, 5))):
            dx, dy = rng.uniform(-5, 5), rng.uniform(-5, 5)
            for oy in range(-1, 2):
                for ox in range(-1, 2):
                    xi, yi = hx + int(dx) + ox, hy + int(dy) + oy
                    if 0 <= xi < SIZE and 0 <= yi < SIZE:
                        px[xi, yi] = (col[0], col[1], col[2], 255)
    return img.filter(ImageFilter.GaussianBlur(0.5))


def tall_grass(rng) -> Image.Image:
    """Tall grass clump with pale seed heads (R2 — jungle ground cover,
    taller than the basic tuft)."""
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    px = img.load()
    for blade in range(int(rng.integers(20, 30))):
        angle = rng.uniform(-1.0, 1.0)
        length = rng.uniform(120, 205)
        lean = rng.uniform(0.25, 0.7)
        x0 = SIZE / 2 + rng.uniform(-20, 20)
        y0 = SIZE - 8
        shade = rng.uniform(0.7, 1.1)
        r = int(84 * shade)
        g = int(142 * shade)
        b = int(56 * shade)
        for t in range(int(length)):
            f = t / length
            x = x0 + np.sin(angle) * lean * t + rng.uniform(-1.5, 1.5)
            y = y0 - np.cos(angle) * t
            w = max(1, int(3 * (1.0 - f * 0.7)))
            for dx in range(-w // 2, w // 2 + 1):
                xi = int(x) + dx
                yi = int(y)
                if 0 <= xi < SIZE and 0 <= yi < SIZE:
                    px[xi, yi] = (r, g, b, int(255 * (1.0 - f * 0.4)))
        hx = int(x0 + np.sin(angle) * lean * length)
        hy = int(y0 - np.cos(angle) * length)
        for oy in range(-6, 3):
            for ox in range(-2, 3):
                xi, yi = hx + ox, hy + oy
                if 0 <= xi < SIZE and 0 <= yi < SIZE:
                    px[xi, yi] = (214, 200, 150, 235)
    return img.filter(ImageFilter.GaussianBlur(0.6))


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    rng = np.random.default_rng(4242)
    grass_tuft(rng).save(os.path.join(OUT_DIR, "deco_grass.png"))
    rock(rng).save(os.path.join(OUT_DIR, "deco_rock.png"))
    flowers(rng).save(os.path.join(OUT_DIR, "deco_flowers.png"))
    crate(rng).save(os.path.join(OUT_DIR, "deco_crate.png"))
    tent(rng).save(os.path.join(OUT_DIR, "deco_tent.png"))
    bush(rng).save(os.path.join(OUT_DIR, "deco_bush.png"))
    log(rng).save(os.path.join(OUT_DIR, "deco_log.png"))
    flower_drift(rng).save(os.path.join(OUT_DIR, "deco_flower_drift.png"))
    tall_grass(rng).save(os.path.join(OUT_DIR, "deco_tall_grass.png"))
    print("wrote 9 deco sprites (grass/rock/flowers/crate/tent + bush/log/"
          "flower_drift/tall_grass)")


if __name__ == "__main__":
    main()