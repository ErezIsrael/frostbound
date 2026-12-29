extends RefCounted
## Spell/ability data + hero kits for the Trial (theme: DESIGN-wardens-game.md).
##
## Four rival specimen races, one kit each = 3 spells + 1 ultimate:
##   orr   — crystal-lattice titans      (school: stasis,  melee tank)
##   vess  — chitin swarm                (school: biomass, speed skirmisher)
##   ninth — machine-ascendant holograms (school: surge,   ranged nuker)
##   veil  — phase predators             (school: void,    assassin)
## VESS/VEIL kits are provisional: their spells reuse the existing effect
## vocabulary (damage/aoe/heal/shield/slow); signature mechanics (blink,
## decoy, haste) arrive in Phase 2 together with real art.
##
## Effect types, resolved in unit.gd `cast_spell`:
##   damage     — instant damage to one target unit
##   aoe_damage — instant damage to enemy units within `radius` of a point
##   heal       — restore hp to the caster or a target unit
##   shield     — grant temporary shield hp (absorbs damage, then decays)
##   slow       — cut a target's (or an area's) movement speed for `duration`
##
## Target kinds:
##   "enemy"    — one enemy unit (selected, else nearest in range)
##   "self"     — the caster
##   "self_aoe" — area around the caster
##   "point"    — area at a ground location

const SPELLS := {
	# ---------- Orr Arbiter (stasis, melee tank) ----------
	"stasis_strike": {
		"name": "Stasis Strike", "school": "stasis", "desc": "Pin a foe in stasis: damage + slow.",
		"mana": 30.0, "cooldown": 8.0, "range": 9.0, "target": "enemy",
		"effects": [{"type": "damage", "amount": 40.0},
					{"type": "slow", "factor": 0.5, "duration": 3.0}],
	},
	"crystal_aegis": {
		"name": "Crystal Aegis", "school": "stasis", "desc": "Facet your body in living crystal (temporary hp).",
		"mana": 40.0, "cooldown": 20.0, "range": 0.0, "target": "self",
		"effects": [{"type": "shield", "amount": 120.0, "duration": 6.0}],
	},
	"tremor": {
		"name": "Tremor", "school": "stasis", "desc": "Crack the ground around you: AoE damage + slow.",
		"mana": 55.0, "cooldown": 14.0, "range": 0.0, "target": "self_aoe", "radius": 6.0,
		"effects": [{"type": "aoe_damage", "amount": 50.0},
					{"type": "slow", "factor": 0.6, "duration": 2.0}],
	},
	"judgment": {
		"name": "Judgment", "school": "stasis", "ultimate": true,
		"desc": "ULTIMATE — an orbital crystal lance at a location: heavy AoE damage + strong slow.",
		"mana": 100.0, "cooldown": 60.0, "range": 22.0, "target": "point", "radius": 8.0,
		"effects": [{"type": "aoe_damage", "amount": 90.0},
					{"type": "slow", "factor": 0.4, "duration": 4.0}],
	},

	# ---------- Vess Skirmisher (biomass, speed skirmisher) — provisional ----------
	"venom_spit": {
		"name": "Venom Spit", "school": "biomass", "desc": "Spit corrosive bile at a foe.",
		"mana": 25.0, "cooldown": 6.0, "range": 10.0, "target": "enemy",
		"effects": [{"type": "damage", "amount": 45.0}],
	},
	"hunger_swarm": {
		"name": "Hunger Swarm", "school": "biomass", "desc": "Release the swarm around you: AoE damage.",
		"mana": 45.0, "cooldown": 12.0, "range": 0.0, "target": "self_aoe", "radius": 5.5,
		"effects": [{"type": "aoe_damage", "amount": 45.0}],
	},
	"chitin_surge": {
		"name": "Chitin Surge", "school": "biomass", "desc": "Harden your carapace (temporary hp).",
		"mana": 35.0, "cooldown": 16.0, "range": 0.0, "target": "self",
		"effects": [{"type": "shield", "amount": 100.0, "duration": 5.0}],
	},
	"hungry_dark": {
		"name": "The Hungry Dark", "school": "biomass", "ultimate": true,
		"desc": "ULTIMATE — a consuming zone of swarm at a location: heavy AoE damage.",
		"mana": 110.0, "cooldown": 65.0, "range": 22.0, "target": "point", "radius": 8.0,
		"effects": [{"type": "aoe_damage", "amount": 100.0}],
	},

	# ---------- Ninth Weaver (surge, ranged nuker) ----------
	"discharge": {
		"name": "Discharge", "school": "surge", "desc": "Plasma bolt: heavy single-target damage.",
		"mana": 35.0, "cooldown": 6.0, "range": 11.0, "target": "enemy",
		"effects": [{"type": "damage", "amount": 70.0}],
	},
	"cascade": {
		"name": "Cascade", "school": "surge", "desc": "Bolt a foe; it cascades to nearby enemies.",
		"mana": 55.0, "cooldown": 12.0, "range": 10.0, "target": "enemy",
		"effects": [{"type": "damage", "amount": 55.0},
					{"type": "aoe_damage", "amount": 35.0, "radius": 5.0}],
	},
	"noise_field": {
		"name": "Noise Field", "school": "surge", "desc": "Crackling interference field around you slows enemies.",
		"mana": 45.0, "cooldown": 18.0, "range": 0.0, "target": "self_aoe", "radius": 7.0,
		"effects": [{"type": "slow", "factor": 0.5, "duration": 3.0}],
	},
	"root_access": {
		"name": "ROOT ACCESS", "school": "surge", "ultimate": true,
		"desc": "ULTIMATE — seize a zone: enemy systems stutter under very heavy AoE damage.",
		"mana": 120.0, "cooldown": 70.0, "range": 22.0, "target": "point", "radius": 9.0,
		"effects": [{"type": "aoe_damage", "amount": 130.0}],
	},

	# ---------- Veil Hunter (void, assassin) — provisional ----------
	"shadow_slash": {
		"name": "Shadow Slash", "school": "void", "desc": "Strike from between frames.",
		"mana": 30.0, "cooldown": 7.0, "range": 9.0, "target": "enemy",
		"effects": [{"type": "damage", "amount": 60.0}],
	},
	"entropy_field": {
		"name": "Entropy Field", "school": "void", "desc": "Decay around you: damage + slow.",
		"mana": 45.0, "cooldown": 14.0, "range": 0.0, "target": "self_aoe", "radius": 6.0,
		"effects": [{"type": "aoe_damage", "amount": 30.0},
					{"type": "slow", "factor": 0.6, "duration": 2.5}],
	},
	"veil_walk": {
		"name": "Veil Walk", "school": "void", "desc": "Slip halfway out of reality (temporary hp).",
		"mana": 30.0, "cooldown": 12.0, "range": 0.0, "target": "self",
		"effects": [{"type": "shield", "amount": 80.0, "duration": 4.0}],
	},
	"hour_hunter": {
		"name": "Hour of the Hunter", "school": "void", "ultimate": true,
		"desc": "ULTIMATE — the hunt opens at a location: heavy AoE damage + slow.",
		"mana": 115.0, "cooldown": 70.0, "range": 22.0, "target": "point", "radius": 9.0,
		"effects": [{"type": "aoe_damage", "amount": 85.0},
					{"type": "slow", "factor": 0.5, "duration": 3.0}],
	},
}

