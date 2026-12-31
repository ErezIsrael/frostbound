# INTAKE — user requests feeding the dev loop

User surface for the pipelined dev protocol. Add a request here (or just say it in
the dev chat — it files it here). The loop converts each item into a BACKLOG chunk
with acceptance criteria; the tester verifies new work against those criteria.
Priority = order in this file (P1 first).

## Format

```
- [ ] P1 | scope: classic/arena/both/presentation/art/balance | one-line request
      done-looks-like: <observable acceptance criteria, optional>
      notes: <optional — "don't touch X", "needs my login", "art-heavy">
```

## Open requests (user fills — examples below, delete when real ones arrive)
- [x] P1 | arena/presentation | Map should have height difference with a visibility mechanism (user 12-31, said in chat)
      done-looks-like: maps carry visible elevation features; sight lines are blocked by terrain and high ground extends vision (fog marking + unit hiding); suite green incl. a new elevation_visibility_test
      notes: SHIPPED 12-31 — probe verdict: noise relief alone never occludes at unit-vision range (0 blocked pairs <=18 m at amp 2.4-5.0), so each map got seeded ridge/hill features (Terrain.set_features capsules) + Terrain.sight_blocked/vision_radius wired into _mark_vision + unit LOS gating; fog now ON by default in solo too (F toggles); fog quads ride the terrain

- [x] P1 | art | Town hall palette redo (first live in-game report 12-30: "the blue castel dosen't look good, redo it's colors")
      done-looks-like: town_hall.glb regenerated in warm sandstone/basalt + teal Warden accents (no blue-crust toy-castle read); buildings3d_test + suite green; deployed to laptop
      notes: SHIPPED 12-30 — chain ran detached (job townhall_palette), wake session landed 161c7b0+5efc4e3 + deployed; verified on target GPU (laptop base shot: warm sandstone keep, basalt roofs, no blue crust); suite 63/63 + LAN; iterate via the in-game report channel

- [x] P1 | arena/presentation | Map structure overhaul (user 12-27: "I don't get the map" vs Dota 2 / classic RTS)
      done-looks-like: proposed package M1+M2 (DESIGN-map-structure.md): waypoint 3-lane skeleton + jungle-quadrant camps + river band + wild-site-as-objective; creeps march real paths; suite green
      notes: SHIPPED 1b98545+c75fa38 (gate PASS cycle 2 — ring-closure defect fixed; suite 50/50 + 3-proc LAN). M3-M5 await approval; decisions log in the design doc

- [x] P1 | presentation | Re-theme the game as "The Warden's Game" (user-locked 12-27, said in chat): alien Warden Trial arena, 4 specimen races (Orr/Vess/Ninth/Veil), working name TRIALGROUND; frost + grounded/history concepts rejected
      done-looks-like: Phase 0 code-only re-theme plays under the new identity (title/modes/maps/kits/schools/end screens), full suite green
      notes: SHIPPED 68c44f0+d2da5ce (gate PASS cycle 2, suite 45/45+LAN). spec DESIGN-wardens-game.md; in-world building names + race art land in Phase 1 (GPU-idle windows); public repo rename is a separate later decision

- [x] P1 | presentation/both | 12-28 playtest feedback — 5 complaints: units look like cardboard 2D / map still flat with unnatural cubes+artifacts / buildings placeable anywhere + appear instantly without workers + trees end up inside / monotonous flat colour / no hero respawn chamber
      done-looks-like: map reads organic + colourful with relief, buildings constrained to valid ground + raised under construction, hero re-forms in a story chamber, crowds don't march in lockstep; suite green
      notes: SHIPPED 12-28 — MA colour 260f1ec, MC relief 961dfe1, MB organic rocks dd48b0b, ME placement 4b296a0, unit naturalness 20951af, respawn chamber 709f1bd, hedge organicism 22b81f8, construction 44c0637 (run_suite 58/58 = 56 _test.tscn + LAN pair, head 44c0637). Units #1 (cardboard 2D) SHIPPED via the 3D route — root-caused (stale pre-regen GLBs + a body-scale overwrite) and flipped to 3D models on the target GPU; open-source rig pipeline; detail in the internal build log

## Filing rules (dev loop obeys these)

1. Ambiguous item → ask the user a choice card BEFORE building anything.
2. Items blocked on the user (logins, purchases) stay parked with the reason stated.
3. Art-needs items ALSO get queued in the art queue so the GPU lane can pre-generate
   assets during chat-idle windows (gpu_job_watch.sh fire + wake).
4. Every intake item that ships gets its acceptance criteria echoed in the
   test-gate task line, so the tester judges the right thing.
5. This file is the pilot location (gaming project). If the pattern proves out,
   generalize to a house-wide agent-home INTAKE.md convention.
6. **Empty-queue protocol (12-27):** when the last request ships and no Open
   request remains, the dev chat posts "intake is empty — drop ideas, or I
   brainstorm myself", ends its turn, and arms `tools/intake_timer.sh` (600 s,
   direct `nohup ... &` job). If the user stays silent 10 min, the timer wakes
   the chat into the self-brainstorm (the agent-home intake-brainstorm prompt):
   research + screenshot comparison → 3–6 ranked ideas filed under
   "## Self-brainstorm suggestions (awaiting user approval)". Those are
   PROPOSALS — the user promotes (→ backlog chunk) or drops them; nothing is
   built without approval. No re-brainstorm while unreviewed suggestions exist.
7. **User-triggered brainstorm (12-27):** the user asked the dev chat to collect tasks, compare fresh F12/selftest snaps against Dota 2 / AoE IV / Stormgate reference shots, and propose ideas. The six proposals below are the result — PROPOSALS only, promote or drop.

## Self-brainstorm suggestions (awaiting user approval)

All five PROMOTED to BACKLOG.md on 12-27 (user: "all") — the section
"Promoted from self-brainstorm 12-27 (evening)" in BACKLOG is the live list;
consume top-down. Nothing further to approve here. No re-brainstorm while
promoted work is in flight.
