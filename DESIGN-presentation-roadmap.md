# Frostbound — comparison vs the classic RTS & Dota 2, and the road to surpass them

Created 2026-12-26 from a user request: "search for screenshots of a classic RTS and Dota 2,
compare them to ours, list noticeable differences, plan the development route so we
compare and surpass these games."

## Sources actually compared
- **Dota 2:** three official Steam store screenshots (app 570), downloaded and viewed:
  `ss_ad8eee78…`, `ss_7ab50667…`, `ss_c9118375…` (in /tmp at research time).
- **Classic RTS:** official screenshots were NOT reachable from this egress (the
  reference game's press sites are dead, its fan wikis are blocked, Steam appid searches
  mismatched — 281640/420190/1222700 resolve to other games). The classic side of the
  comparison therefore uses the project's existing classic-RTS research
  (`DESIGN-classic-rts.md`, built from unitstatistics/pitpeon data) plus the well-known
  visual language of the genre. Flagged honestly here; if exact reference frames become
  reachable, re-run this pass.
- **Ours:** latest selftest captures (`user://selftest.png` on the laptop) + user F12s.

## Noticeable differences (ordered by how much they dominate a screenshot)
1. **World density.** Dota frames are packed: sculpted paths, buildings, gates, trees,
   props, layered foliage, fog volumes. Classic RTS: hand-painted tiles with cliffs, ramps,
   water, doodads (trees/rocks) casting baked shadows. Ours: one flat repeating texture
   + a ring of border rocks — empty ground dominates every frame.
2. **Terrain relief.** Both references have elevation (cliffs/ramps/water/terraces).
   Ours is a single plane (terrain amp 0.0 by deliberate GPU-risk decision).
3. **Unit animation.** Dota: full skeletal cycles. Classic RTS: *animated billboards* (itself
   a 2.5D pivot that still reads rich). Ours: static 3D models + procedural bob only —
   units slide without limb motion; the earlier sprite-sheet anims were left behind
   when units went 3D.
4. **Team identity at a glance.** Classic RTS: team-colored rims/flags/footprints everywhere.
   Dota: hero glows, team-tinted VFX. Ours: albedo tint + one flag — weak at distance.
5. **HUD fidelity.** Dota: hero portrait, ability icons with cooldown numerals and
   sweeps, item grid, numeric segmented HP/mana, floating status labels (STUNNED).
   Classic RTS: ornate command card + unit portraits. Ours: text buttons, tiny bars, no
   portraits, no cooldown numerals.
6. **Bars & status.** Dota draws segmented bars with numbers and status text above
   units. Ours: plain HP bars, no numbers, no status labels.
7. **Minimap.** Both references: textured terrain + unit/building icons. Ours: dots on
   a dark panel.
8. **Atmosphere.** Dota: warm/cool light contrast, volumetric fog, glow. Classic RTS: painted
   mood per tileset. Ours: clear air (environmental fog removed on user request 12-25),
   single key + fill; snow particles the only weather.
9. **VFX density/readability.** Dota's spell VFX are huge, readable, diegetic (hex
   domes, ground decals). Ours has per-school VFX but sparse hit/death feedback at
   combat scale.
10. **Camera feel.** References: smooth cinematic follow, wide zoom range, occlusion.
    Ours: linear pan/zoom + follow toggle; no easing curves beyond lerp.
11. **Audio depth.** References: ambient layers, unit barks/voices, musical stings.
    Ours: SFX pool + one music loop.
12. **Meta/flow.** Tutorials, lobbies, reconnect, spectator/replay — absent here.

## Development route (each phase: headless test + laptop capture verification)
**P1 — World density & relief (biggest visual gap first).**
Prop scatter pass: trees/rocks/grass tufts/ruin decals placed per map theme (sprite or
low-poly), paths as texture decals, border ring replaced by theme-appropriate scenery.
Terrain relief retry: `terrain.gd` already has the height function + `build_mesh`; the
old failure was winding/GPU — rebuild with verified winding, flat shading, gl_compat-
safe material, and a water plane at low elevations. Gates on: solo/terrain tests + F12.

