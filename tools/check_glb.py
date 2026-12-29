#!/usr/bin/env python3
"""GLB export sanity checker (advisor item #5).

Parses each GLB's JSON chunk (no Blender needed) and flags the defects that
make raw AI volumes misbehave in-engine: missing NORMAL / TEXCOORD_0,
non-zero-based feet (model floating or sunk), absurd vertex counts, and
degenerate bounding boxes. Run over the shipping meshes:

    python3 tools/check_glb.py            # default: buildings + units
    python3 tools/check_glb.py a.glb b.glb

Exit 0 if all clean, 1 if any file has a flag.
"""
import json
import struct
import sys
from pathlib import Path

GAME = Path(__file__).resolve().parent.parent / "game" / "art"
DEFAULT = []
for sub in ("models3d",):
    d = GAME / sub
    if d.is_dir():
        DEFAULT += sorted(d.glob("*.glb"))


def parse(path: Path):
    data = path.read_bytes()
    if data[:4] != b"glTF":
        return None, "not a GLB"
    off = 12
    js = None
    while off + 8 <= len(data):
        clen, ctype = struct.unpack_from("<II", data, off)
        off += 8
        if ctype == 0x4E4F534A:
            js = json.loads(data[off:off + clen].decode("utf-8"))
        off += clen
    if js is None:
        return None, "no JSON chunk"
    return js, None


def check(path: Path):
    js, err = parse(path)
    if err:
        return [err]
    flags = []
    verts = 0
    miny = 1e9
    for m in js.get("meshes", []):
        for p in m.get("primitives", []):
            attrs = p.get("attributes", {})
            if "NORMAL" not in attrs:
                flags.append("mesh missing NORMAL")
            if "TEXCOORD_0" not in attrs:
                flags.append("mesh missing TEXCOORD_0")
            pos = attrs.get("POSITION")
            if pos is None:
                flags.append("mesh missing POSITION")
                continue
            acc = js["accessors"][pos]
            verts += acc.get("count", 0)
            if "min" in acc and len(acc["min"]) >= 2:
                miny = min(miny, acc["min"][1])
    if verts > 400000:
        flags.append("very high vert count %d (decimate?)" % verts)
    # Pivot/centering: AI meshes that aren't centered on the origin drift at
    # placement time (the advisor's "floating/unaligned" tell). Flag meshes
    # whose XZ bounding-box center is far from 0.
    minx = minz = 1e9
    maxx = maxz = -1e9
    got = False
    for m in js.get("meshes", []):
        for p in m.get("primitives", []):
            pos = p.get("attributes", {}).get("POSITION")
            if pos is None:
                continue
            acc = js["accessors"][pos]
            if "min" not in acc or "max" not in acc:
                continue
            got = True
            minx = min(minx, acc["min"][0]); maxx = max(maxx, acc["max"][0])
            minz = min(minz, acc["min"][2]); maxz = max(maxz, acc["max"][2])
    if got:
        cx = (minx + maxx) / 2.0
        cz = (minz + maxz) / 2.0
        if abs(cx) > 1.5 or abs(cz) > 1.5:
            flags.append("mesh not origin-centered (center %.2f,%.2f)" % (cx, cz))
    # Feet near origin is re-normalized in-engine (normalize_model3d), so a
    # small offset (~-0.5) is NORMAL; only flag GROSS floating/sinking.
    if miny < -2.0 or miny > 5.0:
        flags.append("feet grossly off origin (min.y=%.2f)" % miny)
    return flags


def main():
    targets = [Path(a) for a in sys.argv[1:]] or DEFAULT
    bad = 0
    for t in targets:
        if not t.exists():
            print("SKIP (missing) %s" % t.name)
            continue
        flags = check(t)
        if flags:
            bad += 1
            print("FLAG  %s: %s" % (t.name, "; ".join(flags)))
        else:
            print("ok    %s" % t.name)
    print("\n%d/%d clean" % (len(targets) - bad, len(targets)))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())