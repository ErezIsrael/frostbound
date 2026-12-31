# Trialground — The Warden's Game (working title)

A fast fantasy trial-combat hybrid: alien Wardens run the Trial, four rival
specimen races compete. Godot 4.8 + GDScript. Theme spec:
`../DESIGN-wardens-game.md`; mechanics research: `../DESIGN-classic-rts.md`,
`../DESIGN-hero-first.md`.

## Status (2026-12-31)

Re-themed as **The Warden's Game** (working title TRIALGROUND): alien Wardens run a Trial arena; four specimen races (Orr / Vess / Ninth / Veil) each field a hero with a 3-spell kit + ultimate. Two modes share one engine:

- **Champion Trial** (hero-first): one hero per player + spell kit (mana/cooldowns, hotkeys 1-4, point-target casting), squad escort AI, lane creeps (last-hit gold), item shop (**B**), towers, base-fountain respawn.
- **Classic** (old-school RTS): workers, gold/lumber/food economy, 6 building types, trainable armies, altar respawn, classic-RTS-accurate damage matrix + armor math (`scripts/combat_rules.gd`).
- Practice vs AI (Easy/Normal/Hard) is the primary loop; LAN 2-5 players (host-authoritative ENet; verified with 2- and 3-process headless runs).
- **Content:** 3 maps (Summer Meadow default, a winter map, compact Twin Gates), procedural creep camps + a wild-site POI with leashed guardians, **elevation-aware fog of war** (12-31: each map carries seeded ridge/hill elevation features; sight lines are blocked by the terrain and standing higher extends vision — `Terrain.sight_blocked`/`vision_radius`; fog on by default, F toggles), hero levels 1-6, item drops with permanent stat effects, minimap with specimen pings.
- **Presentation:** graphical polish pass (12-28): Filmic tonemapper + mild ColorAdjustments grade (contrast 1.12 / saturation 1.06), per-theme sun/ambient contrast retune, contact-shadow blobs under trees/rocks/logs, regenerated low-grain ground tiles + softened macro mottle (0.45→0.36); border hedge ring REMOVED (12-30 playtest: it read as a thin dashed green fence) — the perimeter ruin MultiMesh + organic TRELLIS2 rock border + horizon monoliths carry the edge on their own; stone gates carry a darker bevel trim + emissive teal crest and stay clear of tree scatter — all within the opaque-vertex-color / no-shadow-map / no-fog target-GL constraints; 3D buildings + ornaments (AI-generated volumes, decimated), terrain relief, per-zone palettes/atmosphere, 3D unit/hero volumes (TRELLIS2, target-GPU verified 12-28; sprite sheets remain the fallback + `Visuals.sprites_only` test hook), building construction (scaffolded + worker-accelerated), clone-vat respawn chamber with a reconstitution beam, fully procedural runtime-synthesized sound (zero external audio files), combat juice (hit-stop, damage numbers, directional screen shake, wind-up telegraphs), Trial Report end screen, full HUD (top bar, kill feed, stat column, item grid), horizon framing (12-28: dark outer plains + distant rim silhouette ring + Warden observation monoliths with emissive caps — colour-banded aerial perspective, no fog), opening screen + animated menu backdrop.
- **Tests:** 65 headless test scenes in `tests/` (`tools/run_suite.sh` runs them; the QA gate additionally boots the main scene as a smoke check).
- **Playtest-report fixes (12-31):** fog cells are terrain-conforming subdivided meshes (flat quads fragmented into a black/green mosaic on the new relief); barracks footprint matches its sprawling visual model (solid walls); attack-move stance sieges buildings in aggro range (classic-RTS stance semantics — AI waves now raze bases).

## Running

**Windows build (easiest):** export the project to `export/frostbound.exe` — double-click, no Godot needed. Keep `frostbound.exe` and `frostbound.pck` in the same folder.

From source (any machine with Godot 4.8):
1. Install Godot 4.8 (a headless build works for CI/tests).
2. Open `project.godot` in the editor, press F5.
3. One player clicks **Host game (LAN)**; friends type the host's LAN IP and click **Join**.

Headless checks:
```
tools/run_suite.sh            # full suite: import pass + all headless tests + both LAN pairs
# or single scene:
godot --headless --path . res://tests/lan_host_game.tscn   # & background
godot --headless --path . res://tests/lan_client_game.tscn
```
TRAP: the LAN arena client must join early (~2 s after the host) — join late and the lane creeps are already combat-locked mid-map, failing the creep-movement check.

