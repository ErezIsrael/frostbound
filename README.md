# Frostbound

A hero-first RTS/MOBA hybrid in the spirit of classic real-time strategy and Dota —
built with [Godot 4.8](https://godotengine.org) + GDScript, playable solo against AI
or over LAN with 2–5 players.

**Landing page:** https://ErezIsrael.github.io/frostbound/

![Frostbound screenshot](docs/assets/screenshot.png)

## Two modes, one engine

| Mode | What it is |
|---|---|
| **Classic** | The RTS layer: workers, gold/lumber economy, six buildings, creep camps with item drops, fog of war, scripted enemy AI. Raze the enemy Town Hall to win. |
| **Hero Arena** | The Dota-like layer: one hero per player with a 3-spell kit + ultimate, lane creeps, last-hit gold, an item shop, hero bounties, and a tiered escort squad. |

Practice vs AI (Easy/Normal/Hard) is the primary loop; both modes support LAN.

## What's in the box

- **Hero kits + elemental magic** — data-driven abilities (`game/scripts/abilities.gd`):
  Frostwarden (Frost tank) and Stormcaller (Storm nuker) today; Fire/Nature/Shadow/Holy planned.
- **Host-authoritative ENet multiplayer** — verified between two and three real processes;
  replicated spawns, economy, spells, building deaths, and disconnect-forfeit handling.
- **Classic-RTS-accurate combat math** — attack-type × armor-type matrix + armor factor
  (`game/scripts/combat_rules.gd`, unit-tested).
- **Fully procedural audio** — every SFX and the ambient music loop are synthesized at
  runtime as 16-bit PCM (`game/scripts/sound.gd`). No audio files anywhere.
- **AI-generated 3D + 2D art** — buildings/units via a local TRELLIS2 pipeline, sprites
  via Z-Image Turbo, sprite-sheet animation, terrain relief and prop scatter.
- **29 headless test scenes** + a two-/three-process LAN game test
  (`game/tests/`, run with headless Godot).

## Repository layout

```
game/            the Godot project (open project.godot, press F5)
  scenes/ scripts/ shaders/ tests/ art/
docs/            this landing page (served by GitHub Pages)
tools/           the art/asset generation pipeline (Python; GPU steps optional)
DESIGN-*.md      design research + the live hero-first spec
```

The heavy intermediates of the art pipeline (raw 3D volumes, rig experiments,
raw generations) are gitignored — `tools/` can regenerate them.

## Running

1. Install **Godot 4.8** (any platform).
2. Open `game/project.godot` in the editor and press F5 — or:
   ```sh
   godot --path game
   ```
3. Solo: pick a mode → map → (Hero Arena: hero) → play.
   LAN: one player hosts, friends join by IP.

Headless checks:
```sh
godot --headless --path game tests/solo_test.tscn
```

## Status

Actively developed. The vertical slice is feature-complete for a playtest build
(economy, heroes, spells, AI, LAN, win conditions, presentation); the roadmap is
world density → animation depth → team identity → HUD fidelity → feedback/atmosphere.

## Credits & legal

- Engine: [Godot](https://godotengine.org) (MIT).
- Art: generated with open/local pipelines (Z-Image Turbo, TRELLIS2); animation clips
  from Mixamo. No third-party game assets.
- Sound: 100% synthesized in code — zero audio assets.
- Frostbound is a fan project inspired by classic RTS/MOBA *mechanics*. It is not
  affiliated with, endorsed by, or using assets/names from any existing game franchise.
