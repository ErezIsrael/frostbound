extends RefCounted
## Game configuration: the two modes + the map pool. Data-driven so new
## modes/maps are cheap to add. The menu (main.gd) reads this; the arena
## reads map params (ground tint, base placement) and the mode (setup branch).
##
## Modes:
##   classic    — the original RTS mode (workers, economy, armies).
##   hero_arena — Model C / DESIGN-hero-first.md: Dota-like, one hero per
##                player with a spell kit + ultimate and a small squad.

const MODES := {
	"classic": {
		"name": "Classic",
		"tagline": "The Wardens' old-format war game",
		"desc": "Run the old-format Trial: workers gather gold and lumber, armies form, and the enemy Town Hall must fall.",
		"maps": ["summer_meadow", "frosthaven"],
	},
	"hero_arena": {
		"name": "Champion Trial",
		"tagline": "Fast, hero-first",
		"desc": "One champion per player — a spell kit, an ultimate, a small squad. Specimen creeps and guarded pens feed your growth. Raze the rival Town Hall.",
		"maps": ["summer_meadow", "twin_lanes"],
	},
}

const MAPS := {
	"summer_meadow": {
		"name": "Verdant Sample",
		"desc": "Sample 7 — curated terraces of overgrown meadow; the light is a little too perfect.",
		"tint": Color(0.20, 0.40, 0.12),
		"terrain_amp": 2.4,
		"base_offset": -40.0,
		"base_spacing": 80.0,
		"base_positions": [
			Vector3(-40, 0, 0), Vector3(40, 0, 0),
			Vector3(0, 0, 70), Vector3(0, 0, -70),
		],
		"ground_tex": "res://art/tiles/ground_summer.png",
		"sky_top": Color(0.28, 0.56, 0.90),
		"sky_horizon": Color(0.80, 0.90, 0.98),
		"sun_color": Color(1.0, 0.96, 0.85),
		"sun_energy": 1.5,
		"ambient_energy": 0.40,
		"rock_color": Color(0.40, 0.44, 0.34),
		"props": {"tree": 26, "rock": 12, "grass": 40, "clusters": 16},
		"wild_pos": Vector3(52, 0, -52),
		"theme": "summer",
	},
	"frosthaven": {
		"name": "Cinder Sample",
		"desc": "Ash flats between two bases — nothing grows here but the pylons.",
		"tint": Color(0.15, 0.30, 0.12),
		"terrain_amp": 1.8,
		"base_offset": -40.0,
		"base_spacing": 80.0,
		# Extra bases for 3-5 player LAN games (side index -> position).
		"base_positions": [
			Vector3(-40, 0, 0), Vector3(40, 0, 0),
			Vector3(0, 0, 70), Vector3(0, 0, -70),
		],
		"ground_tex": "res://art/tiles/ground_tile.png",
		"sky_top": Color(0.30, 0.44, 0.66),
		"sky_horizon": Color(0.72, 0.78, 0.86),
		"sun_color": Color.WHITE,
		"sun_energy": 1.6,
		"ambient_energy": 0.42,
		"rock_color": Color(0.26, 0.27, 0.32),
		"props": {"tree": 16, "rock": 14, "grass": 16, "clusters": 12},
		"wild_pos": Vector3(52, 0, 52),
		"theme": "winter",
	},
	"twin_lanes": {
		"name": "Twin Gates",
		"desc": "A compact double-arena Trial — bases sit closer, so the action starts faster.",
		"tint": Color(0.12, 0.27, 0.18),
		"terrain_amp": 1.2,
		"base_offset": -30.0,
		"base_spacing": 60.0,
		"base_positions": [
			Vector3(-30, 0, 0), Vector3(30, 0, 0),
			Vector3(0, 0, 52), Vector3(0, 0, -52),
		],
		"ground_tex": "res://art/tiles/ground_tile.png",
		"sky_top": Color(0.30, 0.44, 0.66),
		"sky_horizon": Color(0.72, 0.78, 0.86),
		"sun_color": Color.WHITE,
		"sun_energy": 1.6,
		"ambient_energy": 0.42,
		"rock_color": Color(0.26, 0.27, 0.32),
		"props": {"tree": 10, "rock": 10, "grass": 12, "clusters": 10},
		"wild_pos": Vector3(45, 0, -45),
		"theme": "winter",
	},
}

static func maps_for_mode(mode_id: String) -> Array:
	var m: Dictionary = MODES.get(mode_id, {})
	var out: Array = []
	for id in m.get("maps", []):
		if MAPS.has(id):
			out.append(id)
	return out

static func first_map_for_mode(mode_id: String) -> String:
	var maps := maps_for_mode(mode_id)
	return maps[0] if maps.size() > 0 else ""