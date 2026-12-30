# DESIGN: The Warden's Game — theme & story direction

Status: **proposed 12-27**, chosen by the user over five alternatives (frost/
history/grounded concepts rejected: "it's a fantasy game, should be wild and
new"). This doc replaces the frost/winter identity wholesale. Supersedes the
*setting* of DESIGN-hero-first.md and DESIGN-classic-rts.md (their mechanics
specs stay valid — this doc re-skins them).

Target audience: 4 adult players (the user + 3 friends) who like fantasy
worlds and fast, simple combat. Wild > grounded. No history lessons.

---

## 1. The pitch

Ancient Warden-builders harvest young civilizations — and every few
centuries they run a **Trial**: champions of rival species fight inside a
constructed world, and the Warden decides what becomes of the losers. You are
the champion. Death is cheap (your species keeps you in clone vats), the
lane creeps are exported specimen stock, the Town Hall is your ark-city, and
the Warden that runs the Trial watches from orbit and says nothing.

One line for the landing page: **"You are the specimen. The arena is the
experiment. Win, or be archived."**

## 2. The story frame

- **The Wardens** — incomprehensibly old machine-masons who collect
  civilizations the way a collector keeps stamps. They do not explain
  themselves. Their infrastructure is everywhere in the Trial world:
  observation monoliths at the map edges, a faint lattice in the sky,
  extraction beams that take the dead away.
- **The Trial** — the game itself, diegetically. Lanes = patrol corridors
  the Warden maintains. Creep waves = specimen stock released on a timer.
  Respawn = clone-vat gestation. Towers = trial pylons. Winning = your
  species is "preserved in the Archive"; losing = "sample terminated".
- **The twist (future content, not now)** — hooks for later chapters:
  the Archive is empty (the Wardens preserve no one; the Trial feeds
  something older); the Ninth intercepts a packet revealing the Trial is a
  rehearsal; the edge of the sample world is a wall, and escape is a
  possible win condition.

Tone: **ominous undertone, arcade-fast feel.** The Wardens are creepy; the
combat is punchy and quick. Nothing slows the game down for lore.

## 3. The four races

One race per player (4 base slots on every map = exactly 4 players; a 5th
race can be added if a 5th friend ever joins). Each race is a distinct
silhouette readable at RTS distance and on the minimap, and each maps to a
classic fast-combat role.

### The ORR — crystal-lattice titans *(tank / bruiser)*
Silicate beings grown from the Trial world's own crystal lattice. Slow,
heavy, unbreakable; they believe winning the Trial is ascension and fight
like it's holy.
- **Look:** obsidian/violet crystal plating, inner glow, geometric
  silhouettes, footfalls that crack the ground.
- **Hero:** a gravity-warping arbiter. Kit: Stasis Strike (dmg+slow),
  Crystal Aegis (shield), Tremor (AoE+slow); ULT **Judgment** — an orbital
  crystal lance / gravity well at a location.
- **Squad:** shard-warriors. Buildings: faceted crystal ark-vaults.

### The VESS — chitin swarm *(speed / aggro)*
Hive-minded insectoid warriors, exported as specimen stock. They don't know
they're in a Trial — they only know the hunger. (Dark undertone: the swarm
doesn't know it is also food.)
- **Look:** iridescent green/teal chitin, multi-limbs, acid jets, units that
  move in flocks.
- **Hero:** a brood-commander skirmisher. Kit: Venom Spit (dmg), Hunger
  Swarm (AoE), Chitin Surge (shield); ULT **The Hungry Dark** — a consuming
  zone of swarm.
- **Squad:** swarm drones that reinforce in packs. Buildings: resinous
  hive-spurs.

### The NINTH — machine-ascendant holograms *(tempo / nuker — the AI itch)*
The uploaded remnants of a civilization that digitized itself; the Trial
re-renders them as hard-light projections. They speak in packet-loss and
their magic is raw access to the Trial's own code. Their endgame: seize the
Core and overwrite the Wardens.
- **Look:** neon cyan/amber holograms with scanline flicker; deaths look
  like signal loss; creeps are wireframe constructs.
- **Hero:** a code-weaver. Kit: Discharge (dmg), Cascade (chain dmg),
  Noise Field (slow); ULT **ROOT ACCESS** — seize a zone: heavy AoE +
  enemy systems stutter.
- **Squad:** drone constructs. Buildings: server-obelisks.

### The VEIL — phase predators *(assassin / dread)*
Void-born hunters that slip between frames of reality. The Wardens'
containment on them failed long ago — they are the escaped specimen.
- **Look:** silhouettes with starfield inside, smoke trails, purple/black
  with silver edges; they partially swallow light.
- **Hero:** a between-walker. Kit: Shadow Step (blink strike), Entropy
  (dmg + armor shred), Mirage (decoy); ULT **Hour of the Hunter** — global
  blink to prey. *(Blink/decoy are small new effect types — Phase 2.)*
- **Squad:** phase-stalkers that flicker in and out. Buildings: lightless
  spires.

## 4. Mechanics mapping (diegetic reframe)

| Existing system | Warden's Game framing |
|---|---|
| Hero respawn timer (5 s + 1 s/min) | Clone-vat gestation — keep the numbers, rename the fiction |
| Lane creeps (3/side, 30 s) | Specimen stock released on a Warden timer; per-race skins |
| Creep camps / wild site | Guarded specimen pens; bounty = "specimen value" |
| Town Hall | Ark-city / seed-vault; razing it = "sample terminated" |
| Towers | Trial pylons |
| Gold / last-hit | Tribute & salvage; last-hit = "claim" |
| Item shop (B) | Warden supply cache / black-market drop pod |
| Hero levels | Attunement to trial-energy |
| Fog of war (LAN) | Observation static |
| Minimap | Warden tactical feed |
| Victory / defeat screens | "TRIAL COMPLETE — [race] preserved" / "SAMPLE TERMINATED" |
| Solo pause | "Time-out" |

## 5. Naming

**Game name candidates** (current "Frostbound" dies with the theme):
1. **TRIALGROUND** — recommended: short, punchy, says the whole premise.
2. **The Warden's Game** — the full-title alternative.
3. **ARKFALL** — if the ark-city framing should lead.
4. **SPECIMEN** — the cold-lab option.

**School re-skin** (data-driven in `abilities.gd`; effect types unchanged):

| Old school | New school | Notes |
|---|---|---|
| frost | **STASIS** | gravity/crystal holds — the Orr's signature |
| storm | **SURGE** | plasma/energy — the Ninth's signature |
| fire (planned) | **EMBER** | kept |
| nature (planned) | **BIOMASS** | the Vess |
| shadow (planned) | **VOID** | the Veil |
| holy (planned) | **RADIANCE** | — |

**Kit re-skin:** ex-Frostwarden kit → ORR arbiter (Stasis Strike / Crystal
Aegis / Tremor / Judgment — maps 1:1 onto existing effects). Ex-Stormcaller
kit → NINTH code-weaver (Discharge / Cascade / Noise Field / ROOT ACCESS —
maps 1:1). VESS and VEIL provisional kits reuse existing effect types
(damage/aoe/heal/shield/slow); their signature mechanics (blink, decoy,
haste) are flagged as small engine additions for Phase 2.

## 6. Maps / biomes

The Trial world is a constructed sample — nature that is *almost* real.

| Current map | New identity |
|---|---|
| Summer Meadow | **VERDANT SAMPLE** — curated terraces of overgrown jungle-meadow; too-perfect sunlight, observation monoliths at the edges |
| Frosthaven | **CINDER SAMPLE** — ash flats between two bases (replaces the winter map the user rejected) |
| Twin Lanes | **TWIN GATES** — a compact double-arena trial |

Shared world furniture: faint lattice in the sky, Warden monoliths at map
edges, specimen-extraction beams on deaths, clone-vat flash on respawn.

## 7. Art direction

- **Per-race palettes:** ORR obsidian-violet crystal · VESS iridescent
  green-teal chitin · NINTH neon cyan/amber hologram · VEIL starfield
  black/silver.
- **Arena world:** curated, slightly-too-symmetrical nature; the Warden
  furniture (monoliths, lattice, beams) is the only "machine" presence.
- **UI:** trial-HUD pass — Warden glyphs, race-colored accents,
  "preserved/terminated" end screens.
- **Regeneration list** (all through the existing chain — Z-Image sprites →
  TRELLIS2 buildings → animation sheets; fired in GPU-idle windows):
  4 races' unit/hero sprites + sheets, ark-pylon buildings, ground tiles,
  spell icons, opening-screen backdrop (the arena seen from orbit).

## 8. Build plan (phased, gate-tested per chunk)

- **Phase 0 — code only:** rename strings (menu, HUD, end screens), school
  + kit re-skins in `abilities.gd`, 4-race picker in Hero Arena (VESS/VEIL
  provisional kits), map renames, trial framing on victory/defeat. Tests
  updated. No art needed — the game plays immediately under the new name.
  Scope note: in-world building/unit display names (Town Hall, Worker,
  Footman…) and the menu/opening backdrop art stay as-is until the Phase 1
  art pass — Phase 0 reframes meta strings only (title, modes, maps, kits,
  schools, end screens, objective hints). Shipped 12-27: game name strings
  TRIALGROUND, kits orr/vess/ninth/veil (+ROSTER cycle for unpreferring
  joiners/AI), schools stasis/surge (+biomass/void provisional).
- **Phase 1 — first identity:** ORR + NINTH full art pass + map re-skin +
  opening screen. (GPU-idle scheduling.)
- **Phase 2 — full roster:** VESS + VEIL art; new effect types (blink,
  decoy, haste) for their signature spells.
- **Phase 3 — Warden meta layer:** lore lines on opening/end screens,
  ambient Warden tone (the synth already exists), optional Archive screen.
- **Public repo rename** (`frostbound` → new name) is a separate decision
  the user makes when ready — repo URL, Pages, and Releases all follow.

## 9. Open questions for the user

1. Race roster OK as-is (Orr / Vess / Ninth / Veil)? Swap anything?
2. Game name: TRIALGROUND, or another candidate?
3. Classic mode under the frame: it becomes the Wardens' **old-format
   trial** (bigger armies, workers = tenders) — keep both modes, or focus
   Hero Arena?
4. Tone check: ominous-undertone + arcade-fast feel — right?
