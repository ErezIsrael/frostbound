# QA capture gate — procedure + pose safety

Advisor item #8 (and the probes behind #3 / #6). Headless Godot cannot judge
GPU shading, and wide/edge camera poses **hang the laptop's session-0 GPU
renderer when driven over ssh**, so the visual QA split is:

## SSH-safe (agent can run): `tools/capture_probe.sh`
- `--selftest` — base close-up (town hall + hero + a few units).
- `--selftest-unit3d` — unit readability close pose.
- `--selftest-opening` — opening screen.
These pull to `tools/captures/qa_*.png` for review (clipping, missing
textures, UI overlap, NaN/black regions).

## User-only (F12 in-game / desktop session)
- **Full-map overview** — wide pose; hangs via ssh. Judge horizon/rim reads.
- **Mid-lane clash** — needs live combat; judge unit readability + name
  declutter + formation (no stacking/drift).
- **Top-bar / command-card contrast at both zooms** (#3) — judge the score
  strip + bottom cards.
- **Team-color language** (#6) — before switching whole-mesh tint to
  trim/banner/ring accents, capture both reads side-by-side; the 12-28
  readability tint was deliberate, so change only on a clear capture win.

## Reading a capture (checklist)
1. No flat-grey bands at the horizon (horizon pass).
2. Units read as colored (not monochrome) at default zoom; names ≤3 in crowds.
3. No units stacked/jostled after a move order; feet not sunk.
4. Top bar + command cards legible at both zooms.
5. River reads as water, not a debug quad.