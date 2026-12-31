#!/usr/bin/env python3
"""Generate the small effect sprites for the P9 light anchors + ambient layer:
flame teardrop, radial glow, petal, mote. 128x128 RGBA luminance shapes —
the arena tints them per theme through material albedo color, so one set of
files serves summer fire and winter frost.

Usage:  .venv/bin/python make_fx_sprites.py    (from gaming/tools/)
"""
import os

import numpy as np
from PIL import Image, ImageFilter

SIZE = 128
ROOT = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(ROOT, "..", "game", "art", "fx")


def save(arr: np.ndarray, name: str) -> None:
    os.makedirs(OUT, exist_ok=True)
    img = Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8), "RGBA")
    img = img.filter(ImageFilter.GaussianBlur(0.6))
    img.save(os.path.join(OUT, name))
    print("wrote", os.path.normpath(os.path.join(OUT, name)))


def flame() -> None:
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    u = (x - SIZE * 0.5) / (SIZE * 0.30)
    v = (y - SIZE * 0.86) / (SIZE * 0.78)
    wob = 0.85 + 0.30 * np.sin(v * 9.0)
    r = np.sqrt(u * u / (wob * wob) + v * v * 1.15)
    a = np.clip(1.0 - r, 0.0, 1.0) ** 1.6
    core = np.clip(1.0 - r * 1.8, 0.0, 1.0) ** 2.0
    arr = np.zeros((SIZE, SIZE, 4), np.float32)
    arr[..., 0] = 0.85 + 0.15 * core
    arr[..., 1] = 0.72 + 0.28 * core
    arr[..., 2] = 0.60 + 0.40 * core
    arr[..., 3] = a
    save(arr, "flame.png")


def glow() -> None:
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    r = np.sqrt((x - SIZE / 2) ** 2 + (y - SIZE / 2) ** 2) / (SIZE * 0.5)
    a = np.clip(1.0 - r, 0.0, 1.0) ** 2.2
    arr = np.zeros((SIZE, SIZE, 4), np.float32)
    arr[..., 0] = 1.0
    arr[..., 1] = 1.0
    arr[..., 2] = 1.0
    arr[..., 3] = a
    save(arr, "glow.png")


def petal() -> None:
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    u = (x - SIZE / 2) / (SIZE * 0.30)
    v = (y - SIZE / 2) / (SIZE * 0.42)
    a = np.clip(1.0 - np.sqrt(u * u + v * v), 0.0, 1.0) ** 1.2
    arr = np.zeros((SIZE, SIZE, 4), np.float32)
    arr[..., 0] = 1.0
    arr[..., 1] = 0.85
    arr[..., 2] = 0.90
    arr[..., 3] = a
    save(arr, "petal.png")


def mote() -> None:
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    r = np.sqrt((x - SIZE / 2) ** 2 + (y - SIZE / 2) ** 2) / (SIZE * 0.45)
    arr = np.zeros((SIZE, SIZE, 4), np.float32)
    arr[..., 0] = 1.0
    arr[..., 1] = 1.0
    arr[..., 2] = 1.0
    arr[..., 3] = np.clip(1.0 - r, 0.0, 1.0) ** 2.0 * 0.8
    save(arr, "mote.png")


def vignette() -> None:
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    r = np.sqrt((x - SIZE / 2) ** 2 + (y - SIZE / 2) ** 2) / (SIZE * 0.62)
    a = np.clip((r - 0.62) / 0.55, 0.0, 1.0) ** 1.5 * 0.55
    arr = np.zeros((SIZE, SIZE, 4), np.float32)
    arr[..., 3] = a
    save(arr, "vignette.png")


def main() -> None:
    flame()
    glow()
    petal()
    mote()
    vignette()


if __name__ == "__main__":
    main()