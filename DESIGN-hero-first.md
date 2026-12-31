# Frostbound — Model C: Hero-First, Army-Light

Decision 2026-12-23: Frostbound pivots from "classic-RTS play" to a **middle-ground
Dota 2 × classic RTS** game. Chosen model: **C — hero-first, army-light** (lowest
mechanical barrier, short LAN-friendly matches, hero skill shots shine).
The classic-RTS systems research stays valid in `DESIGN-classic-rts.md` — much of it is
reused, reframed.

## 1. Pillars

1. **The hero is the game.** One hero per player, Dota-style depth (ability
   kit + item actives), carried by a small semi-autonomous squad.
2. **Low micro burden, high decision density.** Few units to command; the
   skill is in *when/where* the hero fights, not in managing 40 workers.
3. **Short matches.** 15–20 min target on LAN with friends; decisive objectives.
4. **Everything open source / original.** Mechanics only, no proprietary assets
   or names (unchanged legal rule).

## 2. Core loop

Hero levels up → buys/earns items → squads push with the hero → contest
neutral objectives → win condition reached before the enemy does.

## 3. Systems (what changes vs. current Frostbound)

### Hero (Dota-ward, biggest change)
- Keep: levels, XP-to-nearest-hero, respawn at altar, cleave/Nova/Heal as a
  starting kit.
- Add: **4–6 ability slots** with cooldowns + mana (new resource for hero only;
  mana regen per level/items), cast ranges, target selection (point/target/AoE),
  level cap 16–25 (Dota-ish pacing, not the classic cap of 10).
- **Items:** 6-slot inventory, gold from last-hits + kills + passive trickle;
  shop at base + item drops from neutral camps. Item actives are the Dota hook
  (blink-dash, burst heal, AoE nuke). Start with ~8 items.
- Death: respawn timer scales with level (Dota-style), gold bounty to killer.
  Altar stays as respawn anchor (keeps the classic flavor).

### Army-light squads
- Keep barracks, but **2–3 unit types max per side**, cheap, and **semi-autonomous**:
  they follow the hero and fight what the hero fights (guard/escort AI), rather
  than requiring individual orders. They are *presence + frontline*, not an army.
- Cap: food system simplified or dropped — squad size = number of barracks/trained
  slots (e.g. max 4–6 units + hero). No worker economy feeding them.
- Workers/economy/mining/lumber: **removed from the main loop** (kept in code as
  an optional "legacy" mode if ever wanted; don't invest further).

### Economy (Dota-style)
- **Gold sources:** passive trickle (~1 g/s), last-hits on lane creeps/neutral
  camps (gold + XP), kill bounties (scaled by streak/death count — Dota-style
  comeback mechanic), optional objective grants.
- **No workers, no mines, no lumber.** Blacksmith upgrades become an item-shop
  feature or are dropped in favor of items.

### Map & objectives (new)
- One compact map (~1.5× current arena), **1–2 lanes or open field** with:
  - **Auto-spawning creeps** on a timer (Dota lane creeps): give XP/gold to
    last-hitter, push toward the enemy. This is the pressure/pace engine.
  - **Towers** already exist — keep as lane/base objectives; destroying them
    opens paths. Tower damage scales with game time so matches can't stall.
  - **2–3 neutral camps** (creep pinatas with item drops — the classic creep-camp idea,
    Dota rune-ish contested neutrals).
  - **Win condition:** destroy enemy town hall/core (the classic win condition, keeps it
    readable) — *not* throne-time; add a 20-min sudden-death escalation
    (creeps/towers buff) so games resolve.
- Fog of war already implemented — keep as-is; it matters more here.

### Match flow
- Menu: pick side/map; 1v1 or 2v2 (friends on LAN). Hero choice = 2–3 starting
  heroes with different kits (reuse ability system).
- Start: hero at base + 2 squads already trained (skip the boom phase).
- Target pace: first blood by minute 3, item timings by minute 8–10, core fight
  by minute 15.

## 4. Reuse map (existing `game/` code)

| Existing | Fate in Model C |
|---|---|
| combat_rules.gd (matrix + armor) | keep — Dota uses simpler math, but it's tested and fine |
| unit.gd / hero (levels, XP, respawn, abilities) | extend: mana, ability slots, items, bounty |
| tower, building.gd | keep (objectives) — towers are buildable in Hero Arena too (user decision 12-26); all other construction stays Classic-only |
| barracks | simplify: train squad units, escort AI |
| arena.gd, camera, selection | keep; selection simplifies (fewer unit types) |
| fog of war | keep as-is |
| enemy AI | retarget: AI plays hero-first (lane push, camps, item timings) |
| worker/gold_mine/tree economy | dormant — remove from main loop, don't extend |
| hud.gd | rework: hero portrait/HP/mana/items panel replaces resource bar |
| ENet host-authoritative layer | keep; verify with 2 clients now more important |

## 5. Build order (proposed)

1. Hero mana + ability-cooldown HUD + 3rd ability (quick win on existing hero).
2. Lane creeps spawner + last-hit gold/XP + bounties (new `creep_spawner.gd`).
3. Item shop + 4–6 starter items incl. 2 actives.
4. Squad escort AI (units follow hero) + squad cap.
5. Neutral camps + drops.
6. Match flow: win condition + 20-min escalation + restart.
7. AI retarget (hero-first behavior), then 2-client LAN verification.

## 6. Open questions (defaults chosen, overridable)

- Map style: **default = 2 simple lanes** (clearest pace), open-field variant later.
- Hero count at start: **2 kits** (tank-cleave existing + one ranged nuker).
- Team sizes: **1v1 first**, 2v2 after LAN verification.
- Food cap: drop entirely (squad slots replace it).
- Name: keep "Frostbound" working title.