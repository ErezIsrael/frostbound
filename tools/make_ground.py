#!/usr/bin/env python3
"""Generate the tileable ground texture for the arena.

Writes game/art/tiles/ground_tile.png — a seamless 512x512 frozen-meadow
tile (mottled cold grass + snow patches) that the arena shader repeats
across the 200x200 map. Pure numpy/PIL, no GPU needed.

Usage:  .venv/bin/python make_ground.py    (from gaming/tools/)
"""
import os

import numpy as np
from PIL import Image, ImageFilter

SIZE = 1024
ROOT = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(ROOT, "..", "game", "art", "tiles", "ground_tile.png")


def value_noise(cells: int, seed: int) -> np.ndarray:
    """Periodic value noise in [0,1]; the lattice wraps, so it tiles."""
    rng = np.random.default_rng(seed)
    g = rng.random((cells, cells))
    c = np.linspace(0.0, cells, SIZE, endpoint=False)
    i0 = c.astype(int) % cells
    i1 = (i0 + 1) % cells
    f = c - np.floor(c)
    f = f * f * (3.0 - 2.0 * f)  # smoothstep
    fy = f[:, None]
    fx = f[None, :]
    g00 = g[np.ix_(i0, i0)]
    g01 = g[np.ix_(i0, i1)]
    g10 = g[np.ix_(i1, i0)]
    g11 = g[np.ix_(i1, i1)]
    return (
        g00 * (1 - fy) * (1 - fx)
        + g01 * (1 - fy) * fx
        + g10 * fy * (1 - fx)
        + g11 * fy * fx
    )


def fbm(cells_list, seed: int) -> np.ndarray:
    out = np.zeros((SIZE, SIZE))
    amp = 1.0
    total = 0.0
    for i, cells in enumerate(cells_list):
        out += value_noise(cells, seed + i) * amp
        total += amp
        amp *= 0.5
    n = out / total
    return (n - n.min()) / max(1e-9, n.max() - n.min())


def main() -> None:
    terrain = fbm([32, 64, 128], seed=7)
    patch = fbm([24, 48, 96], seed=23)
    rock = fbm([48, 96], seed=41)

    base_lo = np.array([0.10, 0.18, 0.07])
    base_hi = np.array([0.22, 0.38, 0.14])
    col = base_lo + (base_hi - base_lo) * terrain[..., None]

    # Exposed rock outcrops where the rock field is high.
    rock_t = np.clip((rock - 0.72) / 0.20, 0.0, 1.0)[..., None] * 0.5
    rock_col = np.array([0.30, 0.31, 0.34])
    col = col * (1.0 - rock_t) + rock_col * rock_t

    # Snow patches: soft-edged where the second field is high.
    snow_t = np.clip((patch - 0.66) / 0.24, 0.0, 1.0)[..., None] * 0.55
    snow_col = np.array([0.82, 0.86, 0.93])
    col = col * (1.0 - snow_t) + snow_col * snow_t

    # Hairline crack streaks (P7 ground narration): thin dark lines on the ice.
    crack_f = fbm([24, 48], seed=67)
    crack_t = np.clip(1.0 - np.abs(crack_f - 0.5) / 0.035, 0.0, 1.0)[..., None] * 0.30
    col = col * (1.0 - crack_t) + np.array([0.16, 0.17, 0.20]) * crack_t

    # Faint blue shadow tint in the hollows.
    col *= (0.93 + 0.07 * terrain)[..., None]

    img = Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8), "RGB")
    img = img.filter(ImageFilter.GaussianBlur(0.7))  # painterly soften

    rng = np.random.default_rng(99)
    grain = (rng.random((SIZE, SIZE, 1)) - 0.5) * 5.0
    arr = np.clip(np.asarray(img).astype(np.float32) + grain, 0, 255).astype(np.uint8)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    Image.fromarray(arr, "RGB").save(OUT)
    print(f"wrote {os.path.normpath(OUT)} ({SIZE}x{SIZE})")

    # Macro mottle overlay: big soft blobs (alpha) stretched once over the
    # whole map by the arena, so the 45 m tile repeat stops reading as a grid.
    macro = fbm([4, 8, 16], seed=57)
    a_snow = np.clip((macro - 0.55) / 0.25, 0.0, 1.0)
    a_dark = np.clip((0.42 - macro) / 0.25, 0.0, 1.0)
    alpha = np.clip(a_snow * 120.0 + a_dark * 90.0, 0, 255).astype(np.uint8)
    rgb = np.zeros((SIZE, SIZE, 3), dtype=np.uint8)
    snow_part = a_snow >= a_dark
    rgb[snow_part] = (215, 225, 240)
    rgb[~snow_part] = (40, 50, 60)
    det = np.dstack([rgb, alpha[..., None]])
    dimg = Image.fromarray(det.astype(np.uint8), "RGBA").filter(
        ImageFilter.GaussianBlur(3.0))
    DOUT = os.path.join(ROOT, "..", "game", "art", "tiles", "ground_detail.png")
    dimg.save(DOUT)
    print(f"wrote {os.path.normpath(DOUT)} ({SIZE}x{SIZE} RGBA)")

    # Summer variant: vivid meadow with wildflower specks, no snow.
    terrain2 = fbm([32, 64, 128], seed=11)
    flowers = fbm([64, 128], seed=29)
    # Polish pass (12-28): base meadow green pulled down/out of neon — the
    # old values read as bright static-green once tonemapped.
    s_lo = np.array([0.13, 0.29, 0.07])
    s_hi = np.array([0.25, 0.45, 0.12])
    col2 = s_lo + (s_hi - s_lo) * terrain2[..., None]
    fl = np.clip((flowers - 0.80) / 0.10, 0.0, 1.0)[..., None] * 0.55
    col2 = col2 * (1.0 - fl) + np.array([0.85, 0.75, 0.25]) * fl
    warm = np.clip((flowers - 0.82) / 0.08, 0.0, 1.0)[..., None] * 0.35
    col2 = col2 * (1.0 - warm) + np.array([0.95, 0.95, 0.88]) * warm
    # Petal specks (P7 ground narration): scattered blossom dots in the meadow.
    # Polish pass (12-28): specks were reading as yellow static at gameplay
    # zoom — sparser, lower contrast, so the meadow reads as texture not noise.
    petals = fbm([96, 160], seed=37)
    pt = np.clip((petals - 0.82) / 0.06, 0.0, 1.0)[..., None] * 0.30
    col2 = col2 * (1.0 - pt) + np.array([0.92, 0.62, 0.72]) * pt
    col2 *= (0.95 + 0.10 * terrain2)[..., None]
    img2 = Image.fromarray((np.clip(col2, 0, 1) * 255).astype(np.uint8), "RGB")
    img2 = img2.filter(ImageFilter.GaussianBlur(0.7))
    g2 = (rng.random((SIZE, SIZE, 1)) - 0.5) * 4.0
    a2 = np.clip(np.asarray(img2).astype(np.float32) + g2, 0, 255).astype(np.uint8)
    SOUT = os.path.join(ROOT, "..", "game", "art", "tiles", "ground_summer.png")
    Image.fromarray(a2, "RGB").save(SOUT)
    print(f"wrote {os.path.normpath(SOUT)} ({SIZE}x{SIZE})")


if __name__ == "__main__":
    main()