const KITS := {
	"orr": {
		"name": "Orr Arbiter", "role": "Melee tank", "school": "stasis",
		"desc": "A crystal-lattice titan of the Orr — holds space with stasis, aegis, and tremor.",
		"spells": ["stasis_strike", "crystal_aegis", "tremor"], "ultimate": "judgment",
		"sprite": "res://art/heroes/hero_frostwarden.png",  # PLACEHOLDER art until Phase 1
		"mana_max": 100.0, "mana_regen": 2.0,
	},
	"vess": {
		"name": "Vess Skirmisher", "role": "Speed skirmisher", "school": "biomass",
		"desc": "A hive-minded chitin warrior — swift, many, and always hungry.",
		"spells": ["venom_spit", "hunger_swarm", "chitin_surge"], "ultimate": "hungry_dark",
		"sprite": "res://art/heroes/hero_frostwarden.png",  # PLACEHOLDER art until Phase 1
		"mana_max": 110.0, "mana_regen": 2.0,
	},
	"ninth": {
		"name": "Ninth Weaver", "role": "Ranged nuker", "school": "surge",
		"desc": "An uploaded remnant of the Ninth — burst damage written straight into the Trial.",
		"spells": ["discharge", "cascade", "noise_field"], "ultimate": "root_access",
		"sprite": "res://art/heroes/hero_stormcaller.png",  # PLACEHOLDER art until Phase 1
		"mana_max": 120.0, "mana_regen": 2.5,
	},
	"veil": {
		"name": "Veil Hunter", "role": "Assassin", "school": "void",
		"desc": "A phase predator that slips between frames — pick it off before it picks you off.",
		"spells": ["shadow_slash", "entropy_field", "veil_walk"], "ultimate": "hour_hunter",
		"sprite": "res://art/heroes/hero_stormcaller.png",  # PLACEHOLDER art until Phase 1
		"mana_max": 115.0, "mana_regen": 2.2,
	},
}

# Roster order: the Warden assigns kits to unpreferring joiners by cycling
# this list (arena.gd _setup_side); the picker iterates KITS in this order.
const ROSTER := ["orr", "vess", "ninth", "veil"]

# Ordered ability list for a kit (3 spells, then the ultimate).
static func kit_abilities(kit_id: String) -> Array:
	var k: Dictionary = KITS.get(kit_id, {})
	var out: Array = []
	for s in k.get("spells", []):
		out.append(s)
	var ult: String = k.get("ultimate", "")
	if ult != "" and SPELLS.has(ult):
		out.append(ult)
	return out

static func spell(id: String) -> Dictionary:
	return SPELLS.get(id, {})
