# Mixamo rig guide (Frostbound heroes)

Stage the hero FBX for rigging at `game/art/mixamo_upload/hero_frostwarden.fbx`
(a local working folder — it is not part of the repo).

## Click 1 — upload
Open https://www.mixamo.com, sign in (free Adobe account). Drag the FBX onto
the page. If Mixamo shows a pose-check screen, pick the pose closest to a
standing/A-pose figure and continue — it auto-rigs the skeleton.

## Click 2 — pick animations
In the animation search, add these (queue them):
- `Walking`
- `Running`
- `Idle`
- `Sword Slash` (or any melee/slash attack clip)
- `Death`

## Click 3 — download
Format: **FBX Binary (.fbx)**. Download the queued clips.

## After that
Convert the FBX clips to GLB (headless Blender is enough), place them under
`game/art/models3d/rigs/`, and wire them into `unit_animations.gd`/`unit.gd`
(playback is automatic by clip-name substring: walk/run, idle, attack/slash,
death), then run the headless suite.

If Mixamo rejects the mesh (fused legs), the fallback is Kimodo (NVIDIA open
text-to-motion) or CMU-mocap retargeting in Blender — no accounts needed.