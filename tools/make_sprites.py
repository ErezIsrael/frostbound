#!/usr/bin/env python3
"""Turn raw Z-Image generations into in-game sprites.

Reads  : gaming/art_source/<category>/<name>.png   (raw generations, dark bg)
Writes : game/art/<category>/<name>.png            (RGBA, cropped, downscaled)

Background removal uses rembg (U2-Net, open source / MIT). Each image is
segmented, cropped to the subject's bounding box (small pad), and downscaled
to 256 px (units/heroes) or 512 px (buildings/tiles) on the long edge.

Usage:  .venv/bin/python make_sprites.py     (from gaming/tools/)
Re-runnable: it overwrites game/art/ from art_source/ every time.
"""
import os

import numpy as np
from PIL import Image
from rembg import new_session, remove

ROOT = os.path.dirname(os.path.abspath(__file__))  # gaming/tools
SRC = os.path.join(ROOT, "..", "art_source")
DST = os.path.join(ROOT, "..", "game", "art")
SIZES = {"heroes": 256, "units": 256, "buildings": 512, "tiles": 512}
PAD = 6


def main() -> None:
    session = new_session("u2net")  # downloads u2net.pth (~176 MB) on first run
    count = 0
    for cat in sorted(os.listdir(SRC)):
        cat_dir = os.path.join(SRC, cat)
        if not os.path.isdir(cat_dir):
            continue
        for fname in sorted(os.listdir(cat_dir)):
            if not fname.lower().endswith(".png"):
                continue
            src_path = os.path.join(cat_dir, fname)
            dst_dir = os.path.join(DST, cat)
            os.makedirs(dst_dir, exist_ok=True)
            dst_path = os.path.join(dst_dir, fname)

            im = Image.open(src_path).convert("RGB")
            out = remove(im, session=session)  # RGBA with soft alpha
            alpha = np.asarray(out.getchannel("A"))

            mask = (alpha > 16).astype(np.uint8) * 255
            bbox = Image.fromarray(mask, "L").getbbox()
            if bbox is None:
                print(f"!! {cat}/{fname}: no subject found — skipped")
                continue

            l, t, r, b = bbox
            l = max(0, l - PAD)
            t = max(0, t - PAD)
            r = min(out.width, r + PAD)
            b = min(out.height, b + PAD)
            out = out.crop((l, t, r, b))
            crop_cov = float((alpha[t:b, l:r] > 16).mean())

            size = SIZES.get(cat, 512)
            scale = size / max(out.size)
            if scale < 1.0:
                out = out.resize(
                    (max(1, round(out.width * scale)), max(1, round(out.height * scale))),
                    Image.LANCZOS,
                )
            out.save(dst_path)
            print(
                f"{cat}/{fname}: crop {r - l}x{b - t} (coverage {crop_cov:.0%}) "
                f"-> {out.size[0]}x{out.size[1]}, {os.path.getsize(dst_path) // 1024} KB"
            )
            count += 1
    print(f"done: {count} sprites written to {os.path.normpath(DST)}")


if __name__ == "__main__":
    main()