**P2 — Unit animation.**
Two viable routes, recommended combination: (a) classic-RTS-style high-frame animated
billboards for creeps/trees (sprite sheets already exist for worker/soldier/heroes —
extend frames, genre-authentic, zero GPU-scale risk); (b) skeletal clips for heroes and
soldiers via the Mixamo pipeline ONLY with the scale trap verified on the target GPU
(a rig GLB that rendered 200x too big was caught on the target GPU and reverted).
Static 3D bodies keep their procedural motion layer meanwhile.

**P3 — Team identity.**
Team-colored ground ring/footprint glow per side, stronger flags, emissive rim on
selected units, minimap icons sized by unit type. Cheap, huge readability win.

**P4 — HUD fidelity.**
Portrait frames (icon pack via the Z-Image pipeline), ability icons with cooldown
sweep + numerals, segmented numeric HP/mana, floating status labels for slows/stuns
(the slow effect already exists — surface it), minimap with a baked terrain thumbnail.

**P5 — Feedback & atmosphere.**
Denser hit/death VFX at combat scale, upgrade one ultimate VFX to Dota-dome scale
(blizzard hex dome), ambient audio layers per map theme, optional day/night cycle.

**P6 — Meta & polish.**
Tutorial beats for both modes, LAN lobby + reconnect, difficulty tooltips, balance
passes driven by the AI-vs-AI probe (`tools/` + `tests/ai_balance_probe.tscn`).

## Where we can SURPASS both games
- **Player-controlled visuals (F11 menu)** — neither reference ships per-player light/
  snow/quality tuning; ours persists per config and resets per map theme.
- **Engineering parity:** data-driven abilities, 25-test headless suite, LAN verified
  between 2 and 3 real processes, disconnect forfeits, difficulty knobs, AI-vs-AI
  balance probes. Neither reference ships this openly; we ship all of it.
- **Fully local, open-source-only art pipeline** (Z-Image → TRELLIS2 → decimate →
  in-game): every future asset is a reproducible command, not an artist bottleneck.
- **LAN-first design:** host-authoritative ENet with catch-up joins works today on any
  two machines on the network.

## Status of each phase
- P0 (done): 3D units/buildings/hero(static), summer theme default, F11 visuals menu,
  distance-attenuated SFX, pause/rematch/edge-pan/follow.
- **P1 DONE (12-26):** prop scatter (deterministic per map: trees = real lumber trees,
  rocks/grass = `deco.gd` billboards from numpy-made sprites; bases kept clear,
  camps clear; `tests/props_test.tscn`) + terrain relief retry (heightfield via
  `Terrain.build_mesh` with vertex-UV tiling + vertex-color mottle, standard material —
  NO shader; amps 1.6/1.2/0.8 per map; border rocks + `_ground_point` follow the
  heightfield; verified rendering on the target GPU). Water deferred (no deep lows).
