# DESIGN: Map structure — why our maps read wrong, and the plan

Status: **M1+M2 SHIPPED 12-27** (1b98545 + c75fa38, gate PASS cycle 2, suite
50 tests, public head c75fa38). M3-M5 remain proposed-not-approved. Decisions
taken while building (user can override): two-faction games split the creep
wave across the three lanes (1 creep/lane, economy-neutral); the river is
purely visual for now (the wild site stays the objective — no new mechanics);
M4 (classic expansions) waits until the arena skeleton has a playtest verdict.
Grounded in the code (`arena.gd` lane/camp logic) + mapping theory research
(classic-RTS pathing-structure essays, Dota 2 map guides). Public-safe: the
classic RTS is referred to generically per the repo naming rule.

## 1. What our maps actually are (code truth)

- **Flat open field.** Hills are off (`terrain_amp: 0.0` — the heightfield
  broke rendering on the target GPU once; the ground is a flat baked quad).
- **"Lanes" are straight beelines, not structure.** Lane creeps get
  `march: enemy_base` — a single straight line from each base to the next.
  2 players = one head-on line; 4 players = a diamond loop of four straight
  lines crossing at the center. The P7 "road" ribbons are *paint* on those
  lines; nothing about the terrain funnels movement.
- **Camps are symmetric scatter, not territory.** 7 camp spots (center large,
  four diagonals, three axis-small) + the wild site — placed by symmetry, not
  by what they contest or who they funnel toward.
- **No landmarks, no tiers, no expansions, no verticality.** One mine + the
  wild site; no river, no high ground, no chokes, no tower tiers, no timed
  objectives. Bases are a Town Hall plus whatever the player builds.
- Units beeline (no pathfinding — open backlog item), so today NOTHING on the
  map can shape movement even if we painted it.

## 2. Why the reference maps read well (research)

- **Structure dictates flow.** The classic RTS mapping theory splits maps into
  open / semi-open / structured: in open maps "the flow of the game arises
  purely from the placement of camps, the relative distances, and the
  composition of the creeps"; in structured maps (defined pathways, choke
  points, raised middle ground) "the structure dictates the flow." Even the
  best open maps earn their readability from *deliberate* camp placement and
  distance — ours places camps by symmetry, which is the structureless case
  without the deliberate placement.
- **Lanes are the skeleton.** Dota 2's map is a three-lane triangle (top /
  mid / bot) split by a river, with tower tiers along each lane and jungle
  quadrants between them. The geometry is legible at a glance: you instantly
  know where the action will be and what is contested. Our straight lines on
  an empty field have no skeleton.
- **Landmarks give rhythm.** River, Roshan pits, runes, outposts — focal
  points that the map is organized around and that time the match. Our only
  focal point is the wild site, and nothing frames it.
- **Verticality is information.** High ground = vision + defense; ramps =
  choke drama. Flat maps lose a whole dimension of reading.
- **Coherence.** The references are themed places (tileset zones, faction
  sides); ours is one ground tile with props on it. The P1-P12 presentation
  work decorated the field; it did not give it a shape.

## 3. The plan (ranked chunks, engine-feasible)

Constraints honored: flat ground stays flat (GPU trap), opaque vertex-color
decals only (alpha blends break on the target driver), units beeline unless
we script their paths, one committable chunk each, gate-tested.

- **M1 — Lane skeleton (Hero Arena).** Replace single-march creeps with
  waypoint paths: three lanes (top / mid / bot) between the two bases,
  creeps marching waypoint-to-waypoint (`march` becomes a path array in
  `unit.gd`), road ribbons + prop clearance following the real paths, camps
  relocated into two jungle quadrants between the lanes. The single biggest
  "reads like a real map" win. *Scope: code + map data + decal art.*
- **M2 — River + central objective.** An opaque river band across the middle
  (vertex-color ribbon, bridge crossings where lanes cross) and the wild site
  reframed as the river objective — a contested focal point that gives the
  map rhythm. *Scope: decal art + light code (objective framing).*
- **M3 — Tower tiers.** Pre-placed tower foundations per lane near each base
  (Dota-style defensive skeleton); buildable slots instead of free placement
  in Hero Arena. *Scope: light-to-medium code.*
- **M4 — Expansions (Classic mode).** Main mine + a natural expansion with a
  guarded camp between them, laid out like the reference's main/natural
  structure — the open-map case done *deliberately* (camp placement +
  distance as the flow-shaper). *Scope: map data + light code.*
- **M5 — Terrain structure pass (deferred, risky).** Hills/ramps via the
  heightfield — the biggest visual win but the one that broke the target GPU
  before; only with the user's F12 wide-shot verification channel, and only
  after M1-M4 land.

Recommended order: **M1 + M2 as one map-structure push** (skeleton + focal
point land together — the map starts reading as a place), then M3, then M4,
M5 last.

## 4. Decisions log

1. **Scope (user, 12-27): M1+M2 package** — shipped; M3 (tower tiers), M4
   (classic expansions), M5 (terrain/hills) await approval.
2. **Lane count, two-faction games:** wave splits 1 creep per lane across
   mid/top/bot (LAN 3+ sides: ring chords, one lane per side pair).
3. **River:** purely visual for now; gameplay element (slow zone / timed
   spawn) is a later option, not built.
4. **Classic mode:** M4 expansions deferred until the arena skeleton gets a
   playtest verdict.

## Dota 2 reference (user-supplied, 12-29)
Keep the Dota 2 map as the layout north-star: bases in OPPOSITE corners
(long diagonal = mid lane); the river is a BIOME DIVIDER (two halves,
distinct palettes); three lanes in a closed loop with jungle quadrants of
camps between; dense hand-authored terrain (tree clusters, rock gardens,
paths hugging lanes) not uniform grass. Current-map gaps: bases at
mid-edges, single green biome, sparser mid-ground. Verify layout changes
with tools/snap_tour.sh (full-map overhead pose).

## Classic RTS reference (user-supplied, 12-29)
Second reference alongside Dota 2. Classic-RTS lessons: a CENTRAL plaza/fountain
centerpiece; symmetric path quadrants (a cross/loop of dirt paths) dividing
the map; dense TREE CLUSTERS forming woods between paths; brown-dirt ground
with grass patches; a WATER BORDER ringing the map. Blend with Dota:
opposite-corner bases + river biome divider + 3 lanes + jungle camps.
Current-map gaps vs the blend: no central centerpiece/fountain, no water
border, path layout not quadrant-symmetric, single biome.
