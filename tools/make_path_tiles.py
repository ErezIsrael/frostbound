#!/usr/bin/env python3
"""Generate the worn-path and plaza tiles for the P7 ground painter.

Writes game/art/tiles/path_tile.png — a worn trail (packed-earth center with
pebbles and hairline cracks, mossy edges; seamless along its length) and
game/art/tiles/plaza_tile.png — stone-flag cobble (seamless both ways).
Both stay neutral grey-tan so the arena can shift them per theme with
near-white vertex-color tints (vertex colors MULTIPLY the albedo, so the
base must carry the hue and the tints only nudge it).

Usage:  .venv/bin/python make_path_tiles.py    (from gaming/tools/)
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
ROOT = os.path.dirname(os.path.abspath(__file__))
TILES = os.path.join(ROOT, "..", "game", "art", "tiles")


def periodic_noise(cells: int, seed: int) -> np.ndarray:
    """Tileable value noise in [0,1] (lattice wraps)."""
    rng = np.random.default_rng(seed)
    g = rng.random((cells, cells))
    c = np.linspace(0.0, cells, SIZE, endpoint=False)
    i0 = c.astype(int) % cells
    i1 = (i0 + 1) % cells
    f = c - np.floor(c)
    f = f * f * (3.0 - 2.0 * f)
    fy = f[:, None]
    fx = f[None, :]
    return (
        g[np.ix_(i0, i0)] * (1 - fy) * (1 - fx)
        + g[np.ix_(i0, i1)] * fy * (1 - fx)
        + g[np.ix_(i1, i0)] * (1 - fy) * fx
        + g[np.ix_(i1, i1)] * fy * fx
    )


def fbm(cells_list, seed: int) -> np.ndarray:
    out = np.zeros((SIZE, SIZE))
    amp = 1.0
    tot = 0.0
    for i, cells in enumerate(cells_list):
        out += periodic_noise(cells, seed + i) * amp
        tot += amp
        amp *= 0.5
    n = out / tot
    return (n - n.min()) / max(1e-9, n.max() - n.min())


def _grain(img: Image.Image, amount: float, seed: int) -> Image.Image:
    rng = np.random.default_rng(seed)
    g = (rng.random((SIZE, SIZE, 1)) - 0.5) * amount
    arr = np.clip(np.asarray(img).astype(np.float32) + g, 0, 255)
    return Image.fromarray(arr.astype(np.uint8), "RGB")


def path_tile() -> None:
    wear = fbm([8, 16, 32], seed=5)
    lo = np.array([0.56, 0.51, 0.43])
    hi = np.array([0.76, 0.71, 0.61])
    col = lo + (hi - lo) * wear[..., None]
    # Center band reads worn; edges go mossy (vertex tint wears them more).
    v = np.linspace(0.0, 1.0, SIZE)[:, None]
    edge = np.clip(1.0 - np.minimum(v, 1.0 - v) / 0.22, 0.0, 1.0) ** 1.5
    col = col * (1.0 - edge * 0.45)[..., None] + np.array([0.34, 0.38, 0.27]) * (edge * 0.45)[..., None]
    bump = np.clip(1.0 - np.abs(v - 0.5) / 0.30, 0.0, 1.0) ** 1.5 * 0.12
    col += bump[..., None]
    img = Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8), "RGB")

    # Pebbles + hairline cracks, drawn with x-wrap so the length seam stays clean.
    ov = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    rng = np.random.default_rng(77)
    for _ in range(260):
        x = float(rng.random() * SIZE)
        y = float(rng.random() * SIZE)
        r = float(rng.uniform(3.0, 11.0))
        g = int(rng.uniform(120, 190))
        a = int(rng.uniform(70, 150))
        for dx in (0, -SIZE, SIZE):
            for dy in (0, -SIZE, SIZE):
                if dx == 0 and dy == 0:
                    pass
                d.ellipse([x + dx - r, y + dy - r, x + dx + r, y + dy + r * 0.8],
                          fill=(g, g - 6, g - 14, a))
    for _ in range(14):
        y0 = float(rng.random() * SIZE)
        pts = []
        x = 0.0
        y = y0
        while x < SIZE:
            pts.append((x, y))
            x += float(rng.uniform(20, 60))
            y += float(rng.uniform(-6, 6))
        for dx in (0, -SIZE):
            d.line([(px + dx, py) for px, py in pts], fill=(52, 46, 40, 110), width=2)
    img = Image.alpha_composite(img.convert("RGBA"), ov).convert("RGB")
    img = img.filter(ImageFilter.GaussianBlur(0.6))
    _grain(img, 10.0, 91).save(os.path.join(TILES, "path_tile.png"))
    print("wrote", os.path.normpath(os.path.join(TILES, "path_tile.png")))


def plaza_tile() -> None:
    # Jittered periodic lattice -> voronoi-ish stone flags with dark joints.
    cells = 8
    rng = np.random.default_rng(33)
    lat = rng.random((cells, cells, 2)) * 0.7 + 0.15
    ys, xs = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    fx = xs / SIZE * cells
    fy = ys / SIZE * cells
    d1 = np.full((SIZE, SIZE), 1e9)
    d2 = np.full((SIZE, SIZE), 1e9)
    cid = np.zeros((SIZE, SIZE), dtype=np.int32)
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            cx = np.floor(fx).astype(int) + ox
            cy = np.floor(fy).astype(int) + oy
            wx = cx % cells
            wy = cy % cells
            px = (cx + lat[wy, wx, 0]) / cells * SIZE
            py = (cy + lat[wy, wx, 1]) / cells * SIZE
            dist = np.sqrt((xs - px) ** 2 + (ys - py) ** 2)
            nearer = dist < d1
            d2 = np.where(nearer, d1, np.minimum(d2, dist))
            d1 = np.where(nearer, dist, d1)
            cid = np.where(nearer, (wy * cells + wx) % (cells * cells), cid)
    joint = np.clip((d2 - d1) / 2.5 - 0.62, 0.0, 1.0)  # 0 at joint, 1 in stone
    shade = rng.random((cells * cells,)) * 0.30
    base = np.array([0.58, 0.56, 0.52])
    speck = fbm([32, 64], seed=13)
    col = base[None, None, :] * (0.85 + 0.30 * shade[cid])[..., None]
    col *= (0.92 + 0.16 * speck)[..., None]
    col *= (0.55 + 0.45 * joint)[..., None]
    img = Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8), "RGB")
    img = img.filter(ImageFilter.GaussianBlur(0.6))
    _grain(img, 8.0, 92).save(os.path.join(TILES, "plaza_tile.png"))
    print("wrote", os.path.normpath(os.path.join(TILES, "plaza_tile.png")))


def main() -> None:
    os.makedirs(TILES, exist_ok=True)
    path_tile()
    plaza_tile()


if __name__ == "__main__":
    main()