## Known limitations (next steps)
- Units path around statics on explicit move orders (coarse grid + BFS); buildings are solid with wall-melee range; creeps keep straight lane marches.
- LAN has no lobby or reconnect (direct host/join; a dropped peer's side is taken over by AI).
- Match-length balance is unproven (wave pacing / snowball need probe batches).
- Race-specific hero art is paired placeholder art until the Phase 1 art pass (`../DESIGN-wardens-game.md`).
- Units + heroes are 3D volumes by default (12-28 wave 1.2: the laptop target-GPU selftest showed the regenerated TRELLIS2 GLBs render as proper volumes — the 12-26 sliver/clump report was a stale-file artifact, not driver/material). Skeletal walk/idle/attack clips on the 3D units are NOT wired yet (wave 1.3, Mesh2Motion + `m2m_retarget` + Kimodo); 3D units currently use the procedural bob/stride layers. `--selftest-unit3d` is the on-laptop verification probe (close pose, town hall + every unit type in one shot).
- No save/load; settings persist per machine only.

## Godot 4.8 gotchas hit during setup (keep in mind)

- `assert`/member order: declare class vars before use in functions.
- Multiplayer signals (`connected_to_server`, `peer_connected`) live on the node's `multiplayer` (MultiplayerAPI), **not** on the ENet peer object.
- A peer only binds/listens once assigned to `multiplayer.multiplayer_peer`.
- Headless runs uncapped FPS — never use frame counters for timeouts, use accumulated delta.
- `Node3D.rotation` is Vector3 in radians — `Vector2(-50,0,0)` is a parse error.
- **Godot 4 has no `CircleMesh`** (4.8 checked) — use a thin `CylinderMesh` for flat discs.
- **ProceduralSkyMaterial (4.8) color props:** `sky_top_color` / `sky_horizon_color` / `ground_bottom_color` / `ground_horizon_color` — there is NO `sky_bottom_color` or `horizon_color` (runtime error, silent in headless tests).
- **Re-exporting while the game is running fails** (the exe is locked by the process + Godot can't unlink the stale export): stop the game and `rm export/frostbound.*` before re-exporting.
- **Billboard enum:** `BaseMaterial3D.BILLBOARD_FIXED_Y` is the upright-rotates-around-Y mode (there is no `BILLBOARD_Y`).
- **Emission is `emission_*`, not `emissive_*`** (4.8): `emission_enabled` / `emission` / `emission_energy_multiplier` — the Godot-3 names (`emissive_enabled`/`emissive`) trigger a silent "SpatialMaterial remapped parameter not found" warning and the glow never appears.
- **`uv1_scale` / `uv1_offset` are Vector3 in 4.8** (not Vector2 as older tutorials/docs show) — assigning a Vector2 is a parse error; `typeof()` returns 9 = VECTOR3 (the 4.x enum inserts VECTOR2I/RECT2I, so VECTOR2 is 5).
- Probe scripts run with `-s` see `!is_inside_tree()` errors if they call `setup()` on nodes whose root isn't in the SceneTree — harmless, but add the root to the tree first.
- **Anchored UI controls need explicit offsets**: `set_anchors_preset(PRESET_BOTTOM_WIDE)` with zero offsets places the control *below* the screen edge. Set `offset_top`/`offset_bottom` (negative) to bring it on-screen. This was the "missing menu" bug.
- `Dictionary.get()` returns Variant — `var x := dict.get(...)` is a parse error (warning-as-error); annotate the type.
- Never mutate a Dictionary while iterating it — collect targets first, then act (take_damage frees units).
- **Every test must `quit(0 if _ok else 1)`** — Godot's exit code only reflects what `quit()` receives; a test that prints FAIL but exits 0 is invisible to the suite runner and to the QA gate.
- **Never rename an `@rpc` method while a LAN peer runs an older build** — Godot checksums RPC method names per script build; a mismatch fails cryptically and can name an unrelated RPC.
- **Export `exclude_filter` globs match sidecar PNGs by name**: TRELLIS2 GLB sidecars (`<model>_Image_*.png`) are runtime deps of the imported scene (referenced by UID). An exclusion glob written for old leftovers (`hero_frost_*.png`) silently ate the new sidecars and the exported exe loaded the hero without its model — headless suite/LAN pairs can't see exe-pack defects; verify exports with an on-laptop selftest probe (`--selftest-skirmish` etc.) that greps for `No loader found`.
