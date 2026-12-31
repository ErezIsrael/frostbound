# Frostbound backlog (tester-suggestable work items)

The dev↔tester loop's tester may only propose "next improvement" items from this
list (plus free observations in reports). User adds/removes priorities here.

## Promoted from the advisor review (12-28, user: "all") — PROMOTED, consume top-down
External advisor reviewed two screenshots and returned a 4-phase visual roadmap. Cross-checked line-by-line against the build log: **several Phase 1 complaints are already addressed** (hedge jitter 22b81f8, river ribbon+bridges M2, colour overhaul 260f1ec, blob/contact shadows, key+fill lighting, P1–P5 combat juice, audio-visual event sync, P11 HUD chrome + insignia). Caveat: the landing-page screenshot is from **12-26** — it predates the 12-27 richness pass, the 12-28 map overhaul and the 3D-unit flip, so "uniform green / debug water / rectangular hedges" may be stale shots. Genuinely-new items filed below; conflicts marked.
- **Horizon void + outer rim framing:** SHIPPED (4248d93→c41e31d, user-confirmed "looks better"). Sky-matched plains + rim silhouette + Warden monoliths; no fog (ban kept).
- **Crowd readability — name declutter:** SHIPPED (b6676ce). Names on heroes + small selections only; bars/teams stay; unit_bars_test <=3-names assertion.
- **Top-bar / command-card contrast probe:** capture fresh base-close-up + wide shots; if the 12-28 passes didn't fix clipping/contrast the advisor saw, fix top-bar strip + bottom card styling. done-looks-like: captures show a legible score strip + styled cards at both zooms.
- **MultiMeshInstance3D batching:** DEFERRED (deliberate trade-off) — batching the scattered billboard deco would kill the per-instance foliage-sway animation (P2) and the draw-call win can't be verified headless; revisit only if an integrated-GPU laptop actually tanks frames. Zero MultiMesh in codebase today.
- **GLB export cleanup pass:** SHIPPED (db74bb7) tools/check_glb.py — JSON-chunk parser flags missing NORMAL/TEXCOORD_0, absurd vert counts, gross feet misalignment; current set 16/16 clean.
- **Team-color language change (PROBE FIRST):** PREPARED not changed — QA-CAPTURES.md #6 says capture both reads (whole-mesh tint vs trim/ring accents) side-by-side before switching; the 12-28 tint was deliberate.
- **River water upgrade:** SHIPPED (0cb20b6) safe subset — depth darkening already read; added slow opaque albedo pulse on the current ribbon (no shader/transparency).
- **Screenshot QA gate:** PREPARED — tools/capture_probe.sh (ssh-safe poses) + tools/QA-CAPTURES.md (pose safety + reading checklist); full-map/clash/contrast/team-color reads are user-F12-only (wide poses hang ssh GPU).
- **Deferred, not filed now:** splatmap/spatial-shader ground (high-risk on the target GL driver — opaque vertex-color is the proven channel; heightfield broke the target GPU once), parallel-world rift shaders (Phase 1+ Warden art), Trail3D (**not a Godot 4.8 core node** — addon pattern; verify per the version-pin rule before use).

## Proposals from the external-skills intake (12-28 — awaiting user ranking; ideas only, nothing installed)
- **Map reachability probe:** flood-fill check that every camp / wild site / lane waypoint is reachable on foot from spawns; extend `map_structure_test`. done-looks-like: the probe fails when a road is deliberately blocked.
- **Camera feel:** SHIPPED (a32c75a) — 1-exp(-rate*dt) smoothing + 6m deadzone + capped look-ahead; camera_follow_test extended with deadzone assert.
- **Accessibility toggles:** SHIPPED (a32c75a) — Screen-shake 0-100% (Fx.shake_scale) + Reduce-flashing in F11, persisted per theme.
- **Input map + rebinding (+ gamepad):** replace raw `KEY_*` polling with named input actions; rebinding UI; gamepad support for couch LAN play. done-looks-like: rebinds persist; WASD camera + 1-4 hotkeys keep working (Ctrl guard intact).
- **Data-driven content as `.tres` Resources:** spell kits / items / building stats become custom Resource files (editor-inspectable, diffable, mod-friendly) instead of GDScript const dicts. done-looks-like: kits load from `.tres`; `spell_test` green.
- **Audio polish:** SHIPPED (a32c75a) — Music bus + combat ducking + pitch jitter + per-bus F11 volume sliders. (music ducking under combat, per-bus sliders, pitch jitter done.)