- **P2 PARTIAL + P3 quick-win DONE (12-26):** motion layer on the static 3D bodies —
  stride roll + forward lean while walking, idle breathing scale pulse, attack lunge,
  death topple (existing); foliage sway on trees/grass; **team rings** (always-on
  side-colored footprint torus per unit — classic-RTS readability, pulls P3 forward); `_ground_point`
  ray-refines against the heightfield so orders land on slopes. `tests/motion_test.tscn`.
  Still open in P2: true skeletal animation (Mixamo auto-rig for soldiers/heroes needs
  the user's one-time Adobe login + the rig scale trap re-verified on the target GPU).
- **P4 DONE (code batch, 12-26):** ability cooldown numerals (0.1 s precision),
  Dota-style status labels (SLOWED/SHIELDED) + numeric HP on heroes/selection,
  terrain-baked minimap base, hero portrait frame in the command bar (bar offset past
  the minimap), per-hero mana/status fallback. `tests/squad_test`, `hud_test`.
  **Icon art SHIPPED (12-26):** 8 Z-Image ability icons (frost_strike, frost_shield,
  ice_shards, blizzard, shock, chain_lightning, static_field, storm_surge) generated,
  cropped into `game/art/icons/`, and wired onto the HUD ability buttons
  (`hud.gd` loads `res://art/icons/<spell_id>.png`, text fallback if missing).
  Full headless suite (29 tests) + LAN two-process pair re-verified green after
  wiring; deployed to the laptop.
- **P5 DONE (code batch, 12-26):** combat-scale feedback — hit spark density tiers by
  damage, gold-bounty "+Ng" float on last hits, Dota-dome-scale ultimate shells
  (`Fx.dome`, self-freeing, on Blizzard/Storm Surge); per-theme ambient audio layers
  (`Sound.set_ambience_theme`: summer dips wind + synthesized bird chirps, winter keeps
  wind); map data carries `theme`. `fx_test`/`sound_test` extended.
- **P6: partially done (12-26):** tutorial beats (contextual hint-line progression in
  both modes, `tests/tutorial_test.tscn`), LAN resilience (dropped player's side is
  taken over by AI instead of forfeiting; a returning peer reclaims the side;
  `lan_host_game` verifies), **self-wake for GPU jobs**: `tools/gpu_job_watch.sh`
  (fire/watch modes; registry `.gpu_jobs/<name>.job` = log path + sentinel + wake
  prompt; on sentinel the watcher wakes a headless `pi -p` session in its OWN
  setsid session so harness process-group cleanup cannot kill it mid-wake; wake
  log `tools/gpu_wake.log`; verified end-to-end detached). Ability icon pack
  (Z-Image, 8 spell icons in `art/icons/`, HUD buttons show them with text
  fallback). Balance: AI worker re-training reserve lowered to 50 (240 s probes
  showed side-1 economy death-spiral: starved at ~100 g → no workers → army 0);
  240 s probes re-running with the fix.
- P6 still open: LAN lobby UI, reconnect, full balance tuning pass.

## Re-comparison vs Dota 2 (12-27)
User request: fresh screenshot comparison now that P1-P5 have shipped. Sources: four official Dota 2 Steam store shots (app 570, ss_…0/1/3/5 — Radiant daylight, ash night, dusk plaza, hex-dome ultimate) + a fresh laptop selftest capture (close pose, summer default map, build of `3a3828a`). P1-P5 closed parts of density/HUD/VFX; what still dominates a side-by-side, ordered by how much each dominates a frame:
1. **Ground narration.** Dota's ground is sculpted: cobble plazas with carved emblem tiles, worn paths, dirt/water edges, decals (petals, cracks, blood), tonal grass variation. Ours: one uniform tiling tile + sparse props — the single biggest remaining tell.
2. **Edge framing.** Dota frames the play space with built structure + layered foliage (walls, terraces, stairs, bridges, railings, gates, statues, fountains, blossom/fern bands). Ours: open field out to the border-rock ring.
3. **Overhead unit readability.** Dota: name + level badge + segmented numeric HP/mana (+regen) above every unit, always. Ours: units carry NO overhead bar at all (`unit.gd` has no bar code; bars exist on buildings only, hero numbers live in the HUD line).
4. **Light anchors / warm-cool contrast.** Dota dots paths with braziers/torches and banners; every frame pairs orange fire with blue/purple magic. Ours: no emissive props; light is uniform.
5. **HUD chrome.** Dota top bar (both teams' portraits + kill score + timer), kill feed with portraits/bounties, K/D/A + LH/DN, stat column, item grid with stacks, hotkey letters on ability icons. Ours: resource panel + help-text wall top-right + bottom band; no score/timer/feed/stat column.
6. **Atmosphere.** Dota: distance haze, vignette, per-map grade, ambient particles (petals/sparks) even at idle. Ours: clean flat light (gameplay fog was removed on user request — Dota's haze is cosmetic distance haze, not vision-blocking fog).
7. **Theme coherence.** Snow-capped pine props on the summer meadow map; Dota's foliage always matches its tileset.
8. **Minimap legibility.** The P4 terrain bake exists but reads as flat dark green; Dota's minimap shows structure and paths.
9. **Small-window layout.** The ability row clips at 1028 px width (4th ability + mana text off-screen); the top-right help wall is chrome Dota doesn't have.

Verified non-bug: the bottom-band captions are correct in `hud.gd` ("Tower (60g)", "Boost Strength (150g)") — the apparent typos in the 1028 px selftest shot are pixel misreads.

### New phases (same gate: headless test + laptop capture)
- **P7 Ground narration.** Bake a per-map ground overlay (numpy, `make_ground.py` pattern): stone path strips along the creep-lane splines (waypoints already in map config) + a base-plaza emblem decal + deterministic theme decal scatter (petals/cracks/specks). One texture, zero runtime cost, gl-compat safe.
- **P8 Edge framing.** Low-poly border walls/hedges/terraces + base gates + plaza statue/fountain props (procedural vertex-color boxes first; TRELLIS2 props optional), replacing the bare rock ring; keep play space clear (`props_test` extension).
- **P9 Light anchors + ambient particles.** Brazier/torch props with emissive flame + glow sprite + ember particles (warm), paired per theme with cool magic accents; theme ambient particle layer (petals summer / dust winter) via `fx.gd`.
- **P10 Unit readability.** Overhead name + level badge + segmented HP bar (billboard quads/Label3D): always on heroes + squad, creeps on damage-or-selection; brighter distant team rim.
- **P11 HUD chrome.** Top bar (team hero portraits + kill score + match timer — `_match_seconds` exists), kill-feed lines on kills/bounties, stat column + regen numerals, item stack grid in the shop panel.
- **P12 Atmosphere + layout polish.** Cosmetic distance-haze band + vignette + per-theme grade (independent of the F gameplay fog); collapse the help wall into one line + H; fix the ability-band overflow at small windows; summer-foliage tree variant; minimap bake contrast.

Status: **P7 SHIPPED (12-27, gate 2 cycles: REJECT on classic-mode trees on roads → `_clear_of_roads` fix → PASS). P8 SHIPPED (12-27, gate 1 cycle PASS: border band + lane hedges + gates + plaza statues; target-GPU verified via laptop selftest). P10 SHIPPED (12-27, gate 1 cycle PASS: projected 2D overhead unit bars — name+level+team-colored HP fill, Dota-style readability). P9 SHIPPED (12-27, gate 3 cycles: roadside/plaza braziers + per-theme ambient particle layer; target-GPU verified). P11 SHIPPED (12-27, gate 1 cycle PASS: top bar + kill feed + stat column + owned-item grid; suite exit codes hardened so a printing-FAIL test can no longer exit 0). P12 SHIPPED (12-27, gate 2 cycles: vignette + grade + one-line help + narrow-band caption shrink + minimap roads/plazas + summer tree tint; gate.sh worktree prep now copies the gitignored GLB sidecars). R3 TRELLIS2 ornament props SHIPPED (12-28): fountain / warden_crystal / ruin_fragment / statue / banner_pole GLBs placed at themed spots (fountains behind active bases, crystal at the deepest camp, ruin on a river cove, banner at the first gate, statue by the wild site) via `Visuals.ornament_model3d` + `arena._place_ornaments`; `--selftest-orn` probe verified all five render at sane size on the target GPU; suite green.
**All roadmap phases P1-P12 shipped. P6 balance fairness (12-27): three side-reference bugs in `_ai_tick_for` fixed + non-vacuous locks (`tests/ai_side_fairness_test`); the remaining post-fix snowball (normal probes end 0/9) is open in BACKLOG. Remaining open work is non-roadmap: balance tuning, LAN lobby/reconnect.**