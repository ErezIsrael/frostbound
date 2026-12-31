# Project: Classic RTS — Research & Design

Created 2026-12-23. Goal: build a game in the style of the classic early-2000s RTS that defined the genre — this project's reference game.
Legal note: mechanics are not copyrightable; the reference game's name, art, unit names, campaign story and assets are proprietary. Original content required (or treat as personal learning project).

## 1. Core systems to replicate

### Economy
- Two resources: **gold** (fixed gold mines; workers gather and return) and **lumber** (trees, distance-based gather rate).
- **Food/supply cap** (~100): farms/buildings raise it; upkeep tiers (low/med/high) tax income at high army sizes — anti-turtle mechanic.
- Workers are the only gatherers; they can be killed; base trades workers for map control.

### Races (asymmetric)
- 4 factions with distinct building trees, unit rosters, playstyles: Human, Orc, Night Elf, Undead.
- Structural quirks to copy the *idea* of: Undead corpse-based tech, NE buildings grow from trees, Orc burrowing, etc.

### Combat math (researched + verified 12-23, implemented in `game/scripts/combat_rules.gd`)
- **Damage pipeline:** base damage → × (attack type vs armor type multiplier) → × armor factor.
- **Armor formula** (DefenseArmor = 0.06):
  - positive armor: reduction = armor×0.06 / (1 + armor×0.06) → taken = dmg / (1 + 0.06×armor)
  - negative armor: taken = dmg × (2 − 0.94^(−armor)), capped at −20 armor (+71%)
  - worked example: 50 magic vs heavy armor 2 → 50×2.0×0.893 = 89.3 ✓ (unit test checks this)
- **Damage matrix (attack → armor, %):**

| Attack | Light | Medium | Heavy | Fortified | Hero | Unarmored |
|---|---|---|---|---|---|---|
| Normal | 100 | 150 | 100 | 70 | 100 | 100 |
| Pierce | 200 | 75 | 100 | 35 | 50 | 150 |
| Siege | 100 | 50 | 100 | 150 | 50 | 150 |
| Magic | 125 | 75 | 200 | 35 | 50 | 100 |
| Chaos | 100 | 100 | 100 | 100 | 100 | 100 |
| Hero | 100 | 100 | 100 | 50 | 100 | 100 |
| Spell | 100 | 100 | 100 | 100 | 70 | 100 |

- Sources: pitpeon.com/classic/rules/armor (formulas + worked example), unitstatistics.com (matrix). The reference game's official site is dead (DNS); its fan wikis are blocked from this egress.
- Implemented: units + buildings have HP/armor/armor_type; units have attack_type/damage/range/cooldown; auto-acquire within aggro range; attack orders; attack-move (X); HP bars; death + removal; unit separation (no stacking).

### Heroes (signature innovation)
- One hero per player, trained from a hall; levels 1–10; XP from kills; ~3 abilities + 1 ultimate learned on level-up.
- 6-slot inventory; items from creep drops, shops, minion kills.
- XP: nearby friendly units split kill XP; diminishing XP from high-level creeps (80% at L1 → 0% at L5).
- Death = respawn timer at altar, gold/XP penalty-ish; hero is the army's anchor.

### Map & world
- **Creep camps**: neutral XP/gold/item pinatas; creep aggro range; camps don't respawn until left alone ("creep lockdown").
- **Day/night cycle**: regen + vision shift (NE/Undead night-oriented, Human/Orc day-oriented).
- Fog of war; expansion gold mines (contested); neutral hireables (mercenary camps, etc.).

### Feel / UX details people remember
- A-move (attack-move), auto-acquire, formation movement, control groups, selection groups.
- Spell cast ranges, visible unit collision sizes, queueing commands, right-click-to-move.
- Campaign structure + (ambitious) map-editor culture — the reference game's real legacy (birth of MOBA/TD).

## 2. Build-path options (researched 12-23)

| Path | Notes |
|---|---|
| **Godot + own code** | Free/open, fast prototyping, good 2D/3D RTS tooling; build every system ourselves. Fits open-source-only rule. |
| **Stratagus** | GPL C/Lua engine that shipped games (WC2 clone); working base, legacy codebase. |
| **Warsmash** | Open-source Java/LibGDX engine emulating FT gameplay; good for studying real mechanics. |
| **permafrost-engine** and similar projects | Newer open reimplementations of the reference game (C/OpenGL, zero proprietary assets) — reference material. |

## 3. Key technical problems (research targets)
- Group pathfinding + collision avoidance for hundreds of units (flow fields vs. per-agent A*).
- Deterministic lockstep networking (the classic-RTS multiplayer approach) — defer; single-player first.
- Combat/damage matrix balancing.
- Fog of war + vision sharing.

## 4. Suggested scope for prototype #1
One map, one or two races, ~8 units each, 1–2 heroes with 3 spells, gold+lumber economy, 2 creep camps, day/night off. Validate the gather→build→fight→hero-progress loop before art/polish.

## Sources
- classic.battle.net/war3 FAQ & basics (day/night, heroes)
- Unit-stat wikis + Liquipedia Races (reference research; blocked from this egress)
- ntgame.com Reforged units/army-composition guide (attack×armor matrix)
- Community creep-routes guide (XP scaling numbers)
- warsmash.net, Stratagus (libregamewiki), permafrost-engine, openwar3.vercel.app
- Ars Technica design-history coverage of how the genre's classic RTS birthed MOBA/TD