## Open items (seeded 12-26 from DESIGN-presentation-roadmap.md status)
- **P2 remainder — skeletal animation:** ~~Mixamo auto-rig~~ **UNBLOCKED 12-28 — open-source pipeline landed (no Adobe/login):** Mesh2Motion (MIT code + CC0 assets, 250 human clips) + `cumfyui/tools3d/m2m_retarget.py` (rigs + binds + bakes any static GLB, one GLB per clip, headless Blender) + Kimodo (Apache-2.0 AI motion; gated HF token + GPU-idle window). Doc + usage/uninstall: `cumfyui/TOOLING-3D-PIPELINE.md`. 3D-units sliver/clump ROOT-CAUSED + RESOLVED 12-28 (stale pre-regen GLBs + a body-scale overwrite in unit.gd — not skinning/driver); `model3d_key` flipped off sprites and 3D units verified on the target GPU. Remaining P2 work: skeletal walk/idle/attack clips on the 3D units via the pipeline above.
- **P6 — tutorial / onboarding:** SHIPPED (da4d9c4) first-run dismissible how-to-play card per mode (persisted), complements action-beat hints; onboarding_test.
- **P6 — LAN lobby + reconnect** (current LAN: direct host/join; no reconnect).
- **P6 — balance via probes:** run `ai_balance_probe.tscn` batches per difficulty;
  investigate the recorded asymmetry (side 0 fields more units than side 1 in
  short probes — cause unknown).
- **Real two-machine LAN playtest** with friends (3-process headless passes;
  real-hardware playtest still ahead).
- **Pathfinding around obstacles:** SHIPPED (f38a6b3) 8-dir BFS nav grid; units route around buildings/trees/border on move orders; straight-line fallback.
- **Fog-of-war LAN defaults + minimap fog** polish.
- **Gold-mine/camp-item visual pass** (sprites exist; placement/variety open).
- **MB organic rocks — optional polish:** re-fire TRELLIS2 for boulder/pebbles
  (fresh ComfyUI process per asset; OOM'd 12-28), upgrade rock scatter from
  deco sprites to 3D instances, and/or add a rocks3d_test regression guard +
  close-range border-rock selftest probe.

## Promoted from self-brainstorm 12-27 (SHIPPED — chunks 1-6, gate-PASSed 12-27; kept for reference)
- **1 | Ground narration — kill the uniform green:** macro hue-shift mottle on the ground mesh, slightly desaturated summer tile, deterministic opaque decals (dirt edge-wear along road borders, cracks, flower clusters at plaza rims/tree lines, camp scorch), vertex-tinted road-edge transitions (opaque-safe; no alpha blends on the target driver). done-looks-like: wide + close captures show ≥3 decal families and no single-material read; suite green.
- **2 | Framing material language:** per-face color variation + darker tops on hedges/gates/border rocks; mossy/snowy crowns on border rocks; banners + torches on gates; flower caps on hedges — vertex-color work only. done-looks-like: framing props read as set dressing in captures; edge_framing_test green.
- **3 | Light anchors:** warm alpha-blended ground-glow decals under every brazier, larger flame quads at distance, brief warm screen flash on ult cast. done-looks-like: brazier light pools visible in close captures; fx_test green.
- **4 | Ground the units:** stronger/darker blob shadows, ~1.2x unit scale at default zoom, slight walk-cycle bounce. done-looks-like: armies read as sitting on the ground at default zoom; separation/motion tests green.
- **5 | Pack the plazas:** deterministic prop clusters at plaza rims (crates/tents/banners via deco sprites + building GLBs as dressing), training dummies, banner poles; consider shrinking plaza radius. done-looks-like: plaza rims populated in captures; props_test green.
- **6 | HUD chrome — panels to insignia:** faction crest textures behind the top-bar score, centered hero portrait, styled ability frames (icon border + radial cooldown + key badge), gold trim on panels. done-looks-like: HUD reads as insignia, not plain rectangles; hud tests green.

## Promoted from self-brainstorm 12-27 (evening) — SHIPPED 12-27, gate-PASSed (kept for reference)
Shipped order/sha: 1 combat impact 4d5a66e · 2 melee readability afeb051 · 3 combat SFX 9cb154a · 4 Trial Report 3865b3a · 5 minimap ping 0fa8de2. Suite grew 45 → 49 tests.
- **1 | Combat impact pass:** hit-stop + directional shake on heavy hits/ults — freeze the sim ~3-4 frames on light hits / ~8-10 on heavy (cap so it never reads as stutter), trauma² directional camera shake with fast unscaled-time decay, damage numbers pop + spread + stack on rapid hits. done-looks-like: heavy hits/ults show a visible freeze + directional shake; fx_test extended for hit-stop clamp/decay; combat capture feels weighty vs. the current flat hits.
- **2 | Melee readability pass:** 0.2 s attack wind-up telegraph (attacker flashes before the swing lands) + clash spacing so a 4-way FFA melee reads as "who is hitting whom" instead of one clump. done-looks-like: wind-up flash visible before enemy swings land; a combat test asserts telegraph timing; FFA/lane captures readable at default zoom.
- **3 | Combat SFX layering:** split swing layer from impact layer in sound.gd, low-frequency emphasis on heavy hits/ults (three-band impact), short tail on kills; all runtime synth. done-looks-like: heavy hits audibly heavier than light ones; sound_test extended for the new layer streams.
- **4 | Trial Report end screen:** post-match stats panel (damage dealt/taken, last-hits, hero kills, "specimen value") with Warden framing lines. done-looks-like: end screen shows a per-side stats table + flavor line; win/rematch tests green.
- **5 | Minimap specimen ping:** right-click the minimap drops a fading Warden-mark ping + sting, replicated to every machine. done-looks-like: ping renders on all clients' minimaps, fades over ~3 s, plays a sound; a test asserts replication + expiry.

## Promoted from user 12-27 (night): environmental richness R1-R6 — COMPLETE (all shipped 12-27/28, public head 809c88c)
User showed 4 Dota 2 zone shots (autumn cliff-forest / cherry-blossom ruins / grassy shrine plaza with statues+banners+emblem disc / snowfield ice ruins): "does that look similar?" Verdict: skeleton yes (M1/M2 lanes+river+jungle), visual richness no — Dota's zones carry per-zone colour identity, dense layered foliage, ornament focal props, irregular organic shapes, per-zone atmosphere. Ranked feasible passes within the AI-art + decal + scatter + TRELLIS2 stack:
- **R1 | Per-zone palettes:** quadrant biome tinting — smooth bilinear `zone_tint` over BOTH ground colour paths (build_mesh heightfield + ground_grid_mesh) + per-quadrant tree/deco tints. done-looks-like: map reads as distinct zones, not one uniform field; zone_palette_test green; suite green. [SHIPPED 6aaceb7]
- **R2 | Density + variety:** new procedural sprite families (bushes, logs, flower drifts, tall-grass clumps via make_deco.py), higher counts in jungle quadrants, clustered vignettes not uniform scatter, clear lane corridors. done-looks-like: denser layered foliage; props_test + zone tests green. [SHIPPED 0f6be9d]
- **R3 | Ornament generation:** TRELLIS2 props for plazas/camps/river cove — Warden crystals, ruin fragments, statues, fountain pieces, banner poles (GPU-idle windows via gpu_job_watch). done-looks-like: ornament focal props present; resolution test green. [SHIPPED f2fa261]
- **R4 | Irregularity:** wobblier road edges, irregular decals (cracks, leaf drifts, patches), rock formations instead of single rocks. done-looks-like: no straight-line reads; ground_paths/edge tests green. [SHIPPED c07f760]
- **R5 | Atmosphere:** per-zone particles (petals/spores/fireflies/mist), richer per-zone grading, light shafts if the renderer allows. done-looks-like: zones feel distinct in mood; fx/music tests green.
- **R6 | Base insignia:** Dota-style emblem decals at bases (plaza discs exist; add faction/Warden insignia). done-looks-like: bases carry an emblem decal; tests green. [SHIPPED 809c88c]

## Done reference
See DESIGN-presentation-roadmap.md § "Status of each phase" (P0–P5 mostly done
as of 12-26) — do not re-propose completed items.
- **AI balance: post-fairness snowball.** 12-27 fairness fixes (own-side mine,
  own-side threat survey, per-side wave timer) removed three side-reference
  bugs; probes after them show a reproducible snowball: normal 240 s probes
  end 0/9 units (side 0 wiped twice), hard pre-fix 0/9, easy 7/7. Side 0's
  early army trades unfavorably into side 1's now-competent economy + defense.
  Tune wave cadence / trade economics / counterattack thresholds; verify with
  `tools/run_suite.sh`-adjacent probe batches (`tests/ai_balance_probe.tscn
  -- --diff X --dur 240`), several runs per difficulty (variance is real).
