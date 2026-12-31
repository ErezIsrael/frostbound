extends Node3D
## Arena: world, camera, units, buildings, resources, economy, selection.
## Multiplayer: host-authoritative. Clients send commands to the host;
## the host simulates and replicates (transforms 10 Hz, economy snapshots,
## spawn events). Solo mode runs everything locally with a wandering enemy AI.

const GameConfig := preload("res://scripts/game_config.gd")
const Abilities := preload("res://scripts/abilities.gd")
const Visuals := preload("res://scripts/visuals.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Terrain := preload("res://scripts/terrain.gd")

const SIDE_COLORS := {
	0: Color(0.2, 0.4, 0.9),   # blue
	1: Color(0.9, 0.3, 0.2),   # red
	2: Color(0.2, 0.8, 0.3),   # green
	3: Color(0.9, 0.8, 0.2),   # yellow
}
const REPLICATE_INTERVAL := 0.1

# Economy / costs
const START_GOLD := 500
const START_LUMBER := 500
const COST_WORKER := 50
const COST_SOLDIER := 100
const COST_FARM := 60
const COST_BARRACKS := 160
const COST_TOWER := 60   # was 100: user playtest 12-26 "I want to build towers but its expensive"
const COST_BLACKSMITH := 150
const COST_ALTAR := 150
const COST_HERO := 200
const COST_UPGRADE := 100
const UPGRADE_ATTACK_BONUS := 3.0
const UPGRADE_ARMOR_BONUS := 1.0
const FOOD_BASE := 10
const FOOD_PER_FARM := 5
const FOOD_MAX := 40

# Creep camps + items
const CREEP_COLOR := Color(0.45, 0.35, 0.25)
const CAMP_SPOTS := [
	{"pos": Vector3(0, 0, 0), "tier": "large"},
	{"pos": Vector3(-24, 0, 26), "tier": "large"},
	{"pos": Vector3(24, 0, -26), "tier": "large"},
	{"pos": Vector3(-24, 0, -26), "tier": "small"},
	{"pos": Vector3(24, 0, 26), "tier": "small"},
	{"pos": Vector3(0, 0, 38), "tier": "small"},
	{"pos": Vector3(0, 0, -38), "tier": "small"},
]
const ITEM_DEFS := [
	{"name": "Strength Amulet", "effects": {"damage": 2.0}},
	{"name": "Guard Jewel", "effects": {"armor": 2.0}},
	{"name": "Life Amulet", "effects": {"max_hp": 100.0}},
	{"name": "Swift Boots", "effects": {"speed": 0.8}},
]

# Hero Arena squad growth: soldier tiers + strength boosts replace the
# classic build/train economy in Dota mode (user 12-26: "effect the type and
# strength of the soldiers but not create new heroes").
const SQUAD_TIERS := [
	{"name": "Footman", "hp": 130.0, "damage": 12.0},
	{"name": "Elite", "hp": 170.0, "damage": 16.0},
	{"name": "Champion", "hp": 220.0, "damage": 22.0},
]
const SQUAD_TIER_COST := [0, 250, 450]
const SQUAD_BOOST_COST := 150
var squad_tier := {}     # side -> tier index
var squad_boosts := {}   # side -> strength-boost stacks
const SHOP_ITEMS := [
	{"name": "Strength Amulet", "effects": {"damage": 2.0}, "cost": 300},
	{"name": "Guard Jewel", "effects": {"armor": 2.0}, "cost": 250},
	{"name": "Life Amulet", "effects": {"max_hp": 100.0}, "cost": 350},
	{"name": "Swift Boots", "effects": {"speed": 0.8}, "cost": 300},
	{"name": "Vitality Chip", "effects": {"max_hp": 150.0}, "cost": 450},
	{"name": "War Talisman", "effects": {"damage": 4.0}, "cost": 600},
]

# Hero Arena lane creeps + Dota-style economy.
const LANE_CREEP_INTERVAL := 30.0   # seconds between creep waves
const LANE_CREEP_COUNT := 3         # creeps per side per wave
const LANE_CREEP_GOLD := 40         # last-hit gold to the killer's side
const LANE_CREEP_XP := 30           # XP to the nearest opposing hero
const TRICKLE_INTERVAL := 1.0       # passive-gold tick (seconds)
const TRICKLE_GOLD := 1             # passive gold per side per tick
const HERO_KILL_GOLD := 200         # gold bounty for killing a hero

# AI difficulty knobs (solo practice, side 1). reserve = gold the AI keeps
# aside before training; trickle = bonus gold per AI tick (2.5 s); wave_army /
# wave_time = attack-wave trigger; soldier_cap = standing army limit.
const AI_DIFFICULTY := {
	"easy":   {"wave_army": 7, "wave_time": 300.0, "soldier_cap": 4, "reserve": 150.0, "trickle": 0.0},
	"normal": {"wave_army": 5, "wave_time": 240.0, "soldier_cap": 6, "reserve": 100.0, "trickle": 0.0},
	"hard":   {"wave_army": 4, "wave_time": 150.0, "soldier_cap": 8, "reserve": 50.0,  "trickle": 1.0},
}
var ai_difficulty := "normal"

# World layout per side
const TREE_OFFSETS := [
	Vector3(-12, 0, 8), Vector3(-7, 0, 12), Vector3(-2, 0, 10),
	Vector3(3, 0, 13), Vector3(8, 0, 9), Vector3(12, 0, 5),
	Vector3(-10, 0, -9), Vector3(10, 0, -9), Vector3(-15, 0, 0),
	Vector3(15, 0, 2),
]

var player_name := "Player"
var my_side := -1
var solo := false
var game_mode := "classic"   # "classic" | "hero_arena" (see game_config.gd)
var map_id := "summer_meadow"   # key into GameConfig.MAPS

var economy := {}          # side -> {"gold": int, "lumber": int}
var spawned_sides := {}    # side -> true
var peer_side := {}        # peer id -> side
var upgrades := {}         # side -> {"attack": bool, "armor": bool}
var hero_respawn_time := 5.0   # base; +1 s per elapsed match minute (user 12-26)
var _match_seconds := 0.0
var _hero_respawns := {}   # side -> seconds until respawn
var _respawn_chambers := {}   # side -> reconstitution chamber node (host/solo local visual)
var no_construction := false  # test hook: placed buildings spawn finished (functionality tests)
var _hero_data := {}      # side -> {"level": int, "xp": int}
var _ai_tick_timer := 0.0
var ai_sides: Array = [1]   # solo: AI side(s); [0, 1] = AI-vs-AI balance mode
var _ai_wave_timers := {}   # side -> seconds since last scheduled push
var _camps := []           # {center, tier, creeps: [ids], item_name, item_effects, item_spawned}
var _lane_paths_cache := {}     # side-count -> waypoint paths (M1 lane skeleton)
var _lane_candidates_cache := {}  # map -> union of every possible road layout
var _camp_cache := {}            # map -> procedural jungle-quadrant camp spots
var _roads_key := ""             # last lane-road layout built (rebuild on side changes)
var _camp_creeps: Array = []  # [uid, pos] — replayed to late-joining clients
var _bird: Node3D = null   # proximity-chirping POI bird (user 12-26)
var _bird_pos := Vector3.ZERO
var _bird_chirp_timer := 1.5
var _items: Array = []     # ground item nodes

var units: Dictionary = {}       # unit_id -> Node3D
var buildings: Dictionary = {}   # building_id -> Node3D
var resources: Dictionary = {}   # resource_id -> tree/gold mine Node3D
var selected: Array[int] = []
var selected_building: Node3D = null

var _next_unit_id := 1
var _next_building_id := 1
var _next_resource_id := 1
var _replicate_timer := 0.0
var _ai_timer := 0.0
var _lane_creep_timer := 0.0   # Hero Arena lane-creep wave timer
var _trickle_timer := 0.0      # Hero Arena passive-gold timer
var _hero_kit_by_side := {}    # side -> hero kit id (Hero Arena respawn)
var _side_kit_pref := {}      # side -> joining peer's preferred kit

# Placement mode
var placement_kind := ""
var _ghost: MeshInstance3D

# Selection UX
var _drag_start := Vector2.ZERO
var _dragging := false
var _mouse_seen := false   # first real mouse motion (edge-pan gate; headless never sets it)
var _drag_rect: ColorRect
var control_groups := {}   # digit (1-9) -> Array[int] of unit ids

# Combat UX
var _attack_move_mode := false
var follow_selected := false   # C: camera gently tracks the current selection
var _sun: DirectionalLight3D
var _fill: DirectionalLight3D
var _env: Environment
var _snow: GPUParticles3D
var _vis_menu: CanvasLayer
var _vis_open := false
var _vis_sliders := {}
var _vis_check: CheckButton
var _vis_check2: CheckButton
var _vis_check3: CheckButton
const VIS_CFG := "user://frostbound_visuals.cfg"
var _vis := {"sun": 1.5, "ambient": 0.5, "fill": 0.22,
	"glow": 0.6, "snow_on": true, "snow_amount": 350.0}
var _paused := false
var _pause_overlay: CanvasLayer
var _pause_esc: Node   # WHEN_PAUSED helper inside the overlay (ESC resumes)
var _acquire_timer := 0.0
var _hp_layer: CanvasLayer
var _hp_bars := {}         # unit_id -> {"bg": ColorRect, "fg": ColorRect}

# Fog of war (classic RTS style): black = unexplored, dim = explored but out of sight.
const FOG_CELL := 8.0
const FOG_GRID := 25       # 25x25 cells covering the -100..100 map
const FOG_SUB := 4         # terrain-conforming subdivisions per cell edge
const UNIT_VISION := {"worker": 5.0, "soldier": 7.0, "hero": 9.0}
const BUILDING_VISION := {
	"townhall": 10.0, "farm": 6.0, "barracks": 8.0,
	"tower": 11.0, "blacksmith": 7.0, "altar": 7.0,
}
var _fog_state := {}       # cell index -> 0 unexplored / 1 explored / 2 visible
var _fog_quads := []       # MeshInstance3D per cell
var _fog_props: Array = []  # standing props hidden outside vision (trees,
                            # deco, mines/items, braziers) — 12-31 report:
                            # they floated over the fog sheet
var _fog_roots: Array = []  # roots whose children are fog-hidden props
                            # (dressing, ornaments) — expanded per tick so
                            # rebuilds stay correct
var _fog_mat_black: StandardMaterial3D
var _fog_mat_dim: StandardMaterial3D
var _fog_timer := 0.0
var fog_enabled := true     # fog of war ON by default everywhere (12-31:
                            # the elevation-visibility mechanism is the point
                            # of the mode); F toggles, solo included

# Camera
var camera_rig: Node3D
var camera: Camera3D
var cam_target := Vector3.ZERO
var _cam_base := Vector3.ZERO   # lerped rig position before screen-shake offset
# Camera feel (advisor): frame-rate-independent smoothing, a deadzone so small
# selection jitter doesn't move the camera, and a capped look-ahead lead.
const CAM_LERP_RATE := 16.0
const CAM_DEADZONE := 6.0
const CAM_LOOK_AHEAD := 0.35
var _cam_prev_target := Vector3.ZERO
var _cam_lead := Vector3.ZERO
var _terrain_seed := 0
var _terrain_amp := 1.6
var _terrain_bases: Array = []
var _terrain_features: Array = []   # seeded ridges/hills (12-31 intake)
var cam_zoom := 14.0
var cam_pan_speed := 20.0
var _last_mouse_ground := Vector3.ZERO   # ground under the cursor (point-target spells)
var _pending_point_cast := {}   # {uid, spell} armed, waiting for a ground click
var _hero_deaths := {}          # side -> hero death count (HUD shows it)
var game_over := false
var winner := -1            # side that won the match (-1 = ongoing/draw)
var unit_died_hook := Callable()   # balance-probe instrumentation
# Playtest report channel + telemetry ring (12-30): the report overlay is a
# real-display-only child (headless tests never build it); the ring buffer
# always runs so any build can dump replay telemetry.
var _report: CanvasLayer = null
var _report_paused := false
var _tel_snapshots: Array = []
var _tel_events: Array = []
var _tel_acc := 0.0
var _tel_t := 0.0
var hero_choice := ""          # The Trial: player's picked race kit ("" = default orr)
var _bhp_bars := {}            # building_id -> {"bg": ColorRect, "fg": ColorRect}
var _end_overlay: CanvasLayer = null

func _ready() -> void:
	_build_world()
	_build_camera()
	Fx.start_ambient_fx(str(_map_data().get("theme", "winter")), camera)
	_build_fog()
	Sound.start_ambience()
	Sound.set_ambience_theme(str(_map_data().get("theme", "winter")))
	Sound.start_music()
	var hud := CanvasLayer.new()
	hud.set_script(load("res://scripts/hud.gd"))
	add_child(hud)
	hud.setup(self)
	_hud = hud
	var bar_layer := CanvasLayer.new()
	bar_layer.name = "unit_bars_layer"
	add_child(bar_layer)
	_bar_layer = bar_layer
	_maybe_onboarding()
	if DisplayServer.get_name() != "headless":
		_report = load("res://scripts/playreport.gd").new()
		add_child(_report)

	# Drag-selection rectangle overlay.
	var drag_layer := CanvasLayer.new()
	add_child(drag_layer)
	_drag_rect = ColorRect.new()
	_drag_rect.color = Color(1, 1, 0.3, 0.25)
	_drag_rect.visible = false
	_drag_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_layer.add_child(_drag_rect)

	# HP bar overlay (2D, projected from 3D positions each frame).
	_hp_layer = CanvasLayer.new()
	add_child(_hp_layer)
	_build_pause_overlay()
	_scatter_props()
	_scatter_ground_decals()
	_pack_plazas()
	_load_vis()
	_apply_vis()

	if solo:
		my_side = 0
		# Spawn a side per base position (2-4) so 4-main-building maps get
		# their town halls; AI controls every side but the player's.
		var nb: int = _map_data().get("base_positions", []).size()
		var n_sides: int = int(_map_data().get("main_sides", 2))
		if n_sides > 2:
			ai_sides = []
			for s in range(1, n_sides):
				ai_sides.append(s)
		for s in range(n_sides):
			_setup_side(s)
		_spawn_camps()
		_spawn_wild_site()
		if game_mode == "hero_arena":
			_spawn_lane_wave()
		cam_target = _base_pos(0)  # start the camera on our base
		_spawn_bird()
		return

	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if multiplayer.is_server():
		my_side = 0
		_setup_side(0)
		_spawn_camps()
		_spawn_wild_site()
		if game_mode == "hero_arena":
			_spawn_lane_wave()
		spawn_side.rpc(0)
		cam_target = _base_pos(0)
	else:
		rpc_id(1, "request_setup", hero_choice)
	# The bird is local eye-candy on every peer (its chirp is proximity-gated).
	_spawn_bird()

func _map_data() -> Dictionary:
	return GameConfig.MAPS.get(map_id, {})


# Point of interest (user 12-26): a secondary gold mine guarded by powerful
# creeps, with one bird perched nearby whose song only reaches the player
# close up (replaces the global summer chirp bed).
func _spawn_wild_site() -> void:
	var wp: Vector3 = _map_data().get("wild_pos", Vector3(0, 0, 55))
	_spawn_resource("mine", wp)
	for j in 3:
		var uid := _next_unit_id
		_next_unit_id += 1
		var pos := wp + Vector3((j - 1) * 2.5, 0, (j % 2) * 2.0)
		_spawn_unit(uid, pos, CREEP_COLOR, -2, "creep", {
			"bounty": 120, "xp": 60, "leash": wp, "big": true})
		_camp_creeps.append([uid, pos])


func _spawn_bird() -> void:
	var wp: Vector3 = _map_data().get("wild_pos", Vector3(0, 0, 55))
	_bird = Visuals.deco_sprite("bird")
	if _bird == null:
		return
	_bird_pos = wp + Vector3(2.0, 1.3, 1.0)
	_bird.position = _bird_pos
	add_child(_bird)


func _bird_should_chirp(cam_pos: Vector3, delta: float) -> bool:
	if _bird == null or cam_pos.distance_to(_bird_pos) > 26.0:
		return false
	_bird_chirp_timer -= delta
	if _bird_chirp_timer > 0.0:
		return false
	_bird_chirp_timer = randf_range(1.8, 4.0)
	return true


func _bird_chirp(delta: float) -> void:
	if _bird == null:
		return
	_bird.position.y = _bird_pos.y + sin(_match_seconds * 6.0) * 0.06
	if camera == null:
		return
	if _bird_should_chirp(camera.global_position, delta):
		var d: float = camera.global_position.distance_to(_bird_pos)
		var vol := clampf(-6.0 - d * 0.25, -24.0, -6.0)
		Sound.play("chirp", vol, randf_range(0.9, 1.3), 0.0)

func _base_pos(side: int) -> Vector3:
	var m := _map_data()
	var positions: Array = m.get("base_positions", [])
	if side >= 0 and side < positions.size():
		return positions[side]
	var off := float(m.get("base_offset", -40.0))
	var spacing := float(m.get("base_spacing", 80.0))
	return Vector3(off + side * spacing, 0, 0)

func _setup_side(side: int) -> void:
	if spawned_sides.has(side):
		return
	spawned_sides[side] = true
	if not (solo or multiplayer.is_server()):
		# Client: never spawn locally. The host replays every unit/building
		# with its authoritative id (join catch-up + live spawn events) and
		# economy arrives via snapshots — local spawning would desync ids.
		return
	economy[side] = {"gold": START_GOLD, "lumber": START_LUMBER}
	upgrades[side] = {"attack": false, "armor": false}
	var base := _base_pos(side)
	_spawn_building(side, "townhall", base, -1, true)  # starting hall: already built
	var color: Color = SIDE_COLORS.get(side, Color.WHITE)
	if game_mode == "hero_arena":
		# Hero-first (Model C): a hero + a small squad at the base, no worker
		# economy. Lane creeps/camps + the spell system arrive in later steps.
		_hero_data[side] = {"level": 1, "xp": 0}
		var player_kit := hero_choice if hero_choice != "" else "orr"
		var kit: String
		if side == 0:
			kit = player_kit
		elif _side_kit_pref.has(side):
			kit = str(_side_kit_pref[side])
		else:
			# No preference from the joiner: the Warden assigns the next
			# specimen stock in roster order (never the player's own race).
			var ri := Abilities.ROSTER.find(player_kit)
			kit = Abilities.ROSTER[(ri + 1) % Abilities.ROSTER.size()] \
					if ri >= 0 else Abilities.ROSTER[side % Abilities.ROSTER.size()]
		_hero_kit_by_side[side] = kit
		var hero_uid := _next_unit_id
		_spawn_unit(hero_uid, base + Vector3(0, 0, 6), color, side, "hero", {"kit": kit, "bounty": HERO_KILL_GOLD})
		_next_unit_id += 1
		var hero_unit: Node3D = units[hero_uid]
		for i in 2:
			var sol_uid := _next_unit_id
			_spawn_unit(sol_uid, base + Vector3(i * 3.0 - 1.5, 0, 9), color, side, "soldier")
			_next_unit_id += 1
			var sol: Node3D = units[sol_uid]
			if hero_unit != null and sol != null:
				sol.escort_leader = hero_unit
		return
	# Classic mode (unchanged): gold mine, trees, 3 workers + 2 soldiers.
	_spawn_resource("mine", base + Vector3(10, 0, -6))
	for off in TREE_OFFSETS:
		_spawn_resource("tree", _clear_of_gates(_clear_of_roads(base + off)))
	for i in 3:
		_spawn_unit(_next_unit_id, base + Vector3(i * 2.5 - 2.5, 0, 7), color, side, "worker")
		_next_unit_id += 1
	for i in 2:
		_spawn_unit(_next_unit_id, base + Vector3(i * 3.0, 0, 10), color, side, "soldier")
		_next_unit_id += 1
	# Workers start gathering immediately so the base feels alive from t=0
	# (the sim machine drives them; clients get replicated movement).
	var townhall := _find_dropoff(side)
	if townhall != null and (solo or multiplayer.is_server()):
		for id in units:
			var u: Node3D = units[id]
			if u.side != side or u.unit_type != "worker":
				continue
			var best: Node3D = null
			var best_d := INF
			for rid in resources:
				var r: Node3D = resources[rid]
				var d: float = u.global_position.distance_squared_to(r.global_position)
				if d < best_d:
					best_d = d
					best = r
			if best != null:
				u.set_gather_order(best, townhall)

# ---------- network setup ----------

func _side_for_peer(pid: int) -> int:
	var peers := multiplayer.get_peers()
	peers.sort()
	return peers.find(pid) + 1

func _sender_side() -> int:
	# Side of the peer that sent the current RPC (-1 if unknown).
	return peer_side.get(multiplayer.get_remote_sender_id(), -1)

func _ids_own_side(ids: Array, side: int) -> bool:
	# Command authorization: every id must be a live unit belonging to `side`.
	if side < 0 or ids.is_empty():
		return false
	for id in ids:
		var u: Node3D = units.get(int(id))
		if u == null or u.side != side or u.hp <= 0.0:
			return false
	return true

func _on_peer_connected(pid: int) -> void:
	if not multiplayer.is_server():
		return
	var side := _side_for_peer(pid)
	peer_side[pid] = side
	# A returning human takes their side back from AI takeover.
	_return_side(side)
	# Side setup waits for request_setup (the client sends its hero-kit
	# preference there); spawning before that would lock in the default kit.
	spawn_side.rpc(side)

func _on_peer_disconnected(pid: int) -> void:
	var side: int = int(peer_side.get(pid, -1))
	peer_side.erase(pid)
	if solo or not multiplayer.is_server():
		return
	# Dropped player: their side keeps fighting under AI control instead of
	# forfeiting the match (the remaining humans keep playing).
	if side >= 0:
		_takeover_side(side)

var _lan_ai_sides: Array = []   # sides currently run by the AI after a drop

# ---------- tutorial beats (P6) ----------

var tutorial_step := 0
const TUT_CLASSIC := [
	"Train a Worker at the Town Hall — workers gather gold and lumber.",
	"Build a Barracks (160g), then train Footmen there.",
	"Select your army, right-click toward the enemy to attack-move.",
	"Win: raze the enemy Town Hall.",
]
const TUT_ARENA := [
	"Last-hit enemy creeps for gold (watch the +Ng floats).",
	"Open the shop (B) and buy an item for your hero.",
	"Cast your kit spells with the ability buttons.",
	"Push with your squad and raze the enemy Town Hall.",
]

func tut_steps() -> Array:
	return TUT_CLASSIC if game_mode == "classic" else TUT_ARENA

func _tut_advance() -> void:
	if tutorial_step < tut_steps().size():
		tutorial_step += 1

# ---------- onboarding (first-run how-to-play) ----------
# A one-time dismissible card per mode on a REAL device; headless runs and the
# gate boot-smoke never show it (DisplayServer name check), and tests force it
# via the `force` flag.
const ONB_CFG := "user://frostbound_onboard.cfg"
var _onb: CanvasLayer

func _onb_seen(mode: String) -> bool:
	var cf := ConfigFile.new()
	if cf.load(ONB_CFG) != OK:
		return false
	return bool(cf.get_value("onboard", "seen_" + mode, false))

func _mark_onb(mode: String) -> void:
	var cf := ConfigFile.new()
	cf.load(ONB_CFG)
	cf.set_value("onboard", "seen_" + mode, true)
	cf.save(ONB_CFG)

func _maybe_onboarding(force := false) -> void:
	if not force and DisplayServer.get_name() == "headless":
		return
	if not solo:
		return
	if _onb_seen(game_mode):
		return
	_build_onboarding()

func _onb_dismiss() -> void:
	_mark_onb(game_mode)
	if _onb != null:
		_onb.queue_free()
		_onb = null

func _build_onboarding() -> void:
	_onb = CanvasLayer.new()
	_onb.layer = 40
	add_child(_onb)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_onb.add_child(root)
	var veil := ColorRect.new()
	veil.color = Color(0, 0, 0, 0.55)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(veil)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -320
	panel.offset_right = 320
	panel.offset_top = -190
	panel.offset_bottom = 190
	root.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)
	var title := Label.new()
	title.text = "THE WARDEN'S TRIAL" if game_mode != "classic" \
			else "THE WARDEN'S TRIAL — CLASSIC"
	title.add_theme_font_size_override("font_size", 26)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	var lines: Array
	if game_mode == "classic":
		lines = [
			"Raze the enemy Town Hall to win the Trial.",
			"Drag (or right-click) to select; workers gather gold and lumber.",
			"Build at the base and train an army at the Barracks.",
			"Hotkeys: 1-4 abilities · X attack-move · C camera · B shop · F11 visuals · H help · M mute.",
		]
	else:
		lines = [
			"Last-hit enemy creeps for gold, then push with your squad.",
			"Open the shop (B) to buy items; cast kit spells with 1-4.",
			"Drag (or right-click) to select; right-click ground to move.",
			"Hotkeys: 1-4 abilities · X attack-move · C camera · F11 visuals · H help · M mute.",
		]
	for l in lines:
		var lbl := Label.new()
		lbl.text = str(l)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size = Vector2(560, 0)
		vbox.add_child(lbl)
	var btn := Button.new()
	btn.text = "Begin the Trial"
	btn.pressed.connect(_onb_dismiss)
	vbox.add_child(btn)
	UiTheme.style_button(btn)

func _takeover_side(side: int) -> void:
	if not _lan_ai_sides.has(side):
		_lan_ai_sides.append(side)

func _return_side(side: int) -> void:
	_lan_ai_sides.erase(side)

@rpc("any_peer", "reliable")
func request_setup(kit := "") -> void:
	if not multiplayer.is_server():
		return
	var pid := multiplayer.get_remote_sender_id()
	var side: int = peer_side.get(pid, _side_for_peer(pid))
	peer_side[pid] = side
	if kit != "" and not spawned_sides.has(side):
		_side_kit_pref[side] = kit
	if not spawned_sides.has(side):
		_setup_side(side)
	net_set_side.rpc_id(pid, side)
	# Catch-up: replay the whole current world with the host's authoritative
	# ids. A late joiner would otherwise miss everything spawned before it.
	for bid in buildings:
		var b: Node3D = buildings[bid]
		net_spawn_building.rpc_id(pid, b.side, b.kind, b.position, bid)
	for uid in units:
		var u: Node3D = units[uid]
		net_spawn_unit.rpc_id(pid, uid, u.position, u.side, u.unit_type, _net_extra(u))
	for it in _items:
		if is_instance_valid(it):
			net_spawn_item.rpc_id(pid, it.position, it.item_name, it.effects)
	_replicate_economy.rpc_id(pid, _pack_economy())

@rpc("authority", "reliable")
func net_set_side(side: int) -> void:
	my_side = side
	cam_target = _base_pos(side)

@rpc("authority", "reliable")
func spawn_side(side: int) -> void:
	_setup_side(side)

# ---------- spawning ----------

func _spawn_unit(uid: int, pos: Vector3, color: Color, side: int, type: String, extra := {}) -> void:
	var u := Node3D.new()
	u.set_script(load("res://scripts/unit.gd"))
	u.position = pos
	u.position.y = terrain_height(pos)
	add_child(u)
	u.hero_kit = str(extra.get("kit", ""))
	u.setup(color, side, uid, type)
	u.arena = self
	u.sim_enabled = solo or multiplayer.is_server()
	if extra.has("bounty"):
		u.bounty = extra.bounty
	if extra.has("xp"):
		u.xp_value = extra.xp
	if extra.has("leash"):
		u.leash_center = extra.leash
	if extra.has("leash_radius"):
		u.leash_radius = float(extra.leash_radius)
	if extra.has("march"):
		u._target = extra.march
	if extra.has("path") and not extra.path.is_empty():
		u.march_path = extra.path
		u._target = extra.path[0]
	if extra.has("aggro"):
		u.aggro_range = float(extra.aggro)
	if extra.get("big", false):
		u.max_hp *= 1.6
		u.hp = u.max_hp
		u.attack_damage *= 1.3
		u.armor += 1.0
	units[uid] = u
	if not solo and multiplayer.is_server():
		net_spawn_unit.rpc(uid, pos, side, type, extra)

func _spawn_camps() -> void:
	var i := 0
	for spot in _camp_spots():
		var center: Vector3 = spot.pos
		var tier: String = spot.tier
		var count := 3 if tier == "large" else 2
		var ids: Array = []
		for j in count:
			var off := Vector3((j - (count - 1) * 0.5) * 2.5, 0, (j % 2) * 2.0)
			var uid := _next_unit_id
			_next_unit_id += 1
			var pos := center + off
			var extra := {
				"bounty": 60 if tier == "large" else 40,
				"xp": 30 if tier == "large" else 20,
				"leash": center,
				"big": tier == "large",
			}
			_spawn_unit(uid, pos, CREEP_COLOR, -2, "creep", extra)
			_camp_creeps.append([uid, pos])
			ids.append(uid)
		var idef: Dictionary = ITEM_DEFS[i % ITEM_DEFS.size()]
		_camps.append({
			"center": center, "tier": tier, "creeps": ids,
			"item_name": idef.name if tier == "large" else "",
			"item_effects": idef.effects if tier == "large" else {},
			"item_spawned": false,
		})
		i += 1

func _spawn_lane_wave() -> void:
	if not (solo or multiplayer.is_server()):
		return
	var sides: Array = spawned_sides.keys()
	sides.sort()
	var paths := _lane_paths()
	var n_active := sides.size()
	for side in sides:
		var base := _base_pos(side)
		var enemy_base := _base_pos((side + 1) % maxi(2, sides.size()))
		var color: Color = SIDE_COLORS.get(side, Color.WHITE)
		var si := sides.find(side)
		var use_rev := n_active == 2 and si == 1
		for j in LANE_CREEP_COUNT:
			var uid := _next_unit_id
			_next_unit_id += 1
			var off := Vector3((j - (LANE_CREEP_COUNT - 1) * 0.5) * 2.2, 0, (j % 2) * 1.5)
			var pos := base + Vector3(0, 0, 10) + off
			# M1 lane skeleton: two factions split the wave across mid/top/bot;
			# three or more march their ring edge. Waypoints trim to what's ahead.
			var lp: Array = []
			if n_active == 2:
				if j < paths.size():
					lp = paths[j]
			elif si < paths.size():
				lp = paths[si]
			if not lp.is_empty():
				lp = lp.duplicate(true)
				if use_rev:
					lp.reverse()
				while lp.size() > 1 and lp[0].distance_to(pos) < 12.0:
					lp.remove_at(0)
			var extra := {
				"bounty": LANE_CREEP_GOLD,
				"xp": LANE_CREEP_XP,
				"leash": enemy_base,
				"leash_radius": 400.0,
				"march": lp[lp.size() - 1] if not lp.is_empty() else enemy_base,
				"path": lp,
				"aggro": 6.0,
			}
			_spawn_unit(uid, pos, color, side, "creep", extra)

# ---------- Trial Report stats (backlog 12-27 evening #4) ----------
# Per-side match stats for the end-screen table. Host/solo accumulate them;
# LAN clients receive the packed report with the match-over event.
var trial_stats := {}   # side -> {"dmg", "taken", "last_hits", "hero_kills", "value"}

func _stat_row(side: int) -> Dictionary:
	if not trial_stats.has(side):
		trial_stats[side] = {"dmg": 0.0, "taken": 0.0, "last_hits": 0,
				"hero_kills": 0, "value": 0.0}
	return trial_stats[side]

func note_damage(from_side: int, to_side: int, amount: float) -> void:
	if amount <= 0.0:
		return
	var a := _stat_row(from_side)
	a["dmg"] = float(a["dmg"]) + amount
	var b := _stat_row(to_side)
	b["taken"] = float(b["taken"]) + amount

func _pack_trial_report() -> Array:
	var out: Array = []
	for s in trial_stats.keys():
		var st: Dictionary = trial_stats[s]
		out.append([int(s), float(st.get("dmg", 0.0)), float(st.get("taken", 0.0)),
				int(st.get("last_hits", 0)), int(st.get("hero_kills", 0)),
				float(st.get("value", 0.0))])
	return out

func on_unit_died(uid: int, pos: Vector3) -> void:
	if unit_died_hook.is_valid():
		unit_died_hook.call(uid, pos)
	_tel_event("death uid=%d" % uid)
	var u: Node3D = units.get(uid)
	var dead_side := -1
	var dead_type := ""
	var dead_bounty := 0
	var dead_xp := 0
	var killer_side := -99
	if u != null:
		dead_side = u.side
		dead_type = u.unit_type
		dead_bounty = u.bounty
		dead_xp = u.xp_value
		killer_side = u._attacker_side
		if dead_type == "hero":
			_hero_data[dead_side] = {"level": u.level, "xp": u.xp}
			_hero_deaths[dead_side] = int(_hero_deaths.get(dead_side, 0)) + 1
			_hero_respawns[dead_side] = hero_respawn_time \
					+ float(int(_match_seconds / 60.0))
			_spawn_respawn_chamber(dead_side)
	units.erase(uid)
	selected.erase(uid)
	_refresh_selection_visuals()
	if _hp_bars.has(uid):
		_hp_bars[uid]["bg"].queue_free()
		_hp_bars[uid]["fg"].queue_free()
		if _hp_bars[uid].has("label"):
			_hp_bars[uid]["label"].queue_free()
		_hp_bars.erase(uid)
	# Gold bounty goes to the side that landed the killing blow (classic rule);
	# fall back to the nearest unit's side if credit is unknown.
	if dead_bounty > 0:
		if killer_side == -99:
			killer_side = _nearest_side(pos)
		if economy.has(killer_side):
			economy[killer_side].gold += dead_bounty
			world_sfx("gold", pos, -3.0, randf_range(0.95, 1.1), 0.1)
			if dead_bounty > 0:
				Fx.damage_number(self, pos + Vector3(0, 1.8, 0),
						"+%dg" % dead_bounty, Color(1.0, 0.85, 0.3), 18)
	# P11 HUD chrome: kill score + feed line (killer_side resolved above).
	if killer_side != -99 and killer_side != dead_side:
		side_kills[killer_side] = int(side_kills.get(killer_side, 0)) + 1
		if _hud != null and u != null:
			_hud.push_kill_feed("%s %s slain by %s" % [
					_side_name(dead_side), _unit_bar_name(u),
					_side_name(killer_side)],
					SIDE_COLORS.get(killer_side, Color.WHITE))
	# Trial Report stats (backlog #4): credited kills feed the end-screen table.
	if killer_side != -99 and killer_side != dead_side and dead_bounty > 0 \
			and (dead_type == "creep" or dead_type == "hero"):
		var st := _stat_row(killer_side)
		if dead_type == "creep":
			st["last_hits"] = int(st["last_hits"]) + 1
		else:
			st["hero_kills"] = int(st["hero_kills"]) + 1
		st["value"] = float(st["value"]) + dead_bounty
	# Tutorial: first enemy kill by my side advances the combat step.
	if killer_side == my_side and dead_side != my_side:
		_tut_advance()
	# Cleared large camps drop their item.
	if dead_type == "creep":
		for camp in _camps:
			if camp.creeps.has(uid):
				camp.creeps.erase(uid)
				if camp.creeps.is_empty() and camp.tier == "large" and not camp.item_spawned:
					camp.item_spawned = true
					_spawn_item(camp.center, camp.item_name, camp.item_effects)
					if not solo:
						net_spawn_item.rpc(camp.center, camp.item_name, camp.item_effects)
	_award_kill_xp(dead_side, dead_type, pos, dead_xp)

func _nearest_side(pos: Vector3) -> int:
	var best_side := -1
	var best_d := 225.0
	for id in units:
		var u: Node3D = units[id]
		if u.hp <= 0.0:
			continue
		var d: float = u.global_position.distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best_side = u.side
	return best_side

func _award_kill_xp(dead_side: int, dead_type: String, pos: Vector3, dead_xp := 0) -> void:
	if dead_side == -1 or not (solo or multiplayer.is_server()):
		return
	var xp_amount := dead_xp
	if dead_type == "soldier":
		xp_amount = 35
	elif dead_type == "hero":
		xp_amount = 80
	elif dead_type == "creep" and xp_amount <= 0:
		xp_amount = 20
	# Nearest opposing hero within 18 m gets the XP.
	var best: Node3D = null
	var best_d := 18.0 * 18.0
	for id in units:
		var h: Node3D = units[id]
		if h.unit_type != "hero" or h.side == dead_side or h.hp <= 0.0:
			continue
		var d: float = h.global_position.distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = h
	if best != null:
		best.gain_xp(xp_amount)

func _tick_hero_respawns(delta: float) -> void:
	for side in _hero_respawns.keys():
		_hero_respawns[side] -= delta
		if _hero_respawns[side] <= 0.0:
			_hero_respawns.erase(side)
			_respawn_hero(side)

func _tick_construction(delta: float) -> void:
	# Host/solo only (gated at the call site). Workers within 9 m of a site
	# speed the build; the base rate alone finishes it even with none around.
	for id in buildings:
		var b: Node3D = buildings[id]
		if not b.under_construction:
			continue
		var workers := 0
		for uid in units:
			var u: Node3D = units[uid]
			if u.unit_type == "worker" and u.side == b.side and u.hp > 0.0 \
					and u.global_position.distance_to(b.global_position) < 9.0:
				workers += 1
		b.build_bonus = float(workers) * 0.12
		b._tick_construction(delta)

func _respawn_hero(side: int) -> void:
	var altar: Node3D = null
	if game_mode != "hero_arena":
		for id in buildings:
			var b: Node3D = buildings[id]
			if b.side == side and b.kind == "altar":
				altar = b
				break
		if altar == null:
			_hero_respawns[side] = 5.0  # no altar: retry shortly (classic rule)
			return
	var data: Dictionary = _hero_data.get(side, {"level": 1, "xp": 0})
	var uid := _next_unit_id
	_next_unit_id += 1
	# Dota mode has no altar (buildings are banned): respawn at the base,
	# like a fountain. Classic keeps the traditional altar rule above.
	var spawn_at := altar.global_position if altar != null else _base_pos(side)
	var pos := spawn_at + Vector3(0, 0, 5)
	var kit := str(_hero_kit_by_side.get(side, ""))
	var bounty := HERO_KILL_GOLD if kit != "" else 0
	_spawn_unit(uid, pos, SIDE_COLORS.get(side, Color.WHITE), side, "hero", {"kit": kit, "bounty": bounty})
	var h: Node3D = units[uid]
	h.xp = data.xp
	h.set_hero_level(data.level)
	# Reconstitution: the hero re-forms in the clone vat — a beam + ring
	# burst at the chamber, which then collapses (user 12-28: a hero
	# respawn chamber like the story, instead of popping in at the altar).
	_reformation_fx(pos, side)
	_dissolve_respawn_chamber(side)
	# Re-link squad escorts to the respawned hero (old leader is gone/dead).
	for id in units:
		var esc: Node3D = units[id]
		if esc.side == side and esc.unit_type == "soldier":
			if esc.escort_leader == null or not is_instance_valid(esc.escort_leader) \
					or esc.escort_leader.hp <= 0.0:
				esc.escort_leader = h
	_hero_data.erase(side)

# ---------- hero respawn chamber (reconstitution vat) ----------

func _respawn_point(side: int) -> Vector3:
	# Where the re-forming hero appears: the altar (classic) or the base
	# fountain (hero arena), stepped 5 m clear. Mirrors _respawn_hero.
	if game_mode != "hero_arena":
		for id in buildings:
			var b: Node3D = buildings[id]
			if b.side == side and b.kind == "altar":
				return b.global_position + Vector3(0, 0, 5)
	return _base_pos(side) + Vector3(0, 0, 5)

func _spawn_respawn_chamber(side: int) -> void:
	# Local visual only: host/solo run the respawn flow, so the vat lives
	# there too. A LAN client could never dissolve it (the respawn tick is
	# host-gated), so clients skip it and get the replicated hero spawn.
	if not (solo or (_mp_active() and multiplayer.is_server())):
		return
	if _respawn_chambers.has(side):
		return
	var chamber := Node3D.new()
	chamber.set_script(load("res://scripts/respawn_chamber.gd"))
	add_child(chamber)
	var p := _respawn_point(side)
	chamber.global_position = Vector3(p.x, terrain_height(p), p.z)
	_respawn_chambers[side] = chamber

func _dissolve_respawn_chamber(side: int) -> void:
	var c = _respawn_chambers.get(side)
	if c != null and is_instance_valid(c):
		c.dissolve()
	_respawn_chambers.erase(side)

func _reformation_fx(pos: Vector3, side: int) -> void:
	# The hero re-forms: a Warden-teal beam + expanding rings + sparkles;
	# the inner ring carries the team colour.
	var base := pos + Vector3(0, 0.35, 0)
	var team: Color = SIDE_COLORS.get(side, Color(0.85, 1.0, 0.96))
	Fx.ring(self, base, 3.4, Color(0.40, 1.0, 0.90), 0.6)
	Fx.ring(self, base, 2.1, team, 0.45)
	Fx.bolt(self, pos + Vector3(0, 7.5, 0), pos + Vector3(0, 0.4, 0),
			Color(0.55, 1.0, 0.95), 0.13, 0.3)
	Fx.heal_burst(self, pos + Vector3(0, 1.3, 0))
	Fx.impact(self, base, Color(0.5, 1.0, 0.9), 10)

func on_building_died(bid: int) -> void:
	_mark_nav_dirty()
	var b: Node3D = buildings.get(bid)
	world_sfx("building_down", b.global_position if b != null else Vector3.ZERO)
	var was_townhall: bool = b != null and b.kind == "townhall"
	var dead_side: int = b.side if b != null else -1
	if _bhp_bars.has(bid):
		_bhp_bars[bid]["bg"].queue_free()
		_bhp_bars[bid]["fg"].queue_free()
		_bhp_bars.erase(bid)
	buildings.erase(bid)
	if selected_building != null and selected_building.building_id == bid:
		selected_building = null
	if not solo and multiplayer.is_server():
		net_building_died.rpc(bid)
		if was_townhall:
			_maybe_end_match()
	if was_townhall and not game_over and solo:
		_handle_townhall_loss(dead_side)

# FFA match end: the last side with a standing Town Hall wins.
func _maybe_end_match() -> void:
	if game_over:
		return
	var alive: Array = []
	for s in spawned_sides.keys():
		if _find_dropoff(int(s)) != null:
			alive.append(int(s))
	if alive.size() > 1:
		return
	var winner := int(alive[0]) if alive.size() == 1 else -1
	if not solo:
		net_match_over.rpc(winner, _pack_trial_report())
	_end_game(winner == my_side, _match_over_reason(winner))

func _match_over_reason(winner: int) -> String:
	if winner == my_side:
		return "You are the last keep standing."
	if winner == -1:
		return "Mutual destruction — no keep standing."
	return "Your keep has fallen."

@rpc("authority", "reliable")
func net_match_over(winner: int, report: Array = []) -> void:
	# The host ships its Trial Report stats with the match-over event.
	trial_stats.clear()
	for entry in report:
		trial_stats[int(entry[0])] = {"dmg": float(entry[1]),
				"taken": float(entry[2]), "last_hits": int(entry[3]),
				"hero_kills": int(entry[4]), "value": float(entry[5])}
	_end_game(winner == my_side, _match_over_reason(winner))

@rpc("authority", "reliable")
func net_building_died(bid: int) -> void:
	_mark_nav_dirty()
	# Host-authoritative removal: clients never damage buildings locally.
	var b: Node3D = buildings.get(bid)
	if b == null:
		return
	if _bhp_bars.has(bid):
		_bhp_bars[bid]["bg"].queue_free()
		_bhp_bars[bid]["fg"].queue_free()
		_bhp_bars.erase(bid)
	if selected_building != null and selected_building.building_id == bid:
		selected_building = null
	buildings.erase(bid)
	b.queue_free()


func _handle_townhall_loss(dead_side: int) -> void:
	if solo:
		# Two sides: the player (my_side) vs the AI. Razing the enemy hall wins.
		_end_game(dead_side != my_side)
	else:
		# Multiplayer: losing your own Town Hall ends it for you; a full
		# "all enemies eliminated" win check is a later step.
		if dead_side == my_side:
			_end_game(false)

func _end_game(won: bool, reason := "") -> void:
	game_over = true
	winner = my_side if won else (1 - my_side if my_side == 0 or my_side == 1 else -1)
	Sound.play("victory" if won else "defeat")
	_show_end_screen(won, reason)

func _show_end_screen(won: bool, reason := "") -> void:
	if _end_overlay != null:
		return
	_end_overlay = CanvasLayer.new()
	_end_overlay.layer = 10
	add_child(_end_overlay)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	_end_overlay.add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.65)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(480, 0)
	UiTheme.style_panel(panel)
	root.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)
	var title := Label.new()
	title.text = "TRIAL COMPLETE" if won else "SAMPLE TERMINATED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	title.modulate = Color(0.4, 1.0, 0.5) if won else Color(1.0, 0.4, 0.35)
	vbox.add_child(title)
	var sub := Label.new()
	sub.text = reason if reason != "" else (
			"You razed the enemy Town Hall — the Trial is yours; your sample is preserved." if won
					else "Your Town Hall has fallen — the Warden archives your sample.")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.modulate = Color(1, 1, 1, 0.85)
	vbox.add_child(sub)
	# Trial Report (backlog 12-27 evening #4): per-side stats, Warden-framed.
	var rpt_head := Label.new()
	rpt_head.text = "— TRIAL REPORT —"
	rpt_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rpt_head.modulate = Color(1.0, 0.85, 0.4)
	rpt_head.add_theme_font_size_override("font_size", 17)
	vbox.add_child(rpt_head)
	var rpt_sides: Array = trial_stats.keys()
	rpt_sides.sort()
	for s in rpt_sides:
		if int(s) < 0:
			continue  # neutral creeps are not Trial participants (gate note)
		var st: Dictionary = trial_stats[int(s)]
		var row := Label.new()
		row.text = "%s   DMG %d  ·  TAKEN %d  ·  LH %d  ·  HK %d  ·  VALUE %dg" % [
				_side_name(int(s)), int(roundf(float(st.get("dmg", 0.0)))),
				int(roundf(float(st.get("taken", 0.0)))), int(st.get("last_hits", 0)),
				int(st.get("hero_kills", 0)), int(roundf(float(st.get("value", 0.0))))]
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.modulate = Color(1, 1, 1, 0.75)
		row.add_theme_font_size_override("font_size", 15)
		vbox.add_child(row)
	var rpt_foot := Label.new()
	rpt_foot.text = "the Warden logs the trial"
	rpt_foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rpt_foot.modulate = Color(1, 1, 1, 0.45)
	rpt_foot.add_theme_font_size_override("font_size", 12)
	vbox.add_child(rpt_foot)
	# Rematch: same settings, fresh match (solo / LAN host only — a client
	# rematch would desync the host-authoritative sim, so it stays hidden).
	var rematch := Button.new()
	rematch.text = "Rematch (same settings)"
	if solo or (not solo and multiplayer.is_server()):
		rematch.pressed.connect(func() -> void:
			get_tree().paused = false
			var m := get_parent()
			if m != null and m.has_method("_rematch"):
				m._rematch())
	else:
		rematch.visible = false
	vbox.add_child(rematch)
	UiTheme.style_button(rematch)
	var menu_btn := Button.new()
	menu_btn.text = "Main Menu"
	UiTheme.style_button(menu_btn, 16)
	menu_btn.pressed.connect(func() -> void: get_tree().reload_current_scene())

# ---------- pause menu (solo only) ----------

func toggle_pause() -> void:
	if not solo or game_over:
		return  # LAN games keep simulating (host-authoritative)
	_paused = not _paused
	get_tree().paused = _paused
	if _pause_overlay != null:
		_pause_overlay.visible = _paused

func _build_pause_overlay() -> void:
	_pause_overlay = CanvasLayer.new()
	_pause_overlay.layer = 22
	_pause_overlay.visible = false
	_pause_overlay.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	add_child(_pause_overlay)
	var root := Control.new()
	root.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_overlay.add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(320, 0)
	UiTheme.style_panel(panel)
	root.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)
	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	vbox.add_child(title)
	var resume := Button.new()
	resume.text = "Resume  (ESC)"
	resume.pressed.connect(toggle_pause)
	vbox.add_child(resume)
	var menu_btn := Button.new()
	menu_btn.text = "Main Menu"
	menu_btn.pressed.connect(func() -> void:
		_paused = false
		get_tree().paused = false
		get_tree().reload_current_scene())
	vbox.add_child(menu_btn)
	UiTheme.style_button(resume)
	UiTheme.style_button(menu_btn)
	# ESC-while-paused helper: the arena itself stops receiving input when
	# the tree pauses, so a WHEN_PAUSED node inside the overlay catches ESC.
	# TRAP: never set WHEN_PAUSED on the arena itself — INHERIT children
	# (all units/buildings) then freeze even while running.
	_pause_esc = Node.new()
	_pause_esc.set_script(load("res://scripts/pause_resume.gd"))
	_pause_esc.arena = self
	_pause_esc.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	_pause_overlay.add_child(_pause_esc)

# ---------- scatter props (P1 world density) ----------

# Deterministic per map_id, so every machine scatters the same world without
# replication. Trees are real harvestable lumber; rocks/grass are deco.
## Open/close the report panel with a SILENT pause (user 12-30: pressing T
## must freeze the moment so the capture shows what you saw, and cancel must
## resume). The pause overlay menu is deliberately NOT shown — the report
## panel is the visible UI. Testable headless without the overlay.
func _set_report_open(open: bool) -> void:
	if open:
		get_tree().paused = true
		_report_paused = true
		if _report != null and not _report.open:
			_report.toggle()
	else:
		if _report != null and _report.open:
			_report.toggle()
		if _report_paused:
			get_tree().paused = false
			_report_paused = false

## Telemetry ring buffer (5 Hz, 60 s cap) for the playtest report channel:
## motion-class complaints (drift/jostle/bump) need replay, not a single still.
func _tel_sample() -> void:
	_tel_t += 0.2
	var snap: Array = []
	for uid in units:
		var u: Node3D = units[uid]
		if u == null or not is_instance_valid(u) or u.hp <= 0.0 \
				or u._dying:
			continue
		snap.append([int(uid), str(u.unit_type), int(u.side),
				roundf(u.global_position.x * 10.0) / 10.0,
				roundf(u.global_position.z * 10.0) / 10.0,
				str(u.state)])
	_tel_snapshots.append({"t": _tel_t, "u": snap})
	while _tel_snapshots.size() > 300:
		_tel_snapshots.pop_front()

func _tel_event(s: String) -> void:
	_tel_events.append(s)
	while _tel_events.size() > 200:
		_tel_events.pop_front()

func telemetry_dump() -> String:
	return JSON.stringify({"t": _tel_t, "events": _tel_events,
			"snapshots": _tel_snapshots})

## Units ride the raised road ribbons: the ground mesh interpolates the
## heightfield but the road ribbons add road_lift on top, so a unit standing
## on a road at ground height sits UNDER the path (in-game report 12-30).
## Returns the lift to add at p2: full inside the 2.3 m half-width with a
## 1.2 m lateral blend, and a 1.5 m longitudinal blend at the plaza-rim trim
## (the drawn ribbon starts 11.5 m out of each active base) so stepping onto
## the road rises smoothly instead of popping.
func road_lift_value() -> float:
	# Shared by the ribbon builder AND the unit ride so units always match the
	# drawn surface. Margin raised 0.22 -> 0.30 (in-game report 12-30: ground
	# poked through the road ribbon on slopes — "green over path").
	return 0.30 + 0.14 * _terrain_amp

func road_lift_at(p2: Vector2) -> float:
	var lift := road_lift_value()
	# Road-ribbon term: lateral blend inside the 2.3 m half-width +
	# longitudinal blend at the plaza-rim trim.
	var best := 99.0
	for seg in _lane_segments():
		var d := Terrain.dist_to_seg(p2, seg[0], seg[1])
		if d < best:
			best = d
	var out := 0.0
	if best < 2.3:
		out = lift * clampf((2.3 - best) / 1.2, 0.0, 1.0)
		for bi in _active_base_slots():
			var bp: Vector3 = _map_data()["base_positions"][bi]
			var db := p2.distance_to(Vector2(bp.x, bp.z))
			out *= clampf((db - 11.5) / 1.5, 0.0, 1.0)
	# River-ford term: the opaque water ribbon rides ~0.34 above the dipped
	# ground; units crossing off-road sank under it (same report). Ride the
	# water surface inside the ribbon band, lateral-blended.
	var rd := _river_dist(p2)
	if rd < 3.2:
		out = maxf(out, 0.42 * clampf((3.2 - rd) / 1.2, 0.0, 1.0))
	return out

func _scatter_props() -> void:
	var m := _map_data()
	var counts: Dictionary = m.get("props", {"tree": 16, "rock": 10, "grass": 30})
	var rng := RandomNumberGenerator.new()
	rng.seed = abs(hash(map_id)) % 100000 + 7
	var bases: Array = []
	var positions: Array = m.get("base_positions", [])
	if positions.size() > 0:
		for p in positions:
			bases.append(Vector3(p))
	else:
		bases.append(_base_pos(0))
		bases.append(_base_pos(1))
	# Structural + legacy uniform scatter (trees, rocks, grass, ...).
	for key in counts:
		if key == "clusters":
			continue
		# Lone rock scatter REMOVED (in-game report 12-30: "what are all the
		# floating rocks? ... remove it") — the small deco rocks read as
		# floating debris mid-map; the border ring + wild-site rock carry the
		# stone read. A proper formation pass can return later.
		if key == "rock":
			continue
		for i in int(counts[key]):
			for attempt in 14:
				var pos := Vector3(rng.randf_range(-84, 84), 0, rng.randf_range(-84, 84))
				if _prop_blocked(pos, bases):
					continue
				if str(key) == "tree" and _near_gate(pos):
					continue
				_place_prop(str(key), pos, rng)
				break
	# R2 density: clustered ground-cover vignettes in the jungle (away from
	# lanes/river/bases) — dense low-prop mixes, not uniform scatter.
	var cover := ["bush", "bush", "tall_grass", "tall_grass",
			"flower_drift", "grass", "flowers", "log"]
	for c in int(counts.get("clusters", 0)):
		var center := _jungle_center(rng, bases)
		for i in rng.randi_range(5, 9):
			var ang := rng.randf() * TAU
			var rad := sqrt(rng.randf()) * 7.0
			var cpos := Vector3(center.x + cos(ang) * rad, 0,
					center.y + sin(ang) * rad)
			if _prop_blocked(cpos, bases):
				continue
			var ck: String = cover[rng.randi_range(0, cover.size() - 1)]
			_place_prop(ck, cpos, rng)

func _jungle_center(rng: RandomNumberGenerator, bases: Array) -> Vector2:
	for attempt in 40:
		var ang := rng.randf() * TAU
		var rad := rng.randf_range(26.0, 74.0)
		var p := Vector3(cos(ang) * rad, 0, sin(ang) * rad)
		if not _prop_blocked(p, bases):
			return Vector2(p.x, p.z)
	return Vector2(rng.randf_range(-55, 55), rng.randf_range(-55, 55))

# Clustered mid-ground dressing (advisor #3): tight boulder/crystal clusters
# hugging landmarks (tree bases, the wild rock, road bends) so empty grass
# reads handcrafted, not tiled. Clustered, not evenly scattered.
func _scatter_dressing() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _terrain_seed + 991
	var root := Node3D.new()
	root.name = "dressing"
	add_child(root)
	_fog_roots.append(root)
	var spots: Array = []
	for rid in resources:
		var r: Node3D = resources[rid]
		if r != null and is_instance_valid(r) \
				and str(r.get_script().resource_path).ends_with("tree.gd"):
			spots.append(r.global_position)
	spots.append(_map_data().get("wild_pos", Vector3(0, 0, 55)))
	var crystal_mat := StandardMaterial3D.new()
	crystal_mat.albedo_color = Color(0.55, 0.4, 0.8)
	crystal_mat.emission_enabled = true
	crystal_mat.emission = Color(0.6, 0.45, 0.9)
	crystal_mat.emission_energy_multiplier = 0.6
	for p in spots:
		if rng.randf() > 0.45:
			continue
		for k in rng.randi_range(1, 2):
			var ang := rng.randf() * TAU
			var rad := rng.randf_range(1.5, 3.0)
			var pos := Vector3(p.x + cos(ang) * rad, 0,
					p.z + sin(ang) * rad)
			if rng.randf() < 0.25:
				var sh := MeshInstance3D.new()
				var cm := BoxMesh.new()
				cm.size = Vector3(0.3, rng.randf_range(0.6, 1.2), 0.3)
				sh.mesh = cm
				sh.material_override = crystal_mat
				root.add_child(sh)
				sh.position = Vector3(pos.x,
						terrain_height(pos) + 0.3, pos.z)
				sh.rotation = Vector3(0, rng.randf() * TAU, 0)
			else:
				var rk: Node3D = Visuals.rock_model3d()
				if rk == null:
					continue
				root.add_child(rk)
				rk.global_position = Vector3(pos.x,
						terrain_height(pos) - 0.2, pos.z)
				Visuals.normalize_model3d(rk, rng.randf_range(0.5, 1.1))
				rk.rotation = Vector3(0, rng.randf() * TAU, 0)

func _prop_blocked(pos: Vector3, bases: Array) -> bool:
	for b in bases:
		if pos.distance_to(Vector3(b)) < 14.0:
			return true
	for c in _camp_spots():
		if pos.distance_to(Vector3(c.pos)) < 10.0:
			return true
	# Keep the gold-mine apron clear so nothing blocks the view of it.
	for rid in resources:
		var r: Node3D = resources[rid]
		if r != null and is_instance_valid(r) \
				and str(r.get_script().resource_path).ends_with("gold_mine.gd"):
			if pos.distance_to(r.global_position) < 8.0:
				return true
	var p2 := Vector2(pos.x, pos.z)
	if _river_dist(p2) < 6.0:
		return true
	for seg in _lane_segments():
		if Terrain.dist_to_seg(p2, seg[0], seg[1]) < 3.4:
			return true
	return false

func _place_prop(key: String, pos: Vector3, rng: RandomNumberGenerator) -> void:
	pos.y = terrain_height(pos)
	if key == "tree":
		var t := Node3D.new()
		t.set_script(load("res://scripts/tree.gd"))
		var base_foliage: Color = Color(0.72, 0.95, 0.5) \
				if str(_map_data().get("theme", "winter")) == "summer" \
				else Color.WHITE
		t.theme_tint = base_foliage * Terrain.zone_tint(pos.x, pos.z)
		add_child(t)
		t.position = pos
		t.resource_id = _next_resource_id
		_next_resource_id += 1
		resources[t.resource_id] = t
		t.tree_exited.connect(func() -> void: resources.erase(t.resource_id))
		_fog_props.append(t)
		return
	var d := Node3D.new()
	d.set_script(load("res://scripts/deco.gd"))
	add_child(d)
	d.position = pos
	d.setup(key, rng.randf_range(0.8, 1.4), Terrain.zone_tint(pos.x, pos.z))
	_fog_props.append(d)

# ---------- P7 ground narration: lane roads, base plazas, wild patch ----------

## Active base slots (sorted side indices). Plazas, insignia and rim props
## build ONLY for slots a player actually occupies — orphan plaza discs at
## unused LAN slots read as stray tan plates / road spurs on the wide view
## (user playtest 12-29). Falls back to all slots pre-setup.
func _active_base_slots() -> Array:
	var n: int = _map_data().get("base_positions", []).size()
	if spawned_sides.size() < 2:
		var all: Array = []
		for i in n:
			all.append(i)
		return all
	var keys: Array = spawned_sides.keys()
	keys.sort()
	var out: Array = []
	for k in keys:
		if int(k) < n:
			out.append(int(k))
	return out


## Lane-road centerlines: consecutive base_positions pairs (closed loop),
## matching the creep-march topology (side i marches to side i+1).
func _lane_segments() -> Array:
	if spawned_sides.size() < 2:
		return _all_lane_candidates()
	var segs: Array = []
	for path in _lane_paths():
		for i in path.size() - 1:
			var a: Vector3 = path[i]
			var b: Vector3 = path[i + 1]
			segs.append([Vector2(a.x, a.z), Vector2(b.x, b.z)])
	return segs

## M1 lane skeleton: waypoint paths for the active layout. Two factions ->
## Dota-style mid + two arcing side lanes; three or more -> a ring of chords
## between consecutive active bases.
func _lane_paths() -> Array:
	var key := "%s|%d" % [map_id, spawned_sides.size()]
	if _lane_paths_cache.has(key):
		return _lane_paths_cache[key]
	var positions: Array = _map_data().get("base_positions", [])
	var paths: Array = []
	if spawned_sides.size() >= 3 and positions.size() >= 3:
		# Ring closes among the ACTIVE sides (gate defect: modding by the full
		# slot count sent side 2's chord to an inactive base).
		var n_side := spawned_sides.size()
		for i in n_side:
			var a: Vector3 = positions[i % n_side]
			var b: Vector3 = positions[(i + 1) % n_side]
			paths.append([Vector3(a.x, 0, a.z), Vector3(b.x, 0, b.z)])
	elif spawned_sides.size() == 2 and positions.size() >= 2:
		var side_keys: Array = spawned_sides.keys()
		side_keys.sort()
		paths = _arc_paths(_base_pos(int(side_keys[0])),
				_base_pos(int(side_keys[1])))
	elif positions.size() >= 2:
		paths = _arc_paths(positions[0], positions[1])
	_lane_paths_cache[key] = paths
	return paths

## Mid chord + two arcs bowing perpendicular away from the base axis.
func _arc_paths(a: Vector3, b: Vector3) -> Array:
	var ax := Vector2(a.x, a.z)
	var bx := Vector2(b.x, b.z)
	var d := bx - ax
	var perp := Vector2(-d.y, d.x)
	var bow := 40.0 if d.length() > 70.0 else 30.0
	perp = perp.normalized() * bow
	var paths: Array = [[Vector3(ax.x, 0, ax.y), Vector3(bx.x, 0, bx.y)]]
	for sgn in [1.0, -1.0]:
		var m1: Vector2 = _clamp_play(ax.lerp(bx, 0.3) + perp * sgn)
		var m2: Vector2 = _clamp_play(ax.lerp(bx, 0.7) + perp * sgn)
		paths.append([Vector3(ax.x, 0, ax.y), Vector3(m1.x, 0, m1.y),
				Vector3(m2.x, 0, m2.y), Vector3(bx.x, 0, bx.y)])
	return paths

func _clamp_play(p: Vector2) -> Vector2:
	var r := p.length()
	return p * (68.0 / r) if r > 68.0 else p

## Union of every road layout a map can produce (full base loop + the
## two-faction 3-lane set) — prop scatter and camp placement validate
## against it so nothing lands on a road that might exist once sides settle.
func _all_lane_candidates() -> Array:
	if _lane_candidates_cache.has(map_id):
		return _lane_candidates_cache[map_id]
	var segs: Array = []
	var positions: Array = _map_data().get("base_positions", [])
	if positions.size() >= 2:
		for i in positions.size():
			var a: Vector3 = positions[i]
			var b: Vector3 = positions[(i + 1) % positions.size()]
			segs.append([Vector2(a.x, a.z), Vector2(b.x, b.z)])
		for p in _arc_paths(positions[0], positions[1]):
			for i in p.size() - 1:
				segs.append([Vector2(p[i].x, p[i].z), Vector2(p[i + 1].x, p[i + 1].z)])
	_lane_candidates_cache[map_id] = segs
	return segs

## M1/M2 jungle camps: deterministic seeded sampler — spots must sit in the
## jungle (>=6 m off every candidate road, >=9 m off the river, clear of
## bases/wild/each other). Deepest spots become the large camps.
func _camp_spots() -> Array:
	if _camp_cache.has(map_id):
		return _camp_cache[map_id]
	var rng := RandomNumberGenerator.new()
	rng.seed = abs(hash(map_id + "|camps")) % 100000 + 13
	var positions: Array = _map_data().get("base_positions", [])
	var wild: Vector3 = _map_data().get("wild_pos", Vector3(0, 0, 55))
	var segs := _all_lane_candidates()
	var cands: Array = []
	for attempt in 500:
		var p := Vector2(rng.randf_range(-62, 62), rng.randf_range(-62, 62))
		if _camp_valid(p, positions, wild, segs, cands):
			cands.append(p)
	cands.sort_custom(func(a: Vector2, b: Vector2) -> bool:
			return a.length() > b.length())
	var spots: Array = []
	for i in mini(7, cands.size()):
		var tier := "large" if i < 3 else "small"
		spots.append({"pos": Vector3(cands[i].x, 0, cands[i].y), "tier": tier})
	_camp_cache[map_id] = spots
	return spots

func _camp_valid(p: Vector2, positions: Array, wild: Vector3,
		segs: Array, taken: Array) -> bool:
	for b in positions:
		if Vector2(p.x - b.x, p.y - b.z).length() < 14.0:
			return false
	if Vector2(p.x - wild.x, p.y - wild.z).length() < 10.0:
			return false
	if _river_dist(p) < 9.0:
			return false
	for seg in segs:
		if Terrain.dist_to_seg(p, seg[0], seg[1]) < 6.0:
			return false
	for t in taken:
		if Vector2(p.x - t.x, p.y - t.y).length() < 13.0:
			return false
	return true

## M2 river: runs through the map center along the diagonal that passes the
## wild site — every map's wild cove sits ON the river.
func _river_line() -> Dictionary:
	var wild: Vector3 = _map_data().get("wild_pos", Vector3(0, 0, 55))
	var anti: bool = abs(wild.x + wild.z) <= abs(wild.x - wild.z)
	var nrm := Vector2(1.0, 1.0).normalized() if anti \
			else Vector2(1.0, -1.0).normalized()
	var off: float = float(_map_data().get("river_offset", 0.0))
	return {"n": nrm, "half_w": 4.5, "off": off}

func _river_dist(p: Vector2) -> float:
	var rl := _river_line()
	return abs(rl["n"].dot(p) - rl["off"])

## Road/river crossings -> bridge spans (deduped within 8 m).
func _river_crossings(segs: Array) -> Array:
	var rl := _river_line()
	var n2: Vector2 = rl["n"]
	var out: Array = []
	for seg in segs:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var fa := n2.dot(a)
		var fb := n2.dot(b)
		if fa * fb > 0.0:
			continue
		var t := fa / (fa - fb) if absf(fa - fb) > 0.0001 else 0.5
		var pt := a.lerp(b, t)
		if pt.length() > 82.0:
			continue
		var dup := false
		for o in out:
			if Vector2(pt.x - o["pt"].x, pt.y - o["pt"].y).length() < 8.0:
				dup = true
				break
		if not dup:
			out.append({"pt": pt, "dir": (b - a).normalized()})
	return out


## Gate-mouth clearance (user playtest 12-30): a pine sitting on the gate
## mouth crowds the pathing silhouette. Every gate spot (9.5 m out of each
## base along its roads, same computation as the framing) keeps trees >= 7 m
## clear: fixed classic offsets are nudged out, scatter spots are retried.
func _gate_spots() -> Array:
	var out: Array[Vector2] = []
	var segs := _lane_segments()
	var positions: Array = _map_data().get("base_positions", [])
	for p in positions:
		var bp := Vector2(p.x, p.z)
		for seg in segs:
			var toward := Vector2.ZERO
			if seg[0].distance_to(bp) < 0.01:
				toward = (seg[1] - seg[0]).normalized()
			elif seg[1].distance_to(bp) < 0.01:
				toward = (seg[0] - seg[1]).normalized()
			if toward != Vector2.ZERO:
				out.append(bp + toward * 9.5)
	return out

func _clear_of_gates(pos: Vector3) -> Vector3:
	var p2 := Vector2(pos.x, pos.z)
	for g in _gate_spots():
		for _it in 4:
			var d := p2.distance_to(g)
			if d >= 7.0:
				break
			var away: Vector2 = p2 - g
			if away.length_squared() < 1e-6:
				away = Vector2(0.0, 1.0)
			p2 = g + away.normalized() * 7.2
	return Vector3(p2.x, pos.y, p2.y)

func _near_gate(pos: Vector3) -> bool:
	for g in _gate_spots():
		if Vector2(pos.x, pos.z).distance_to(g) < 7.0:
			return true
	return false

## Push a fixed-position prop off the lane roads: the classic TREE_OFFSETS
## spawn at fixed world spots, so nudge perpendicular away from any road
## centerline closer than the scatter clearance (gate defect D1, 12-27).
func _clear_of_roads(pos: Vector3) -> Vector3:
	var p2 := Vector2(pos.x, pos.z)
	for seg in _lane_segments():
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		for _it in 4:
			var ab := b - a
			var t := clampf((p2 - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
			var cp := a + ab * t
			var d := p2.distance_to(cp)
			if d >= 4.2:
				break
			var away := (p2 - cp)
			if away.length_squared() < 1e-6:
				away = Vector2(0.0, 1.0)
			p2 = cp + away.normalized() * 4.4
	return Vector3(p2.x, pos.y, p2.y)


## M2 river body: two opaque vertex-color ribbons (deep + current) along the
## band diagonal. Static per map — no sides dependency, built once.
var _river_current_mat: StandardMaterial3D
var _river_t := 0.0

func _build_center_fountain() -> void:
	# Classic-RTS reference: a central plaza/fountain centerpiece at the map origin.
	var root := Node3D.new()
	root.name = "center_fountain"
	add_child(root)
	var disc := MeshInstance3D.new()
	disc.mesh = Terrain.plaza_disc_mesh(Vector2.ZERO, 9.0,
			_terrain_seed + 3, _terrain_amp, _terrain_bases,
			Color(0.50, 0.48, 0.44), 8.0)
	var dm := StandardMaterial3D.new()
	dm.vertex_color_use_as_albedo = true
	dm.roughness = 1.0
	dm.cull_mode = BaseMaterial3D.CULL_DISABLED
	disc.material_override = dm
	disc.position.y = 0.05
	root.add_child(disc)
	var basin := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.6
	cyl.bottom_radius = 3.0
	cyl.height = 0.8
	basin.mesh = cyl
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.55, 0.55, 0.6)
	bm.roughness = 0.9
	basin.material_override = bm
	basin.position = Vector3(0, 0.5, 0)
	root.add_child(basin)
	var water := MeshInstance3D.new()
	var wd := CylinderMesh.new()
	wd.top_radius = 2.3
	wd.bottom_radius = 2.3
	wd.height = 0.1
	water.mesh = wd
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.25, 0.5, 0.65)
	wmat.roughness = 0.3
	water.material_override = wmat
	water.position = Vector3(0, 0.85, 0)
	root.add_child(water)
	var crystal := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(0.5, 2.2, 0.5)
	crystal.mesh = cb
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.4, 0.8, 0.75)
	cm.emission_enabled = true
	cm.emission = Color(0.4, 0.85, 0.8)
	cm.emission_energy_multiplier = 0.8
	crystal.material_override = cm
	crystal.position = Vector3(0, 1.6, 0)
	root.add_child(crystal)

func _build_river() -> void:
	var rl := _river_line()
	var n2: Vector2 = rl["n"]
	var roff: float = rl["off"]
	var along := Vector2(-n2.y, n2.x)
	# Scoped to the interior channel (advisor round 5, user priority): the
	# ribbon ends well inside the ground square so the river can never read
	# as an outer moat wrapping the map edge.
	var a := along * -84.0 + n2 * roff
	var b := along * 84.0 + n2 * roff
	var theme := str(_map_data().get("theme", "winter"))
	var deep := Color(0.13, 0.34, 0.48, 1.0) if theme == "summer" \
			else Color(0.17, 0.29, 0.44, 1.0)
	var shal := Color(0.27, 0.54, 0.62, 1.0) if theme == "summer" \
			else Color(0.3, 0.44, 0.6, 1.0)
	var root := Node3D.new()
	root.name = "river"
	# Flush (not recessed): the ribbon conforms to the heightfield per-vertex.
	# Lift kept BELOW the lowest road lift (0.22+0.14*1.2 = 0.388) so roads
	# ford the stream cleanly now that the floating bridge slabs are gone
	# (advisor round 5): water = height_at + 0.22 + 0.12.
	root.position.y = 0.12
	add_child(root)
	var wm := StandardMaterial3D.new()
	wm.vertex_color_use_as_albedo = true
	wm.roughness = 0.55
	wm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var outer := MeshInstance3D.new()
	outer.name = "river_body"
	outer.mesh = Terrain.path_ribbon_mesh(Vector2(a.x, a.y), Vector2(b.x, b.y),
			3.0, _terrain_seed + 11, _terrain_amp, _terrain_bases, deep, 6.0, 64,
			deep.darkened(0.4), 0.22, 0.12, 0.7)
	outer.material_override = wm
	root.add_child(outer)
	var inner := MeshInstance3D.new()
	inner.name = "river_current"
	inner.mesh = Terrain.path_ribbon_mesh(Vector2(a.x, a.y), Vector2(b.x, b.y),
			1.4, _terrain_seed + 12, _terrain_amp, _terrain_bases, shal, 6.0, 64,
			shal.darkened(0.35), 0.22, 0.12, 0.7)
	inner.material_override = wm.duplicate() as StandardMaterial3D
	_river_current_mat = inner.material_override
	inner.position.y = 0.03
	root.add_child(inner)
	# Rock-lined banks + capped ends (advisor #1): boulder clusters hug the
	# banks so the ribbon doesn't read as a floating blue slab.
	var rrng := RandomNumberGenerator.new()
	rrng.seed = _terrain_seed + 77
	var along2 := Vector2(-n2.y, n2.x)
	for t in 13:
		var c := along2 * (-80.0 + float(t) * (160.0 / 12.0))
		for sgn: float in [1.0, -1.0]:
			var bank := c + n2 * (3.2 * sgn)
			var rk: Node3D = Visuals.rock_model3d()
			if rk == null:
				continue
			root.add_child(rk)
			rk.global_position = Vector3(bank.x,
					terrain_height(Vector3(bank.x, 0, bank.y)) - 0.3, bank.y)
			Visuals.normalize_model3d(rk, rrng.randf_range(1.0, 2.2))
			rk.rotation = Vector3(0, rrng.randf() * TAU, 0)

## Lane roads follow the active layout — rebuild the road-following decor
## (ribbons, flowers/scorch, plaza props, framing, braziers) once sides
## settle (solo: 2 sides at start; LAN: again as joiners arrive).
func _rebuild_lane_decor() -> void:
	for nm in ["ground_paths", "ground_wear", "ground_decals", "plaza_props",
			"edge_framing", "braziers", "ornaments", "base_auras"]:
		var old := get_node_or_null(nm)
		if old != null:
			remove_child(old)
			old.queue_free()
	_build_ground_paths()
	_scatter_ground_decals()
	_pack_plazas()
	_build_edge_framing()
	_build_braziers()
	# Ornaments ride the rebuild so fountains track the ACTIVE bases (a solo
	# game no longer decorates the LAN-only base slots).
	_place_ornaments()

## Opaque decal meshes over the ground: worn-path ribbons along every lane
## segment, cobble plaza discs at the bases and the wild site. Vertex-color
## tints shift the neutral tiles per theme (colors multiply the albedo).
func _build_ground_paths() -> void:
	var m := _map_data()
	var theme := str(m.get("theme", "winter"))
	var tint := Color(0.96, 0.92, 0.84) if theme == "summer" else Color(0.90, 0.92, 0.97)
	var root := Node3D.new()
	root.name = "ground_paths"
	add_child(root)
	var pm := StandardMaterial3D.new()
	pm.albedo_texture = load("res://art/tiles/path_tile.png")
	pm.roughness = 1.0
	pm.vertex_color_use_as_albedo = true
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var zm := StandardMaterial3D.new()
	zm.albedo_texture = load("res://art/tiles/plaza_tile.png")
	zm.roughness = 1.0
	zm.vertex_color_use_as_albedo = true
	zm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var edge := Color(0.60, 0.76, 0.44, 1.0) if theme == "summer" \
			else Color(0.74, 0.81, 0.86, 1.0)
	var wear := Node3D.new()
	wear.name = "ground_wear"
	add_child(wear)
	# Road/wear lift scales with the relief: the ground mesh interpolates
	# between grid vertices, so on slopes it can sit ~0.13*amp above the
	# point-sampled height_at the ribbon uses — a flat +0.22 lift (calibrated
	# at amp 1.6) let grass poke over the roads once amp rose to 2.4
	# (user playtest 12-29: "some of the grass goes over the path").
	var road_lift := road_lift_value()
	# Road ribbons terminate at the plaza RIM, not the base center: three
	# lanes converging on one point stacked/fanned across the Town Hall
	# (advisor round 6). Trim only the drawn geometry — creep march paths
	# keep the full skeleton.
	var positions: Array = m.get("base_positions", [])
	var act_bases: Array = []
	for bi in _active_base_slots():
		act_bases.append(positions[bi])
	for seg in _lane_segments():
		var a2: Vector2 = seg[0]
		var b2: Vector2 = seg[1]
		for base in act_bases:
			var b2d := Vector2(base.x, base.z)
			var d0 := a2.distance_to(b2d)
			if d0 > 0.01 and d0 < 11.5:
				a2 += (b2 - a2).normalized() * (11.5 - d0)
			var d1 := b2.distance_to(b2d)
			if d1 > 0.01 and d1 < 11.5:
				b2 += (a2 - b2).normalized() * (11.5 - d1)
		var mi := MeshInstance3D.new()
		mi.mesh = Terrain.path_ribbon_mesh(a2, b2, 2.3,
				_terrain_seed, _terrain_amp, _terrain_bases, tint,
				6.0, 48, edge, road_lift)
		mi.material_override = pm
		root.add_child(mi)
		# Dirt edge-wear: narrow ribbons hugging the road border (chunk 1).
		var ab: Vector2 = b2 - a2
		var abr := ab.normalized()
		var perp := Vector2(-abr.y, abr.x) * 2.9
		for sgn in [1.0, -1.0]:
			var wi := MeshInstance3D.new()
			wi.mesh = Terrain.path_ribbon_mesh(a2 + perp * sgn,
					b2 + perp * sgn, 0.7, _terrain_seed + 3,
					_terrain_amp, _terrain_bases,
					Color(tint.r * 0.82, tint.g * 0.82, tint.b * 0.82, 1.0),
					6.0, 24, edge, road_lift)
			wi.material_override = pm
			wear.add_child(wi)
	for bi in _active_base_slots():
		var p: Vector3 = positions[bi]
		var mi2 := MeshInstance3D.new()
		mi2.mesh = Terrain.plaza_disc_mesh(Vector2(p.x, p.z), 8.0,
				_terrain_seed, _terrain_amp, _terrain_bases, tint, 8.0)
		mi2.material_override = zm
		root.add_child(mi2)
	# R6 base insignia: an opaque side-coloured roundel + crystal diamond over
	# each base plaza (the Warden mark). Opaque vertex colour on purpose — the
	# target GL driver drops transparent world-space overlay quads.
	var imat := StandardMaterial3D.new()
	imat.vertex_color_use_as_albedo = true
	imat.roughness = 1.0
	imat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var aura_root := Node3D.new()
	aura_root.name = "base_auras"
	add_child(aura_root)
	for bi in _active_base_slots():
		var bp: Vector3 = positions[bi]
		# Neutral warm glow (a side-color ring/roundel under the base read as a
		# colored rectangle artifact, user playtest 12-29); team identity lives
		# on units / rings / overhead bars.
		var glow: Color = Color(0.9, 0.84, 0.62)
		var imi := MeshInstance3D.new()
		imi.name = "insignia_%d" % bi
		imi.mesh = Terrain.insignia_mesh(Vector2(bp.x, bp.z), 5.5,
				Color(0.42, 0.40, 0.36), glow, _terrain_seed, _terrain_amp,
				_terrain_bases, 0.26, 18)
		imi.material_override = imat
		root.add_child(imi)
		var aura := MeshInstance3D.new()
		aura.name = "base_aura_%d" % bi
		var tor := TorusMesh.new()
		tor.inner_radius = 6.9
		tor.outer_radius = 7.2
		aura.mesh = tor
		var am := StandardMaterial3D.new()
		am.albedo_color = glow
		am.emission_enabled = true
		am.emission = glow
		am.emission_energy_multiplier = 0.35
		am.roughness = 0.6
		aura.material_override = am
		aura.position = Vector3(bp.x,
				terrain_height(bp) + 0.12, bp.z)
		aura_root.add_child(aura)
	# Bridge slabs REMOVED (advisor round 5): flat stone spans read as
	# floating brown beams over the water at wide zoom. Roads now ford the
	# scoped river (water lift < road lift); a proper arched crossing is
	# queued as separate work.
	var wild: Vector3 = m.get("wild_pos", Vector3(0, 0, 55))
	var mi3 := MeshInstance3D.new()
	# Wild-site disc recolored to dark rubble stone — the near-white cobble
	# read as a stray white plate under the mid-map rock island (user/advisor
	# wide-shot review 12-29).
	mi3.mesh = Terrain.plaza_disc_mesh(Vector2(wild.x, wild.z), 5.0,
			_terrain_seed + 5, _terrain_amp, _terrain_bases,
			Color(0.40, 0.38, 0.34), 8.0)
	mi3.material_override = zm
	root.add_child(mi3)

# ---------- Chunk 1 ground narration: roadside flowers + camp scorch ----------

## Deterministic decoration pass: flower clusters hug the lane-road edges
## (inside the hedge offset). Opaque meshes only — transparent overlay quads
## never rendered on the target GL driver. (Camp scorch squares + R4 dirt
## patches REMOVED 12-29: user playtest flagged them as stray brown plates.)
func _scatter_ground_decals() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = abs(hash(map_id)) % 100000 + 101
	var segs := _lane_segments()
	var decals_root := Node3D.new()
	decals_root.name = "ground_decals"
	add_child(decals_root)
	var placed := 0
	for attempt in 1600:
		if placed >= 22:
			break
		var pos := Vector2(rng.randf_range(-82, 82), rng.randf_range(-82, 82))
		var dmin := 1e9
		for seg in segs:
			dmin = minf(dmin, Terrain.dist_to_seg(pos, seg[0], seg[1]))
		if dmin < 3.5 or dmin > 5.2:
			continue
		var bad := false
		for c in _camp_spots():
			if pos.distance_to(Vector2(c.pos.x, c.pos.z)) < 7.0:
				bad = true
		var w: Vector3 = _map_data().get("wild_pos", Vector3(0, 0, 55))
		if pos.distance_to(Vector2(w.x, w.z)) < 7.0:
			bad = true
		# Keep the base clear radius (props_test) flower-free.
		var bpos: Array = _map_data().get("base_positions", [])
		if bpos.size() > 0:
			for bp in bpos:
				if pos.distance_to(Vector2(bp.x, bp.z)) < 15.5:
					bad = true
		else:
			var b0: Vector3 = _base_pos(0)
			var b1: Vector3 = _base_pos(1)
			if pos.distance_to(Vector2(b0.x, b0.z)) < 15.5:
				bad = true
			if pos.distance_to(Vector2(b1.x, b1.z)) < 15.5:
				bad = true
		if bad:
			continue
		var dnode := Node3D.new()
		dnode.set_script(load("res://scripts/deco.gd"))
		decals_root.add_child(dnode)
		dnode.position = Vector3(pos.x,
				terrain_height(Vector3(pos.x, 0, pos.y)), pos.y)
		dnode.setup("flowers", rng.randf_range(0.8, 1.3))
		placed += 1


# ---------- Chunk 5 pack the plazas: base-rim prop clusters ----------

## Reference RTS frames crowd every base with life (crates, tents, dummies,
## banner poles). Deterministic rim clusters per base, off the road corridor.
func _pack_plazas() -> void:
	var positions: Array = _map_data().get("base_positions", [])
	if positions.size() == 0:
		return
	var segs := _lane_segments()
	var root := Node3D.new()
	root.name = "plaza_props"
	add_child(root)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.30, 0.18)
	wood.roughness = 1.0
	wood.cull_mode = BaseMaterial3D.CULL_DISABLED
	var kinds := ["crate", "crate", "tent", "dummy", "pole", "pole"]
	for bi in _active_base_slots():
		var bp: Vector3 = positions[bi]
		var base := Vector2(bp.x, bp.z)
		# Gate fix (8b68de5 cycle 1): scan rim angles and keep only slots
		# clear of EVERY lane corridor (offsets from one lane's axis cannot
		# converge where two lanes converge at the base).
		var slots: Array = []
		for ai in 24:
			var a := TAU * float(ai) / 24.0
			var cand := base + Vector2(cos(a), sin(a)) * 7.0
			var ok := true
			for seg in segs:
				if Terrain.dist_to_seg(cand, seg[0], seg[1]) < 4.3:
					ok = false
					break
			if ok:
				slots.append(cand)
		for ki in kinds.size():
			if ki >= slots.size():
				break
			var pp: Vector2 = slots[ki]
			var kind: String = kinds[ki]
			if kind == "crate" or kind == "tent":
				var d := Node3D.new()
				d.set_script(load("res://scripts/deco.gd"))
				root.add_child(d)
				d.position = Vector3(pp.x, terrain_height(Vector3(pp.x, 0, pp.y)), pp.y)
				d.setup(kind, 1.0)
				d.name = "plaza_prop_%d_%s%d" % [bi, kind, ki]
				continue
			if kind == "dummy":
				var dummy := Node3D.new()
				root.add_child(dummy)
				dummy.position = Vector3(pp.x, terrain_height(Vector3(pp.x, 0, pp.y)), pp.y)
				var post := MeshInstance3D.new()
				post.mesh = Terrain.box_mesh(Vector3.ZERO, Vector3(0.22, 1.6, 0.22),
						0.0, Color(0.42, 0.30, 0.18), Color(0.5, 0.38, 0.22))
				post.position = Vector3(0, 0.8, 0)
				post.material_override = wood
				dummy.add_child(post)
				var bar := MeshInstance3D.new()
				bar.mesh = Terrain.box_mesh(Vector3.ZERO, Vector3(1.2, 0.18, 0.18),
						0.0, Color(0.42, 0.30, 0.18), Color(0.5, 0.38, 0.22))
				bar.position = Vector3(0, 1.15, 0)
				bar.material_override = wood
				dummy.add_child(bar)
				var head := MeshInstance3D.new()
				head.mesh = Terrain.box_mesh(Vector3.ZERO, Vector3(0.45, 0.45, 0.45),
						0.0, Color(0.75, 0.62, 0.42), Color(0.82, 0.7, 0.5))
				head.position = Vector3(0, 1.55, 0)
				head.material_override = wood
				dummy.add_child(head)
				dummy.name = "plaza_prop_%d_dummy" % bi
				continue
			# pole
			var pole := Node3D.new()
			root.add_child(pole)
			pole.position = Vector3(pp.x, terrain_height(Vector3(pp.x, 0, pp.y)), pp.y)
			var shaft := MeshInstance3D.new()
			shaft.mesh = Terrain.box_mesh(Vector3.ZERO, Vector3(0.14, 3.0, 0.14),
					0.0, Color(0.35, 0.28, 0.2), Color(0.45, 0.36, 0.26))
			shaft.position = Vector3(0, 1.5, 0)
			shaft.material_override = wood
			pole.add_child(shaft)
			var flag := MeshInstance3D.new()
			flag.mesh = Terrain.box_mesh(Vector3.ZERO, Vector3(1.1, 0.6, 0.06),
					0.0, Color(0.72, 0.28, 0.20), Color(0.8, 0.35, 0.25))
			flag.position = Vector3(0.55, 2.7, 0)
			flag.material_override = wood
			pole.add_child(flag)
			pole.name = "plaza_prop_%d_pole%d" % [bi, ki]


# ---------- P8 edge framing: border band, lane hedges, gates, statues ----------

## Keep framing props out of the play space: bases, camps, wild site and the
## border band ring; lane-side hedges live between the road and those.
func _framing_blocked(cp: Vector2, bases: Array, wild2: Vector2,
		segs: Array) -> bool:
	for b in bases:
		if cp.distance_to(b) < 12.0:
			return true
	for c in _camp_spots():
		if cp.distance_to(Vector2(c.pos.x, c.pos.z)) < 11.0:
			return true
	if cp.distance_to(wild2) < 8.0:
		return true
	if cp.length() > 86.0:
		return true
	# Adjacent lane corridors converge at the base joints: a hedge offset from
	# one road can land on another's centerline (gate defect, 12-27).
	for seg in segs:
		if Terrain.dist_to_seg(cp, seg[0], seg[1]) < 4.7:
			return true
	return false


## Dota-style framing: a structured border band (hedge/rock segments + posts)
## instead of a bare rock ring, hedge strips parallel to every lane road,
## stone gates at each lane exit and a plaza statue per base. Boxes ride the
## heightfield; opaque vertex-colored geometry = the proven target-GL channel.
func _build_edge_framing() -> void:
	var m := _map_data()
	var theme := str(m.get("theme", "winter"))
	var summer := theme == "summer"
	# Border ring REMOVED (user playtest 12-30: the low-contrast green band
	# read as a thin dashed fence even after the hedge organicism/widening);
	# the perimeter ruin MultiMesh + border rocks + horizon monoliths now
	# carry the edge on their own. stone_a/b stay for the plaza statues.
	var stone_a: Color = Color(0.52, 0.48, 0.42) if summer else Color(0.44, 0.46, 0.52)
	var stone_b: Color = Color(0.58, 0.52, 0.44) if summer else Color(0.50, 0.50, 0.55)
	# Chunk 2 material language: moss/snow crowns, banner + torch accents.
	var banner_col: Color = Color(0.72, 0.28, 0.20) if summer else Color(0.28, 0.40, 0.62)
	var cap_pal: Array = [Color(0.92, 0.88, 0.75), Color(0.94, 0.78, 0.30),
			Color(0.88, 0.50, 0.62)]
	var root := Node3D.new()
	root.name = "edge_framing"
	add_child(root)
	var hmat := StandardMaterial3D.new()
	hmat.vertex_color_use_as_albedo = true
	hmat.roughness = 1.0
	hmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var smat := StandardMaterial3D.new()
	smat.vertex_color_use_as_albedo = true
	smat.roughness = 1.0
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var positions: Array = m.get("base_positions", [])
	var bases: Array = []
	for p in positions:
		bases.append(Vector2(p.x, p.z))
	var wp: Vector3 = m.get("wild_pos", Vector3(0, 0, 55))
	var wild2 := Vector2(wp.x, wp.z)
	var segs := _lane_segments()
	var frng := RandomNumberGenerator.new()
	frng.seed = 909090
	# Lane-side hedge strips: 8 m chunks with gaps, offset 5.5 m either side.
	# Lane-side hedge cubes REMOVED (user playtest 12-29: "no cube on the
	# map"); roads read via the ribbon + roadside flowers + braziers.
	# Gates: pillar pair + lintel at 9.5 m out of each base along its roads.
	var gi := 0
	for bi in bases.size():
		var bp: Vector2 = bases[bi]
		for seg in segs:
			var toward := Vector2.ZERO
			if seg[0].distance_to(bp) < 0.01:
				toward = (seg[1] - seg[0]).normalized()
			elif seg[1].distance_to(bp) < 0.01:
				toward = (seg[0] - seg[1]).normalized()
			else:
				continue
			var gp := bp + toward * 9.5
			var nrm := Vector2(-toward.y, toward.x)
			# Darker saturated gate stone (the flat light-grey lintel/pillars read
			# as debug geometry); warmer summer / cooler winter, lit top.
			var gate_stone: Color = Color(0.30, 0.26, 0.20) if summer \
					else Color(0.26, 0.28, 0.36)
			var gs := gate_stone.lerp(gate_stone.lightened(0.08), frng.randf())
			var gt: Color = gs.lightened(0.12)
			for sgn: float in [1.0, -1.0]:
				var pp := gp + nrm * 3.2 * sgn
				var mi := MeshInstance3D.new()
				mi.name = "gate_%d_%d_pil%d" % [gi, gi, int(sgn > 0.0)]
				mi.mesh = Terrain.box_mesh(Vector3.ZERO,
						Vector3(1.2, 3.4, 1.2), 0.0, gs, gt, 0.08, gi * 3)
				mi.material_override = smat
				root.add_child(mi)
				mi.position = Vector3(pp.x,
						terrain_height(Vector3(pp.x, 0, pp.y)) + 1.7, pp.y)
			var mi := MeshInstance3D.new()
			mi.name = "gate_%d_%d_lin" % [gi, gi]
			mi.mesh = Terrain.box_mesh(Vector3.ZERO,
					Vector3(7.6, 0.6, 1.2), atan2(-nrm.y, nrm.x), gs, gt,
					0.08, gi * 3 + 1)
			mi.material_override = smat
			root.add_child(mi)
			mi.position = Vector3(gp.x,
					terrain_height(Vector3(gp.x, 0, gp.y)) + 3.4, gp.y)
			# Glowing rune seam under the lintel + angled buttresses (advisor #2)
			# so the gate ties to the crystal banner instead of a plain slab.
			var seam_mat := StandardMaterial3D.new()
			seam_mat.albedo_color = Color(0.35, 0.85, 0.8)
			seam_mat.emission_enabled = true
			seam_mat.emission = Color(0.35, 0.85, 0.8)
			seam_mat.emission_energy_multiplier = 0.8
			var seam := MeshInstance3D.new()
			seam.name = "orn_seam_%d" % gi
			seam.mesh = Terrain.box_mesh(Vector3.ZERO, Vector3(6.8, 0.12, 0.12),
					atan2(-nrm.y, nrm.x), Color(0.35, 0.85, 0.8),
					Color(0.35, 0.85, 0.8), 0, gi)
			seam.material_override = seam_mat
			root.add_child(seam)
			seam.position = Vector3(gp.x,
					terrain_height(Vector3(gp.x, 0, gp.y)) + 3.02, gp.y)
			# Darker bevel trim under the lintel + a small emissive crest on the
			# outer face (user playtest 12-30: the lintel still read as plain
			# grey concrete; the trim line + Warden-teal diamond give it a
			# silhouette instead of a flat slab).
			var trim := MeshInstance3D.new()
			trim.name = "orn_trim_%d" % gi
			trim.mesh = Terrain.box_mesh(Vector3.ZERO, Vector3(7.9, 0.22, 1.4),
					atan2(-nrm.y, nrm.x), gs.darkened(0.45), gs.darkened(0.30),
					0.06, gi * 7)
			trim.material_override = smat
			root.add_child(trim)
			trim.position = Vector3(gp.x,
					terrain_height(Vector3(gp.x, 0, gp.y)) + 3.06, gp.y)
			var crest := MeshInstance3D.new()
			crest.name = "orn_crest_%d" % gi
			crest.mesh = Terrain.box_mesh(Vector3.ZERO, Vector3(0.55, 0.55, 0.14),
					0.0, Color(0.35, 0.85, 0.8), Color(0.55, 0.95, 0.9), 0, gi)
			crest.material_override = seam_mat
			root.add_child(crest)
			crest.basis = Basis(Vector3.UP, atan2(-nrm.y, nrm.x)) \
					* Basis(Vector3(0, 0, 1), PI / 4.0)
			crest.position = Vector3(gp.x + toward.x * 0.68,
					terrain_height(Vector3(gp.x, 0, gp.y)) + 3.4,
					gp.y + toward.y * 0.68)
			for sgn2: float in [1.0, -1.0]:
				var butt := MeshInstance3D.new()
				butt.name = "orn_butt_%d_%d" % [gi, int(sgn2 > 0.0)]
				butt.mesh = Terrain.box_mesh(Vector3.ZERO, Vector3(0.7, 2.4, 0.7),
						0.0, gs, gt, 0.08, gi * 5)
				butt.material_override = smat
				root.add_child(butt)
				butt.position = Vector3(gp.x + nrm.x * 4.1 * sgn2,
						terrain_height(Vector3(gp.x + nrm.x * 4.1 * sgn2, 0,
							gp.y + nrm.y * 4.1 * sgn2)) + 1.1,
					gp.y + nrm.y * 4.1 * sgn2)
				butt.rotation = Vector3(0.0, atan2(-nrm.y, nrm.x), -0.35 * sgn2)
			# Banner hanging from the lintel + torches on the pillar caps.
			var bn := MeshInstance3D.new()
			bn.name = "orn_banner_%d" % gi
			bn.mesh = Terrain.box_mesh(Vector3.ZERO, Vector3(0.5, 1.6, 0.12),
					atan2(-nrm.y, nrm.x), banner_col, banner_col.darkened(0.2), 0.05, gi)
			bn.material_override = hmat
			root.add_child(bn)
			bn.position = Vector3(gp.x,
					terrain_height(Vector3(gp.x, 0, gp.y)) + 2.7, gp.y)
			for tsg: float in [1.0, -1.0]:
				var tp: Vector2 = gp + nrm * 3.2 * tsg
				var tm := MeshInstance3D.new()
				tm.name = "orn_torch_%d_%d" % [gi, int(tsg > 0.0)]
				tm.mesh = Terrain.box_mesh(Vector3.ZERO, Vector3(0.35, 0.5, 0.35),
						0.0, gs, Color(0.95, 0.62, 0.18))
				tm.material_override = smat
				root.add_child(tm)
				tm.position = Vector3(tp.x,
						terrain_height(Vector3(tp.x, 0, tp.y)) + 3.6, tp.y)
			gi += 1
	# Plaza statues: pedestal + body + head at each base, off the main road.
	var si := 0
	for bi in bases.size():
		var bp: Vector2 = bases[bi]
		var nrm := Vector2.ZERO
		for seg in segs:
			if seg[0].distance_to(bp) < 0.01:
				nrm = Vector2(-(seg[1] - seg[0]).normalized().y, (seg[1] - seg[0]).normalized().x)
				break
			if seg[1].distance_to(bp) < 0.01:
				nrm = Vector2((seg[0] - seg[1]).normalized().y, -(seg[0] - seg[1]).normalized().x)
				break
		if nrm == Vector2.ZERO:
			si += 1
			continue
		var sp := bp + nrm * 6.0
		var base_y := terrain_height(Vector3(sp.x, 0, sp.y))
		var ss := stone_a.lerp(stone_b, frng.randf())
		var st: Color = ss.lightened(0.15)
		var parts := [
			[Vector3(1.6, 0.5, 1.6), 0.25],
			[Vector3(0.9, 1.8, 0.9), 1.4],
			[Vector3(0.6, 0.6, 0.6), 2.6],
		]
		for k in parts.size():
			var s: Vector3 = parts[k][0]
			var mi := MeshInstance3D.new()
			mi.name = "statue_%d_%d" % [si, k]
			mi.mesh = Terrain.box_mesh(Vector3.ZERO, s, 0.0, ss, st)
			mi.material_override = smat
			root.add_child(mi)
			mi.position = Vector3(sp.x, base_y + parts[k][1], sp.y)
		si += 1

# ---------- R3 ornament props (TRELLIS2 GLBs, 12-28) ----------

const ORNAMENT_HEIGHTS := {
	"fountain": 1.7, "warden_crystal": 2.4, "ruin_fragment": 1.8,
	"banner_pole": 4.2, "statue": 2.8,
}

## Deterministic seeded placement of the five R3 ornament GLBs:
## fountain at each base's plaza edge, warden crystal at the deepest camp,
## ruin fragment on a river cove, banner pole beside the first gate, statue
## by the wild site. Missing GLB = skip that prop (the procedural framing
## set stays the baseline); same seed every peer = no replication needed.
func _place_ornaments() -> void:
	var V := load("res://scripts/visuals.gd")
	var m := _map_data()
	var positions: Array = m.get("base_positions", [])
	var bases: Array = []
	for p in positions:
		bases.append(Vector3(p.x, 0, p.z))
	if bases.size() < 2:
		bases = [_base_pos(0), _base_pos(1)]
	var segs := _lane_segments()
	var wild: Vector3 = m.get("wild_pos", Vector3(0, 0, 55))
	var rng := RandomNumberGenerator.new()
	rng.seed = abs(hash(map_id + "|ornaments")) % 100000 + 29
	var root := Node3D.new()
	root.name = "ornaments"
	add_child(root)
	_fog_roots.append(root)
	var spots: Array = []
	# Fountain: behind each ACTIVE base (away from the map centre along the
	# base axis). The old perpendicular plaza-edge spot landed <4.7 m off the
	# arcing side lanes near the base (gate defect: twin_lanes solo placed
	# only 1 of 2 fountains). Only bases an active lane touches get one, so a
	# solo game decorates just the active pair.
	for bi in bases.size():
		var bp: Vector3 = bases[bi]
		var bp2 := Vector2(bp.x, bp.z)
		var touched := false
		for seg in segs:
			var a: Vector2 = seg[0]
			var b: Vector2 = seg[1]
			if a.distance_to(bp2) < 0.01 or b.distance_to(bp2) < 0.01:
				touched = true
				break
		if not touched:
			continue
		var away := bp2.normalized() if bp2.length() > 0.01 else Vector2.RIGHT
		spots.append(["fountain", bp2 + away * 8.5])
	# Warden crystal: at the deepest camp, offset toward the map centre so it
	# clears the 4 m camp-core rule (gate defect: the camp point itself is
	# forbidden, so the crystal was silently skipped on tight maps).
	var camps := _camp_spots()
	if camps.size() > 0:
		var cp: Vector3 = camps[0]["pos"]
		var cp2 := Vector2(cp.x, cp.z)
		var to_c := -cp2
		var cdir := to_c.normalized() if to_c.length() > 0.01 else Vector2.RIGHT
		spots.append(["warden_crystal", cp2 + cdir * 5.5])
	# Ruin fragment (river cove) REMOVED (in-game report 12-30: "next to the
	# big rock, some weird artifacts") — the TRELLIS2 props beside the wild
	# site read as stray debris at playtest distance/angle.
	# Banner pole: beside the first gate of base 0.
	if segs.size() > 0:
		var bp0 := Vector2(bases[0].x, bases[0].z)
		var seg: Array = segs[0]
		var toward := Vector2.ZERO
		if seg[0].distance_to(bp0) < 0.01:
			toward = (seg[1] - seg[0]).normalized()
		elif seg[1].distance_to(bp0) < 0.01:
			toward = (seg[0] - seg[1]).normalized()
		if toward != Vector2.ZERO:
			var nrm := Vector2(-toward.y, toward.x)
			spots.append(["banner_pole", bp0 + toward * 9.5 + nrm * 5.2])
	# Statue beside the wild cove REMOVED (same report: the wild-site zone
	# keeps carrying its own rock + rubble disc; no ornament props there).
	var w2 := Vector2(wild.x, wild.z)
	var orn_i := 0
	for sp in spots:
		var key: String = sp[0]
		var n: Node3D = V.ornament_model3d(key)
		if n == null:
			continue
		var p2: Vector2 = sp[1]
		var found := false
		# Wild-site exclusion (16 m): no ornament props near the big rock.
		for attempt in 8:
			if _orn_clear(p2, bases, segs, wild) \
					and p2.distance_to(w2) >= 16.0:
				found = true
				break
			p2 += Vector2(rng.randf_range(-2.0, 2.0), rng.randf_range(-2.0, 2.0))
		if not found:
			continue
		var holder := Node3D.new()
		# Unique names (gate defect: 4 fountains all claimed "orn_fountain";
		# Godot renumbered collisions to unstable @Node3D@ keys).
		holder.name = "orn_%s_%d" % [key, orn_i]
		orn_i += 1
		root.add_child(holder)
		holder.position = Vector3(p2.x,
				terrain_height(Vector3(p2.x, 0, p2.y)), p2.y)
		holder.rotation_degrees.y = rng.randf_range(0.0, 360.0)
		holder.add_child(n)
		# Scale/recenter after the holder is placed: normalize_model3d
		# writes the child's position/scale in holder space (feet at y=0).
		V.normalize_model3d(n, float(ORNAMENT_HEIGHTS.get(key, 2.0)))

## Ornament clearance: inside the play ring, off base/camp/wild cores and
## every lane corridor (same 4.7 m hedge offset the framing uses).
func _orn_clear(p2: Vector2, bases: Array, segs: Array,
		wild: Vector3) -> bool:
	if p2.length() > 84.0:
		return false
	for b in bases:
		if Vector2(b.x - p2.x, b.z - p2.y).length() < 5.0:
			return false
	for c in _camp_spots():
		if Vector2(c.pos.x - p2.x, c.pos.z - p2.y).length() < 4.0:
			return false
	if Vector2(wild.x - p2.x, wild.z - p2.y).length() < 4.0:
		return false
	if _river_dist(p2) < 5.2:
		return false
	for seg in segs:
		if Terrain.dist_to_seg(p2, seg[0], seg[1]) < 4.7:
			return false
	return true

## Deterministic river-cove search: a perch ~6 m off the river line (river
## half-width is 4.5), clear of roads/bases — seeded retry keeps it stable.
func _river_cove_spot(rng: RandomNumberGenerator) -> Vector2:
	var rl := _river_line()
	var n2: Vector2 = rl["n"]
	var tang := Vector2(-n2.y, n2.x)
	for attempt in 60:
		var t := rng.randf_range(-58.0, 58.0)
		var off := 6.0 if rng.randf() < 0.5 else -6.0
		var p := tang * t + n2 * off
		if _orn_clear_simple(p):
			return p
	return Vector2.ZERO

func _orn_clear_simple(p2: Vector2) -> bool:
	if p2.length() > 80.0:
		return false
	if _river_dist(p2) < 5.2:
		return false
	for seg in _all_lane_candidates():
		if Terrain.dist_to_seg(p2, seg[0], seg[1]) < 5.0:
			return false
	return true

# ---------- P10 overhead unit bars (projected 2D, Dota-style) ----------

const BAR_DIST := 75.0

var _bar_layer: CanvasLayer
var _hud: CanvasLayer
var _bar_pool := {}   # unit uid -> Control (name label + hp bg + fill)
var side_kills := {}  # side -> kill count (P11 top-bar score)


func _side_name(side: int) -> String:
	return ["Blue", "Red", "Green", "Yellow"][clampi(side, 0, 3)]


## Projected 2D readability bars above units: name + level, team-colored
## HP fill. Heroes/soldiers/workers always; creeps once damaged or selected.
## 2D overlay on a CanvasLayer = crisp text and no gl-compat risk (3D text
## and transparent overlay quads both misbehaved on the target driver).
func _update_unit_bars() -> void:
	if _bar_layer == null or camera == null:
		return
	var vs := my_side if my_side >= 0 else 0
	var sel_count := selected.size()
	var alive := {}
	for uid in units:
		var u: Node3D = units[uid]
		if u == null or not is_instance_valid(u):
			continue
		var ut: String = u.unit_type
		var sel: bool = selected.has(uid)
		# Fog hides the unit itself — its bar must hide with it (12-31
		# report: "the helth bar of the eneme is visable" over the fog).
		if not u.visible:
			continue
		var show := sel
		if not show:
			show = ut == "hero" or ut == "soldier" or ut == "worker"
			if not show and u.hp < u.max_hp * 0.999:
				show = true
		if not show:
			continue
		# Anchor above the body's ACTUAL rendered height (3D units carry h3d in
		# vis_height; the old _HEAD_H*1.2 sprite calibration mis-positioned bars
		# over 3D torsos). Gap clears the 26px bar so it sits above the head.
		var head := u.global_position + Vector3(
				0.0, float(u.vis_height) + 0.6, 0.0)
		if camera.global_position.distance_to(head) > BAR_DIST:
			continue
		var fwd: Vector3 = -camera.global_basis.z
		if (head - camera.global_position).dot(fwd) <= 0.0:
			continue
		var sp: Vector2 = camera.unproject_position(head)
		alive[uid] = true
		var ctl: Control = _bar_pool.get(uid)
		if ctl == null:
			ctl = _make_unit_bar()
			_bar_layer.add_child(ctl)
			_bar_pool[uid] = ctl
		ctl.visible = true
		ctl.position = sp - Vector2(ctl.size.x * 0.5, 0.0)
		var lbl: Label = ctl.get_child(0)
		var fill: ColorRect = ctl.get_child(2)
		# Crowd declutter (advisor): the HP bar + team color stay on everyone,
		# but NAMES only on heroes and small selections, so a 10-unit clash
		# doesn't print ten overlapping labels.
		lbl.visible = ut == "hero" or (sel and sel_count <= 4)
		var nm := _unit_bar_name(u)
		if lbl.text != nm:
			lbl.text = nm
		if sel:
			lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 0.6))
		else:
			lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
		fill.color = Color(0.3, 0.85, 0.35) if u.side == vs else Color(0.85, 0.3, 0.25)
		fill.size.x = 52.0 * clampf(u.hp_ratio(), 0.0, 1.0)
	for uid in _bar_pool.keys():
		if not alive.has(uid):
			_bar_pool[uid].queue_free()
			_bar_pool.erase(uid)


func _unit_bar_name(u: Node3D) -> String:
	var ut: String = u.unit_type
	if ut == "hero":
		var kit: String = u.hero_kit
		var nm := str(Abilities.KITS.get(kit, {}).get("name", "Hero"))
		return nm + " Lv.%d" % u.level
	if ut == "soldier":
		var t: int = int(squad_tier.get(u.side, 0))
		return ["Footman", "Elite", "Champion"][clampi(t, 0, 2)]
	if ut == "worker":
		return "Worker"
	return "Creep"


func _make_unit_bar() -> Control:
	var ctl := Control.new()
	ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ctl.custom_minimum_size = Vector2(56, 26)
	ctl.size = Vector2(56, 26)
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.position = Vector2(0, 0)
	lbl.size = Vector2(56, 14)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	lbl.add_theme_constant_override("outline_size", 4)
	ctl.add_child(lbl)
	var bg := ColorRect.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.position = Vector2(1, 17)
	bg.size = Vector2(54, 7)
	bg.color = Color(0.08, 0.08, 0.08, 0.85)
	ctl.add_child(bg)
	var fill := ColorRect.new()
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.position = Vector2(2, 18)
	fill.size = Vector2(52, 5)
	fill.color = Color(0.3, 0.85, 0.35)
	ctl.add_child(fill)
	return ctl

# ---------- P9 light anchors: roadside braziers + pulsing flames ----------

var _braziers := []     # {g, flames, embers, phase} per brazier group
var _brazier_t := 0.0
var _brazier_smat: StandardMaterial3D


## Roadside + plaza braziers: stone base, alpha-blended flame quads, a glow
## sprite and rising embers. Warm fire on summer maps, pale frost-flame on
## winter maps. Additive effect quads are the proven target-GL channel
## (fx.gd sparks/shields use the same pattern); no real lights, no shaders.
func _build_braziers() -> void:
	_braziers.clear()  # rebuild-safe: the list must not keep freed refs
	var m := _map_data()
	var summer := str(m.get("theme", "winter")) == "summer"
	var flame_tint := Color(1.0, 0.62, 0.25) if summer else Color(0.55, 0.75, 1.0)
	var glow_tint := Color(1.0, 0.55, 0.2) if summer else Color(0.5, 0.7, 1.0)
	var stone: Color = Color(0.5, 0.46, 0.4) if summer else Color(0.42, 0.44, 0.5)
	var stone_top := stone.lightened(0.15)
	var flame_tex: Texture2D = load("res://art/fx/flame.png")
	var glow_tex: Texture2D = load("res://art/fx/glow.png")
	var segs := _lane_segments()
	var positions: Array = m.get("base_positions", [])
	var bases: Array = []
	for p in positions:
		bases.append(Vector2(p.x, p.z))
	var gate_spots: Array = []
	for bp in bases:
		for seg in segs:
			var toward := Vector2.ZERO
			if seg[0].distance_to(bp) < 0.01:
				toward = (seg[1] - seg[0]).normalized()
			elif seg[1].distance_to(bp) < 0.01:
				toward = (seg[0] - seg[1]).normalized()
			if toward != Vector2.ZERO:
				gate_spots.append(bp + toward * 9.5)
	var spots: Array = []
	for seg in segs:
		var a: Vector2 = seg[0]
		var dir: Vector2 = seg[1] - seg[0]
		var len := dir.length()
		if len < 20.0:
			continue
		var nrm := dir / len
		var side := Vector2(-nrm.y, nrm.x)
		var step := 0
		for t in range(10.0, len - 6.0, 20.0):
			var sgn := 1.0 if step % 2 == 0 else -1.0
			spots.append(a + nrm * float(t) + side * 3.4 * sgn)
			step += 1
	for bp in bases:
		var nrm2 := Vector2.ZERO
		for seg in segs:
			if seg[0].distance_to(bp) < 0.01 or seg[1].distance_to(bp) < 0.01:
				var d: Vector2 = (seg[1] - seg[0]).normalized()
				nrm2 = Vector2(-d.y, d.x)
				break
		if nrm2 != Vector2.ZERO:
			spots.append(bp + nrm2 * 7.5)
			spots.append(bp - nrm2 * 7.5)
	var root := Node3D.new()
	root.name = "braziers"
	add_child(root)
	var wp: Vector3 = m.get("wild_pos", Vector3(0, 0, 55))
	for i in spots.size():
		var cp: Vector2 = spots[i]
		var bad := cp.length() > 84.0
		if not bad:
			for seg in segs:
				if Terrain.dist_to_seg(cp, seg[0], seg[1]) < 3.0:
					bad = true
		for g in gate_spots:
			if cp.distance_to(g) < 5.0:
				bad = true
		if cp.distance_to(Vector2(wp.x, wp.z)) < 12.0:
			bad = true
		if bad:
			continue
		var g := Node3D.new()
		g.name = "brazier_%d" % i
		g.position = Vector3(cp.x, terrain_height(Vector3(cp.x, 0, cp.y)), cp.y)
		root.add_child(g)
		var base_mi := MeshInstance3D.new()
		base_mi.mesh = Terrain.box_mesh(Vector3.ZERO, Vector3(0.5, 0.9, 0.5),
				0.0, stone, stone_top)
		base_mi.position = Vector3(0, 0.45, 0)
		base_mi.material_override = _brazier_stone_mat()
		g.add_child(base_mi)
		var bowl := MeshInstance3D.new()
		bowl.mesh = Terrain.box_mesh(Vector3.ZERO, Vector3(0.8, 0.25, 0.8),
				0.0, stone, stone_top)
		bowl.position = Vector3(0, 1.0, 0)
		bowl.material_override = _brazier_stone_mat()
		g.add_child(bowl)
		var flames: Array = []
		var embers: Array = []
		for k in 2:
			var fq := MeshInstance3D.new()
			fq.mesh = QuadMesh.new()
			(fq.mesh as QuadMesh).size = Vector2(0.9, 1.3)
			fq.material_override = _brazier_add_mat(flame_tex, flame_tint)
			fq.position = Vector3(0, 1.65 + k * 0.15, 0)
			g.add_child(fq)
			flames.append(fq)
		var glowq := MeshInstance3D.new()
		glowq.mesh = QuadMesh.new()
		(glowq.mesh as QuadMesh).size = Vector2(3.4, 3.4)
		glowq.material_override = _brazier_add_mat(glow_tex,
				Color(glow_tint.r, glow_tint.g, glow_tint.b, 0.45))
		glowq.position = Vector3(0, 1.7, 0)
		g.add_child(glowq)
		for k in 2:
			var eq := MeshInstance3D.new()
			eq.mesh = QuadMesh.new()
			(eq.mesh as QuadMesh).size = Vector2(0.16, 0.16)
			eq.material_override = _brazier_add_mat(glow_tex,
					Color(glow_tint.r, glow_tint.g, glow_tint.b, 0.8))
			eq.position = Vector3(0, 2.0, 0)
			g.add_child(eq)
			embers.append(eq)
		# The chunk-3 opaque ground pool (glow_pool_*) was REMOVED per the
		# 12-30 in-game report ("I don't like the spotlights, remove them"): the
		# pale ellipse read as a stray light cone on the grass. Flames, glow
		# sprite and embers stay.
		_braziers.append({"g": g, "flames": flames, "embers": embers,
				"phase": float(i) * 1.7})
		_fog_props.append(g)


func _brazier_stone_mat() -> StandardMaterial3D:
	if _brazier_smat == null:
		_brazier_smat = StandardMaterial3D.new()
		_brazier_smat.vertex_color_use_as_albedo = true
		_brazier_smat.roughness = 1.0
		_brazier_smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _brazier_smat


func _brazier_add_mat(tex: Texture2D, tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.albedo_color = tint
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


## Flame pulse + ember rise + camera-facing billboards, once per frame.
func _pulse_braziers(delta: float) -> void:
	if _braziers.is_empty() or camera == null:
		return
	_brazier_t += delta
	for b in _braziers:
		var g: Node3D = b["g"]
		g.global_basis = camera.global_basis
		var ph: float = b["phase"]
		var s1 := 1.0 + 0.16 * sin(_brazier_t * 6.0 + ph)
		var s2 := 1.0 + 0.09 * sin(_brazier_t * 9.0 + ph * 2.0)
		# Chunk 3: flames grow with camera distance so wide shots still read.
		var dist: float = camera.global_position.distance_to(g.global_position)
		var s_dist := clampf(dist / 26.0, 1.0, 2.1)
		for f in b["flames"]:
			f.scale = Vector3(s2 * s_dist, s1 * s_dist, 1.0)
		var ei := 0
		for e in b["embers"]:
			var cyc := fmod(_brazier_t * 0.6 + ph + float(ei) * 0.8, 1.6)
			e.position.y = 1.8 + cyc
			var sc := clampf(1.0 - cyc / 1.6, 0.15, 1.0)
			e.scale = Vector3(sc, sc, 1.0)
			ei += 1

# ---------- visuals settings menu (F11) ----------

func _vis_defaults() -> Dictionary:
	var m := _map_data()
	return {
		"sun": float(m.get("sun_energy", 1.35)),
		"ambient": float(m.get("ambient_energy", 0.5)),
		"fill": 0.22,
		"glow": 0.6,
		# Snow is a winter story: off by default on summer maps (user
		# playtest 12-26: "no need for snow in the summer").
		"snow_on": str(m.get("theme", "winter")) != "summer",
		"snow_amount": 350.0,
		"shake_scale": 1.0,
		"reduce_flash": false,
		"shadows": false,
		"sfx_vol": 0.0,
		"music_vol": 0.0,
	}

func _toggle_visuals_menu() -> void:
	_vis_open = not _vis_open
	if _vis_menu == null:
		_build_vis_menu()
	_vis_menu.visible = _vis_open

func _build_vis_menu() -> void:
	_vis_menu = CanvasLayer.new()
	_vis_menu.layer = 21
	_vis_menu.visible = false
	add_child(_vis_menu)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vis_menu.add_child(root)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -360
	panel.offset_right = -12
	panel.offset_top = 12
	panel.offset_bottom = 430
	UiTheme.style_panel(panel)
	root.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)
	var title := Label.new()
	title.text = "VISUALS  (F11 closes)"
	title.add_theme_font_size_override("font_size", 20)
	vbox.add_child(title)
	_vis_sliders = {}
	_vis_sliders["sun"] = _vis_row(vbox, "Sun light", 0.0, 3.0, 0.05, "sun")
	_vis_sliders["ambient"] = _vis_row(vbox, "Ambient", 0.0, 1.0, 0.01, "ambient")
	_vis_sliders["fill"] = _vis_row(vbox, "Fill light", 0.0, 1.0, 0.01, "fill")
	_vis_sliders["glow"] = _vis_row(vbox, "Glow", 0.0, 1.5, 0.05, "glow")
	_vis_sliders["snow_amount"] = _vis_row(vbox, "Snow density", 0.0, 800.0, 10.0, "snow_amount")
	_vis_sliders["shake_scale"] = _vis_row(vbox, "Screen shake", 0.0, 1.0, 0.05, "shake_scale")
	_vis_sliders["sfx_vol"] = _vis_row(vbox, "SFX volume", -24.0, 0.0, 1.0, "sfx_vol")
	_vis_sliders["music_vol"] = _vis_row(vbox, "Music volume", -24.0, 0.0, 1.0, "music_vol")
	_vis_check = CheckButton.new()
	_vis_check.text = "Snow on"
	_vis_check.button_pressed = bool(_vis.snow_on)
	_vis_check.toggled.connect(func(on: bool) -> void:
		_set_vis("snow_on", on))
	vbox.add_child(_vis_check)
	_vbox_add_check2(vbox)
	var reset := Button.new()
	reset.text = "Reset to map defaults"
	reset.pressed.connect(_reset_vis)
	vbox.add_child(reset)
	UiTheme.style_button(reset)
	_sync_vis_ui()

func _vis_row(parent: Control, label_text: String, lo: float, hi: float,
		step: float, key: String) -> HSlider:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	parent.add_child(box)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(110, 0)
	lbl.add_theme_font_size_override("font_size", 13)
	box.add_child(lbl)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(func(v: float) -> void:
		_set_vis(key, v))
	box.add_child(s)
	return s

func _set_vis(key: String, value: float) -> void:
	_vis[key] = value
	_apply_vis()
	_save_vis()

func _set_vis_bool(key: String, value: bool) -> void:
	_vis[key] = value
	_apply_vis()
	_save_vis()

func _vbox_add_check2(vbox: VBoxContainer) -> void:
	_vis_check2 = CheckButton.new()
	_vis_check2.text = "Reduce flashing"
	_vis_check2.button_pressed = bool(_vis.reduce_flash)
	_vis_check2.toggled.connect(func(on: bool) -> void:
		_set_vis_bool("reduce_flash", on))
	vbox.add_child(_vis_check2)
	_vis_check3 = CheckButton.new()
	_vis_check3.text = "Sun shadows (strong GPUs)"
	_vis_check3.button_pressed = bool(_vis.shadows)
	_vis_check3.toggled.connect(func(on: bool) -> void:
		_set_vis_bool("shadows", on))
	vbox.add_child(_vis_check3)

func _reset_vis() -> void:
	_vis = _vis_defaults()
	_sync_vis_ui()
	_apply_vis()
	_save_vis()

func _sync_vis_ui() -> void:
	for key in _vis_sliders:
		var s: HSlider = _vis_sliders[key]
		s.set_value_no_signal(float(_vis[key]))
	if _vis_check != null:
		_vis_check.set_pressed_no_signal(bool(_vis.snow_on))
	if _vis_check2 != null:
		_vis_check2.set_pressed_no_signal(bool(_vis.reduce_flash))
	if _vis_check3 != null:
		_vis_check3.set_pressed_no_signal(bool(_vis.shadows))

func _apply_vis() -> void:
	if _sun != null:
		_sun.light_energy = float(_vis.sun)
	if _fill != null:
		_fill.light_energy = float(_vis.fill)
	if _env != null:
		_env.ambient_light_energy = float(_vis.ambient)
		_env.glow_intensity = float(_vis.glow)
	if _snow != null:
		_snow.emitting = bool(_vis.snow_on)
		_snow.amount = int(maxf(float(_vis.snow_amount), 1.0))  # engine rejects amount < 1; "no snow" is the on-off toggle
	Fx.shake_scale = clampf(float(_vis.shake_scale), 0.0, 1.0)
	Fx.reduce_flashing = bool(_vis.reduce_flash)
	# Sun shadow-maps are opt-in (off by default = old-GPU safe; the 4080-class
	# GPUs can enable them for depth). Tight range keeps the map sharp.
	if _sun != null:
		_sun.shadow_enabled = bool(_vis.shadows)
		_sun.directional_shadow_max_distance = 60.0 if bool(_vis.shadows) else 0.0
	Sound.set_sfx_volume(float(_vis.sfx_vol))
	Sound.set_music_volume(float(_vis.music_vol))

func _vis_section() -> String:
	# Per-theme tuning (user 12-26): summer and winter keep separate F11
	# settings; a legacy single-section config carries over as fallback.
	return "vis_%s" % str(_map_data().get("theme", "winter"))

func _load_vis() -> void:
	_vis = _vis_defaults()
	var cf := ConfigFile.new()
	if cf.load(VIS_CFG) != OK:
		return
	var sec := _vis_section()
	if not cf.has_section(sec):
		sec = "vis"
	_vis.sun = float(cf.get_value(sec, "sun", _vis.sun))
	_vis.ambient = float(cf.get_value(sec, "ambient", _vis.ambient))
	_vis.fill = float(cf.get_value(sec, "fill", _vis.fill))
	_vis.glow = float(cf.get_value(sec, "glow", _vis.glow))
	_vis.snow_on = bool(cf.get_value(sec, "snow_on", _vis.snow_on))
	_vis.snow_amount = float(cf.get_value(sec, "snow_amount", _vis.snow_amount))
	_vis.shake_scale = float(cf.get_value(sec, "shake_scale", _vis.shake_scale))
	_vis.reduce_flash = bool(cf.get_value(sec, "reduce_flash", _vis.reduce_flash))
	_vis.shadows = bool(cf.get_value(sec, "shadows", _vis.shadows))
	_vis.sfx_vol = float(cf.get_value(sec, "sfx_vol", _vis.sfx_vol))
	_vis.music_vol = float(cf.get_value(sec, "music_vol", _vis.music_vol))

func _save_vis() -> void:
	var cf := ConfigFile.new()
	var sec := _vis_section()
	cf.set_value(sec, "sun", _vis.sun)
	cf.set_value(sec, "ambient", _vis.ambient)
	cf.set_value(sec, "fill", _vis.fill)
	cf.set_value(sec, "glow", _vis.glow)
	cf.set_value(sec, "snow_on", _vis.snow_on)
	cf.set_value(sec, "snow_amount", _vis.snow_amount)
	cf.set_value(sec, "shake_scale", _vis.shake_scale)
	cf.set_value(sec, "reduce_flash", _vis.reduce_flash)
	cf.set_value(sec, "shadows", _vis.shadows)
	cf.set_value(sec, "sfx_vol", _vis.sfx_vol)
	cf.set_value(sec, "music_vol", _vis.music_vol)
	cf.save(VIS_CFG)

@rpc("authority", "reliable")
func net_spawn_unit(uid: int, pos: Vector3, side: int, type: String, extra := {}) -> void:
	if units.has(uid):
		return  # duplicate catch-up/live race — keep the first
	_next_unit_id = maxi(_next_unit_id, uid + 1)
	_spawn_unit(uid, pos, SIDE_COLORS.get(side, Color.WHITE), side, type, extra)

func _net_extra(u: Node3D) -> Dictionary:
	# Client-relevant spawn data. Simulation data (bounty, leash, march) is
	# host-only — clients never simulate.
	var extra := {}
	if u.hero_kit != "":
		extra["kit"] = u.hero_kit
	return extra

func _spawn_building(side: int, kind: String, pos: Vector3, bid := -1,
		instant := false) -> void:
	if bid >= 0:
		if buildings.has(bid):
			return  # duplicate catch-up/live race — keep the first
		_next_building_id = maxi(_next_building_id, bid + 1)
	var b := Node3D.new()
	b.set_script(load("res://scripts/building.gd"))
	b.position = pos
	b.position.y = terrain_height(pos)
	add_child(b)
	b.setup(side, kind, bid if bid >= 0 else _next_building_id)
	b.arena = self
	b.sim_enabled = solo or multiplayer.is_server()
	if not instant and not no_construction:
		b.begin_construction()
	_next_building_id += 1
	buildings[b.building_id] = b
	_mark_nav_dirty()
	if not solo and multiplayer.is_server():
		net_spawn_building.rpc(side, kind, pos, b.building_id)

@rpc("authority", "reliable")
func net_spawn_building(side: int, kind: String, pos: Vector3, bid: int) -> void:
	# LAN clients receive finished structures: the host runs the build
	# simulation (authoritative); a client-side vat could never tick to
	# completion, so clients skip the construction phase.
	_spawn_building(side, kind, pos, bid, true)

func _spawn_resource(kind: String, pos: Vector3, rid := -1) -> void:
	var r := Node3D.new()
	r.set_script(load("res://scripts/tree.gd" if kind == "tree" else "res://scripts/gold_mine.gd"))
	r.position = pos
	r.position.y = terrain_height(pos)
	if kind == "tree":
		# Slight variety so the forest doesn't look cloned.
		r.scale = Vector3.ONE * randf_range(0.85, 1.15)
		r.rotation.y = randf() * TAU
	r.set_meta("kind", kind)
	add_child(r)
	if rid >= 0:
		r.resource_id = rid
	else:
		r.resource_id = _next_resource_id
		_next_resource_id += 1
	resources[r.resource_id] = r
	r.tree_exited.connect(func() -> void: resources.erase(r.resource_id))
	_fog_props.append(r)
	_mark_nav_dirty()
	if not solo and multiplayer.is_server():
		net_spawn_resource.rpc(kind, pos, r.resource_id)

@rpc("authority", "reliable")
func net_spawn_resource(kind: String, pos: Vector3, rid: int) -> void:
	if resources.has(rid):
		return  # duplicate catch-up/live race — keep the first
	_next_resource_id = maxi(_next_resource_id, rid + 1)
	_spawn_resource(kind, pos, rid)

func _find_dropoff(side: int) -> Node3D:
	for id in buildings:
		var b: Node3D = buildings[id]
		if b.kind == "townhall" and b.side == side:
			return b
	return null

# ---------- world / camera ----------

# ---------- perimeter alien-ruin MultiMesh modules (advisor #5) ----------
# Three modular pieces (pylon / broken-arch rib / rubble curb) instanced
# around the border so the perimeter reads as alien ruins, not debug boxes.
# Additive: the jittered hedge band (test-locked) stays as backing. Static
# walls don't sway, so MultiMesh is safe here. Bases sink into the ground and
# the bottom is darker to fake contact AO (sun shadow-maps are off).
func _build_perimeter_ruins() -> void:
	var root := Node3D.new()
	root.name = "perimeter_ruins"
	add_child(root)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dark := Color(0.15, 0.16, 0.21)
	var lit := Color(0.38, 0.39, 0.48)
	var meshes: Array = [
		Terrain.box_mesh(Vector3.ZERO, Vector3(0.9, 6.5, 0.9), 0, dark, lit, 0.15, 1),
		Terrain.box_mesh(Vector3.ZERO, Vector3(3.2, 0.7, 0.7), 0, dark, lit, 0.15, 2),
		Terrain.box_mesh(Vector3.ZERO, Vector3(2.6, 0.6, 0.9), 0, dark, lit, 0.2, 3),
	]
	var y_off: Array = [3.0, 1.6, 0.1]
	var transforms: Array = [[], [], []]
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var n := 36
	for i in n:
		var am := TAU * float(i) / float(n) + rng.randf_range(-0.03, 0.03)
		var edge_r: float = 100.0 / max(abs(cos(am)), abs(sin(am)))
		var r := edge_r - 2.0 + rng.randf_range(-1.0, 1.0)
		var c := Vector2(cos(am), sin(am)) * r
		var gy := terrain_height(Vector3(c.x, 0, c.y))
		var ty := i % 3
		var b := Basis(Vector3.UP, am + PI * 0.5 + rng.randf_range(-0.35, 0.35)) \
				.scaled(Vector3.ONE * rng.randf_range(0.85, 1.15))
		transforms[ty].append(Transform3D(b,
				Vector3(c.x, gy + float(y_off[ty]) - 0.3, c.y)))
	for ty in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[ty]
		mm.instance_count = transforms[ty].size()
		for k in transforms[ty].size():
			mm.set_instance_transform(k, transforms[ty][k])
			mm.set_instance_color(k, Color(1, 1, 1, 1) \
					.lerp(Color(0.75, 0.78, 0.9), rng.randf() * 0.35))
		var mi := MultiMeshInstance3D.new()
		mi.name = "ruins_%d" % ty
		mi.multimesh = mm
		mi.material_override = mat
		root.add_child(mi)

## Deterministic per-map elevation features: 2 ridges + 1 hill, seeded from
## the map id; clear of base pads, the wild site, the river band and the rim.
## The smooth capsule domes give the map real height difference AND make the
## sight mechanism bite at unit-vision range (noise relief alone never
## occludes there — probed 12-31). Placement is a deterministic feasible-set
## scan (gate fff1da1 rework): random rejection sampling starved on
## 4-base maps (crossroads leaves ~7 feasible centers of 5041 — 600 draws
## miss it every time), so we enumerate capsule-feasible grid centers and
## let the rng pick one; a feature is skipped only when no shape fits.
func _make_terrain_features(m: Dictionary) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = _terrain_seed + 4242
	var bases: Array = m.get("base_positions", [])
	var wild: Vector3 = m.get("wild_pos", Vector3(0, 0, 55))
	var rl := _river_line()
	var rn: Vector2 = rl["n"]
	var roff: float = rl["off"]
	var feats: Array = []
	for i in range(3):
		var placed := false
		for redraw in range(48):
			if placed:
				break
			var dir := Vector2(cos(rng.randf() * TAU), sin(rng.randf() * TAU))
			var half := 0.0
			var fr := 0.0
			var fh := 0.0
			if i < 2:
				half = rng.randf_range(10.0, 16.0)   # ridge: 20-32 m long
				fr = rng.randf_range(9.0, 12.0)
				fh = rng.randf_range(4.5, 6.5)
			else:
				fr = rng.randf_range(9.0, 12.0)     # hill
				fh = rng.randf_range(5.5, 7.5)
			# Adaptive shrink: tight maps (twin_lanes' 4 dense bases) starve
			# full-size domes — retry smaller (clearance shrinks with fr;
			# height holds, so smaller domes are STEEPER = better LOS occluders).
			var sz := 1.0 - 0.45 * float(redraw) / 47.0
			half *= sz
			fr *= sz
			# Collect every feasible center on a 4 m grid. Cheap inflated
			# center check first (all clearances + half), exact 9-sample
			# capsule check on the survivors.
			var feas: Array[Vector2] = []
			for gz in range(-18, 19):
				if feas.size() >= 24:
					break   # early exit: 24 candidates is plenty for the rng
				for gx in range(-18, 19):
					if feas.size() >= 24:
						break
					var c := Vector2(gx * 4.0, gz * 4.0)
					if c.length() > 72.0 - half:
						continue
					if abs(rn.dot(c) - roff) < 15.0 + fr + half:
						continue
					var skip := false
					for bp in bases:
						if Vector2(c.x - float(bp.x), c.y - float(bp.z)).length() < 24.0 + fr + half:
							skip = true
							break
					if skip or Vector2(c.x - wild.x, c.y - wild.z).length() < 14.0 + fr + half:
						continue
					for ft in feats:
						if Terrain.dist_to_seg(c, ft["a"], ft["b"]) < fr + float(ft["r"]) + 5.0 + half:
							skip = true
							break
					if skip:
						continue
					if _feat_capsule_ok(c - dir * half, c + dir * half, fr,
							bases, wild, rn, roff, feats):
						feas.append(c)
			if feas.is_empty():
				continue
			var pick := feas[rng.randi_range(0, feas.size() - 1)]
			feats.append({"a": pick - dir * half, "b": pick + dir * half,
					"r": fr, "h": fh})
			placed = true
	return feats

## Exact capsule check: 9 samples along a-b, dome radius fr — every sample
## must clear the rim (72), base pads (24+fr: pad_r 20 + margin, capsule-
## aware per the gate fff1da1 reject), the wild site (14+fr), the river
## band (15+fr) and placed features (fr + theirs + 6).
func _feat_capsule_ok(a: Vector2, b: Vector2, fr: float, bases: Array,
		wild: Vector3, rn: Vector2, roff: float, feats: Array) -> bool:
	for s in range(9):
		var p := a.lerp(b, float(s) / 8.0)
		if p.length() > 72.0:
			return false
		for bp in bases:
			if Vector2(p.x - float(bp.x), p.y - float(bp.z)).length() < 24.0 + fr:
				return false
		if Vector2(p.x - wild.x, p.y - wild.z).length() < 14.0 + fr:
			return false
		if abs(rn.dot(p) - roff) < 15.0 + fr:
			return false
		for ft in feats:
			if Terrain.dist_to_seg(p, ft["a"], ft["b"]) < fr + float(ft["r"]) + 5.0:
				return false
	return true

func _build_world() -> void:
	var m := _map_data()
	var amp := float(m.get("terrain_amp", 0.0))
	_terrain_seed = abs(hash(map_id)) % 100000
	_terrain_amp = amp
	_terrain_bases = [_base_pos(0), _base_pos(1)]
	# Carve the river valley BEFORE the ground mesh so mesh + ribbon agree.
	var rl0 := _river_line()
	Terrain.set_river_dip(rl0["n"], rl0["off"], 7.0, 0.0)
	# Elevation features (12-31 intake): seeded ridges + hills — the visible
	# height difference the LOS visibility mechanism rides on. Generated
	# BEFORE the mesh so ground, props, units and sight all sample one field.
	_terrain_features = _make_terrain_features(m)
	Terrain.set_features(_terrain_features)
	var ml := MeshInstance3D.new()
	ml.name = "ground_mesh"
	if amp > 0.0:
		# Relief ground: heightfield mesh, standard material + vertex-UV
		# tiling (no custom shader — the shader path broke on the target
		# GPU). Winding matches ground_grid_mesh (verified on target GL).
		ml.mesh = Terrain.build_mesh(_terrain_seed, amp, _terrain_bases)
		var smat := StandardMaterial3D.new()
		var ground_tex: String = str(_map_data().get(
				"ground_tex", "res://art/tiles/ground_tile.png"))
		smat.albedo_texture = load(ground_tex)
		smat.vertex_color_use_as_albedo = true
		smat.roughness = 1.0
		smat.cull_mode = BaseMaterial3D.CULL_DISABLED
		ml.material_override = smat
	else:
		# Proven-safe ground: baked-tiling quad + StandardMaterial. Custom
		# custom-shader ground + flipped winding failed on the target GL 3.3 driver.
		ml.mesh = Terrain.ground_grid_mesh(24, 32.0, _terrain_seed)
		var smat := StandardMaterial3D.new()
		var ground_tex: String = str(_map_data().get(
				"ground_tex", "res://art/tiles/ground_tile.png"))
		smat.albedo_texture = load(ground_tex)
		smat.vertex_color_use_as_albedo = true
		smat.roughness = 1.0
		# Double-sided: the large flat ground must never be culled on odd
		# drivers (winding was empirically back-facing on the test machine).
		smat.cull_mode = BaseMaterial3D.CULL_DISABLED
		ml.material_override = smat
	add_child(ml)
	_build_ground_paths()
	_build_river()
	_build_edge_framing()
	_build_perimeter_ruins()
	_build_braziers()
	_build_border_rocks()
	_build_horizon()
	if bool(_map_data().get("central_fountain", false)):
		_build_center_fountain()

	var sun := DirectionalLight3D.new()
	_sun = sun
	# Higher sun: shorter shadows, and a tighter shadow range keeps the
	# shadow map sharp instead of smearing huge blobs across the arena.
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-30), 0)
	var sun_color: Color = _map_data().get("sun_color", Color.WHITE)
	sun.light_color = sun_color
	sun.light_energy = float(_map_data().get("sun_energy", 1.2))
	sun.shadow_enabled = false  # sun shadow map smeared huge self-shadow blobs on the target GPU; blob shadows ground the units
	sun.directional_shadow_max_distance = 80.0
	add_child(sun)
	# Cool fill from the opposite azimuth: gives models/ground shape without
	# shadows (shadow-free by design on the target driver).
	var fill := DirectionalLight3D.new()
	_fill = fill
	fill.rotation = Vector3(deg_to_rad(-40), deg_to_rad(150), 0)
	fill.light_energy = 0.22
	fill.light_color = Color(0.75, 0.82, 1.0)
	fill.shadow_enabled = false
	add_child(fill)

## Visual map border: a ring of rock blocks so the arena reads as bounded.
func _build_border_rocks() -> void:
	# MB (12-28): organic TRELLIS2 rock instances replace the box-mesh border
	# ring (the playtest "unnatural cubes"). ONE rock model instanced at varied
	# scale/rotation, feet seated on the heightfield. Box fallback keeps headless
	# gate runs working before rock.glb is committed/present.
	var rock_color: Color = _map_data().get(
		"rock_color", Color(0.26, 0.27, 0.32))
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	for i in 56:
		var t := float(i) / 56.0 * TAU
		var r := 95.0 + rng.randf_range(-1.5, 1.5)
		var px := cos(t) * r
		var pz := sin(t) * r
		var gy := terrain_height(Vector3(px, 0, pz))
		var rock: Node3D = Visuals.rock_model3d()
		if rock != null:
			add_child(rock)
			rock.global_position = Vector3(px, gy - 0.25, pz)
			Visuals.normalize_model3d(rock, rng.randf_range(3.5, 8.0))
			rock.rotation = Vector3(rng.randf_range(-0.12, 0.12),
					t + rng.randf(), rng.randf_range(-0.12, 0.12))
		else:
			var mi := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(rng.randf_range(5.0, 10.0), rng.randf_range(4.0, 9.0),
				rng.randf_range(5.0, 10.0))
			var mat := StandardMaterial3D.new()
			mat.albedo_color = rock_color
			mat.roughness = 1.0
			mi.mesh = box
			mi.material_override = mat
			mi.position = Vector3(px, gy + box.size.y * 0.3, pz)
			mi.rotation = Vector3(rng.randf_range(-0.2, 0.2), t + rng.randf(),
				rng.randf_range(-0.2, 0.2))
			add_child(mi)

	_build_environment()
	_build_snow()

## Horizon framing (advisor review 12-28): the wide view used to end in a flat
## grey void — the ground quad stops at ±100 and beyond it only the sky's
## ground band showed. Dark outer plains (tinted toward the sky horizon for
## cheap aerial perspective — NO fog, user ban 12-25) + a distant rim
## silhouette ring + Warden observation monoliths give the horizon a readable
## edge and Trial identity. Code-only, opaque, deterministic (seed 31337).
## Rim shapes seat on the FLAT outer plains (not the heightfield) so they can
## never float off the ground edge.
func _plain_quad(root: Node3D, nm: String, size: Vector2, x: float, z: float,
			y: float, mat: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	mi.name = nm
	var q := PlaneMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = mat
	mi.position = Vector3(x, y, z)
	root.add_child(mi)

func _build_horizon() -> void:
	var m := _map_data()
	var summer := str(m.get("theme", "winter")) == "summer"
	var sky_horizon: Color = m.get("sky_horizon", Color(0.72, 0.78, 0.86))
	# Distant-land palette — HUE first. The grey read came from desaturating
	# toward the near-white sky horizon; the sky lerp stays small (haze only)
	# and the ground tile textures the plains so they never read flat.
	var ground_tex: String = str(m.get(
			"ground_tex", "res://art/tiles/ground_tile.png"))
	var gtex: Texture2D = load(ground_tex)
	# Winter plains must never read as water: cool OLIVE-GREY land, not the
	# blue-slate that wrapped the wide view in a "moat" (advisor round 5).
	var near_land: Color = Color(0.42, 0.52, 0.30) if summer \
			else Color(0.40, 0.46, 0.34)
	var far_land: Color = near_land.lerp(sky_horizon, 0.18)
	var rim_side: Color = Color(0.12, 0.14, 0.09) if summer \
			else Color(0.14, 0.16, 0.24)
	# Advisor: 2-stop fake aerial perspective (no fog) — dark obsidian/indigo
	# base shifting to a warmer dusty mineral crest.
	var rim_top: Color = Color(0.45, 0.42, 0.30) if summer \
			else Color(0.50, 0.47, 0.40)
	var mono_body: Color = Color(0.15, 0.15, 0.10) if summer \
			else Color(0.21, 0.23, 0.29)
	var mono_top: Color = mono_body.lerp(sky_horizon, 0.14)
	var root := Node3D.new()
	root.name = "horizon"
	add_child(root)
	# Outer plains: two flat quads past the ground edge, textured with the
	# map's own ground tile at a soft distant repeat (uv1_scale), tinted to
	# the land hue. Opaque + cull-disabled (ground winding trap).
	var pm_near := StandardMaterial3D.new()
	pm_near.albedo_texture = gtex
	pm_near.albedo_color = near_land
	pm_near.uv1_scale = Vector3(12, 12, 1)
	pm_near.roughness = 1.0
	pm_near.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pm_far := StandardMaterial3D.new()
	pm_far.albedo_texture = gtex
	pm_far.albedo_color = far_land
	pm_far.uv1_scale = Vector3(18, 18, 1)
	pm_far.roughness = 1.0
	pm_far.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Outer plains as a RING frame outside the ground square (in-game report
	# 12-30: "all the green turned black" — the old CENTERED quads spanned the
	# interior at y≈-0.45/-0.70 and the relief's dips (43% of samples below
	# y=0, min -2.7) poked through them, so the dark plain tint showed as
	# black patches at wide zoom). Inner band 100..180 near tint, outer band
	# 180..260 far tint; banding + seating unchanged.
	for i in 4:
		var sz_in: Vector2 = Vector2(360, 80) if i < 2 else Vector2(80, 360)
		var x_in: float = 0.0 if i < 2 else (-140.0 if i == 2 else 140.0)
		var z_in: float = (-140.0 if i == 0 else 140.0) if i < 2 else 0.0
		_plain_quad(root, "outer_plain_near_%d" % i, sz_in, x_in, z_in,
				-0.45, pm_near)
	for i in 4:
		var sz_ou: Vector2 = Vector2(520, 80) if i < 2 else Vector2(80, 520)
		var x_ou: float = 0.0 if i < 2 else (-220.0 if i == 2 else 220.0)
		var z_ou: float = (-220.0 if i == 0 else 220.0) if i < 2 else 0.0
		_plain_quad(root, "outer_plain_far_%d" % i, sz_ou, x_ou, z_ou,
				-0.70, pm_far)
	# Rim silhouette: 26 distant low-poly mesas/cliffs sunk into the near
	# plain, per-shape variance + aerial-perspective tint (farther = more
	# sky-mixed), darker tops — value contrast against the horizon band.
	var rim_mat := StandardMaterial3D.new()
	rim_mat.vertex_color_use_as_albedo = true
	rim_mat.roughness = 1.0
	rim_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rng := RandomNumberGenerator.new()
	rng.seed = 31337
	for i in 8:
		var am := TAU * (float(i) + 0.5) / 8.0 + rng.randf_range(-0.06, 0.06)
		# The ground is a SQUARE (+/-100): hug its edge per-angle so the rim
		# never gets buried under the diagonal corners (first cut used a fixed
		# circular band and read as scattered grey boxes at the corners).
		var edge_r: float = 100.0 / max(abs(cos(am)), abs(sin(am)))
		var r := edge_r + rng.randf_range(8.0, 20.0)
		var c := Vector2(cos(am), sin(am)) * r
		var w := rng.randf_range(6.0, 15.0)
		var h := rng.randf_range(5.0, 16.0)
		var d := rng.randf_range(5.0, 12.0)
		var ap := clampf((r - edge_r) / 22.0, 0.06, 0.20)
		var side: Color = rim_side.lerp(rim_top, rng.randf() * 0.35) \
				.lerp(sky_horizon, ap * 0.5)
		var top := rim_top.lerp(sky_horizon, ap)
		var mi := MeshInstance3D.new()
		mi.name = "rim_%d" % i
		mi.mesh = Terrain.box_mesh(Vector3.ZERO, Vector3(w, h, d),
				am + PI * 0.5 + rng.randf_range(-0.2, 0.2), side, top, 0.22, i)
		mi.material_override = rim_mat
		mi.position = Vector3(c.x, -0.45 + h * 0.5 - 0.9, c.y)
		root.add_child(mi)
		# Stepped/chamfered crest (advisor: break the rectangular beam silhouette
		# so it reads as carved monolith/basalt cliff, not a debug box).
		var cap := MeshInstance3D.new()
		cap.name = "rimcap_%d" % i
		cap.mesh = Terrain.box_mesh(Vector3.ZERO,
				Vector3(w * 0.62, h * 0.24, d * 0.62),
				am + PI * 0.5 + rng.randf_range(-0.2, 0.2) + 0.12,
				top, rim_top.lightened(0.08), 0.2, i + 100)
		cap.material_override = rim_mat
		cap.position = Vector3(c.x,
				-0.45 + h * 0.5 - 0.9 + h * 0.5 + h * 0.12, c.y)
		root.add_child(cap)
	# Warden observation monoliths: 7 tall thin obelisks on the rim with a
	# faint emissive cap (opaque; the env glow blooms it) — Trial identity
	# readable from anywhere on the map.
	var mono_mat := StandardMaterial3D.new()
	mono_mat.vertex_color_use_as_albedo = true
	mono_mat.roughness = 1.0
	mono_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.05, 0.10, 0.10)
	cap_mat.emission_enabled = true
	cap_mat.emission = Color(0.35, 0.85, 0.80)
	cap_mat.emission_energy_multiplier = 1.6
	for i in 7:
		var am := TAU * float(i) / 7.0 + 0.35 + rng.randf_range(-0.10, 0.10)
		var edge_r: float = 100.0 / max(abs(cos(am)), abs(sin(am)))
		var r := edge_r + rng.randf_range(10.0, 16.0)
		var c := Vector2(cos(am), sin(am)) * r
		var h := rng.randf_range(13.0, 20.0)
		var w := rng.randf_range(1.4, 2.2)
		var node := Node3D.new()
		node.name = "monolith_%d" % i
		node.position = Vector3(c.x, -0.45 + h * 0.5 - 0.6, c.y)
		# Slight per-post tilt so the row never reads as uniform straight
		# posts (advisor round 6).
		node.rotation_degrees = Vector3(rng.randf_range(-3.0, 3.0), 0.0,
				rng.randf_range(-3.0, 3.0))
		root.add_child(node)
		var body := MeshInstance3D.new()
		body.name = "body"
		body.mesh = Terrain.box_mesh(Vector3.ZERO, Vector3(w, h, w),
				am + rng.randf(),
				mono_body.lerp(sky_horizon, 0.06),
				mono_top, 0.08, 100 + i)
		body.material_override = mono_mat
		node.add_child(body)
		var cap := MeshInstance3D.new()
		cap.name = "cap"
		var cm := BoxMesh.new()
		cm.size = Vector3(w * 0.55, 0.7, w * 0.55)
		cap.mesh = cm
		cap.material_override = cap_mat
		cap.position = Vector3(0, h * 0.5 + 0.35, 0)
		node.add_child(cap)

func _build_environment() -> void:
	# Sky + ambient come from the map theme. NO environmental fog at all
	# (user 12-25: "remove fog completely it's not a good effect").
	var env := Environment.new()
	_env = env
	var sky_mat := ProceduralSkyMaterial.new()
	var m_theme := _map_data()
	var sky_top: Color = m_theme.get("sky_top", Color(0.30, 0.44, 0.66))
	var sky_horizon: Color = m_theme.get("sky_horizon", Color(0.72, 0.78, 0.86))
	sky_mat.sky_top_color = sky_top
	sky_mat.sky_horizon_color = sky_horizon
	sky_mat.ground_bottom_color = sky_horizon * 0.8
	sky_mat.ground_horizon_color = sky_horizon
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = float(m_theme.get("ambient_energy", 0.45))
	# Graphical polish pass (12-28): default linear tonemapping read as flat/
	# washed "2005-era". Filmic + a mild ColorAdjustments grade (contrast +
	# saturation) gives the scene depth without shaders or transparency.
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC  # 4.8 enum name (ToneMapper)
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.06
	env.glow_enabled = true
	env.glow_intensity = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

func _build_snow() -> void:
	var snow := GPUParticles3D.new()
	_snow = snow
	snow.amount = 350
	snow.lifetime = 4.5
	snow.position = Vector3(0, 14, 0)
	snow.emitting = true
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(95, 1.0, 95)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 10.0
	pm.gravity = Vector3(0, -1.2, 0)
	pm.initial_velocity_min = 0.3
	pm.initial_velocity_max = 0.9
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	snow.process_material = pm
	var flake := SphereMesh.new()
	flake.radius = 0.045
	flake.height = 0.09
	flake.rings = 3
	flake.radial_segments = 5
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1, 1, 1, 0.85)
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flake.material = fmat
	snow.draw_pass_1 = flake
	add_child(snow)

func _build_fog() -> void:
	_fog_mat_black = StandardMaterial3D.new()
	_fog_mat_black.albedo_color = Color(0, 0, 0, 1.0)
	_fog_mat_black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fog_mat_dim = StandardMaterial3D.new()
	_fog_mat_dim.albedo_color = Color(0.02, 0.06, 0.02, 0.55)
	_fog_mat_dim.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fog_mat_dim.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fog_mat_black.cull_mode = BaseMaterial3D.CULL_DISABLED
	_fog_mat_dim.cull_mode = BaseMaterial3D.CULL_DISABLED
	for gz in FOG_GRID:
		for gx in FOG_GRID:
			var q := MeshInstance3D.new()
			# Terrain-conforming cell (12-31 report fix: "black and fragmented").
			# A FLAT quad at cell-centre height intersects curved terrain —
			# above ground on the downhill half (black patch), buried on the
			# uphill half (ground shards poking through) = jagged mosaic. Each
			# cell is now a subdivided mesh sampling terrain_height per vertex,
			# built in world space so it hugs the ground. The lift clears the
			# highest raised surface (road ribbons = road_lift_value) with a
			# 0.45 m margin: paths/river/discs must not float over the fog
			# (12-31 reports 1+2), and at wide-zoom camera distances (~80 m)
			# a thin margin z-bleeds through the sheet on the target GL driver.
			q.mesh = _fog_cell_mesh(gx, gz, road_lift_value() + 0.45)
			add_child(q)
			_fog_quads.append(q)
			_fog_state[gz * FOG_GRID + gx] = 0

func _fog_cell_mesh(gx: int, gz: int, lift: float) -> ArrayMesh:
	var x0 := -100.0 + gx * FOG_CELL
	var z0 := -100.0 + gz * FOG_CELL
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in range(FOG_SUB + 1):
		for i in range(FOG_SUB + 1):
			var vx := x0 + FOG_CELL * float(i) / FOG_SUB
			var vz := z0 + FOG_CELL * float(j) / FOG_SUB
			verts.append(Vector3(vx,
					terrain_height(Vector3(vx, 0.0, vz)) + lift, vz))
	for j in range(FOG_SUB):
		for i in range(FOG_SUB):
			var a := j * (FOG_SUB + 1) + i
			var b := a + 1
			var c := a + FOG_SUB + 1
			var d := c + 1
			# Up-facing winding (cross product +Y); cull is disabled anyway.
			idx.append_array([a, c, b, b, c, d])
	var st := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	# Empty packed arrays are invalid unless sized to the vertex count —
	# fill normals/UVs like terrain.gd (unshaded fog needs neither really).
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	norms.resize(verts.size())
	uvs.resize(verts.size())
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	st.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return st

func _fog_cell(x: float, z: float) -> int:
	var gx := clampi(int(floor((x + 100.0) / FOG_CELL)), 0, FOG_GRID - 1)
	var gz := clampi(int(floor((z + 100.0) / FOG_CELL)), 0, FOG_GRID - 1)
	return gz * FOG_GRID + gx

## Line-of-sight through the heightfield between two ground positions
## (y ignored — eyes resolve from terrain height). Ridges block, valleys
## hide, high ground sees over (Terrain.SIGHT_EYE_* above each ground).
func _sight_clear(from: Vector3, to: Vector3) -> bool:
	return not Terrain.sight_blocked(from.x, from.z,
			terrain_height(from) + Terrain.SIGHT_EYE_OBS,
			to.x, to.z, terrain_height(to) + Terrain.SIGHT_EYE_TGT,
			_terrain_seed, _terrain_amp, _terrain_bases)

func _mark_vision(pos: Vector3, radius: float, out: Dictionary) -> void:
	# The bbox must cover the elevation-bonus radius too (downhill cells are
	# seen up to VIS_BONUS cap farther); the per-cell check applies it exactly.
	var max_r := Terrain.vision_radius(radius, Terrain.VIS_BONUS_MAX_ADV)
	var gx0 := clampi(int(floor((pos.x - max_r + 100.0) / FOG_CELL)), 0, FOG_GRID - 1)
	var gx1 := clampi(int(floor((pos.x + max_r + 100.0) / FOG_CELL)), 0, FOG_GRID - 1)
	var gz0 := clampi(int(floor((pos.z - max_r + 100.0) / FOG_CELL)), 0, FOG_GRID - 1)
	var gz1 := clampi(int(floor((pos.z + max_r + 100.0) / FOG_CELL)), 0, FOG_GRID - 1)
	var obs_h: float = terrain_height(pos)
	for gz in range(gz0, gz1 + 1):
		for gx in range(gx0, gx1 + 1):
			var cx := -100.0 + (gx + 0.5) * FOG_CELL
			var cz := -100.0 + (gz + 0.5) * FOG_CELL
			var d := Vector2(cx - pos.x, cz - pos.z).length()
			if d > Terrain.vision_radius(radius,
					obs_h - terrain_height(Vector3(cx, 0.0, cz))):
				continue
			# Elevation-aware vision: the sight line from the observer's eye
			# to the cell must clear the heightfield.
			if not _sight_clear(pos, Vector3(cx, 0.0, cz)):
				continue
			out[gz * FOG_GRID + gx] = true

func _update_fog() -> void:
	if my_side == -1:
		return
	if not fog_enabled:
		# Fog of war off: the whole map is visible (testing / no-fog option).
		for q in _fog_quads:
			q.visible = false
		for id in units:
			units[id].visible = true
		for id in buildings:
			buildings[id].visible = true
		for p in _fog_props:
			if p != null and is_instance_valid(p):
				p.visible = true
		for root in _fog_roots:
			if root != null and is_instance_valid(root):
				for ch in root.get_children():
					ch.visible = true
		return
	var visible_cells := {}
	for id in units:
		var u: Node3D = units[id]
		if u.side != my_side or u.hp <= 0.0:
			continue
		_mark_vision(u.global_position, UNIT_VISION.get(u.unit_type, 6.0), visible_cells)
	for id in buildings:
		var b: Node3D = buildings[id]
		if b.side != my_side:
			continue
		_mark_vision(b.global_position, BUILDING_VISION.get(b.kind, 7.0), visible_cells)
	for cell in _fog_state.keys():
		var was: int = _fog_state[cell]
		var now := 2 if visible_cells.has(cell) else (1 if was >= 1 else 0)
		_fog_state[cell] = now
		var q: MeshInstance3D = _fog_quads[cell]
		q.visible = now != 2
		q.material_override = _fog_mat_black if now == 0 else _fog_mat_dim
	# Hide enemy entities outside current vision. Units additionally need a
	# clear line of sight from some friendly observer within effective range
	# (elevation-aware: ridges block, standing higher extends the radius);
	# buildings stay cell-based (large static structures).
	var observers: Array = []   # friendly observers: {p: Vector3 (y=ground), r: own vision radius}
	for id in units:
		var ou: Node3D = units[id]
		if ou.side == my_side and ou.hp > 0.0:
			var op := ou.global_position
			observers.append({"p": Vector3(op.x, terrain_height(op), op.z),
					"r": float(UNIT_VISION.get(ou.unit_type, 6.0))})
	for id in buildings:
		var ob: Node3D = buildings[id]
		if ob.side == my_side:
			var bp := ob.global_position
			observers.append({"p": Vector3(bp.x, terrain_height(bp), bp.z),
					"r": float(BUILDING_VISION.get(ob.kind, 7.0))})
	for id in units:
		var u: Node3D = units[id]
		if u.side == my_side:
			u.visible = true
			continue
		u.visible = _fog_state.get(_fog_cell(u.global_position.x, u.global_position.z), 0) == 2
		if u.visible and u.hp > 0.0:
			var upos := u.global_position
			var ugh: float = terrain_height(upos)
			var seen := false
			for o in observers:
				var op: Vector3 = o["p"]
				var adv: float = op.y - ugh
				if Vector2(op.x - upos.x, op.z - upos.z).length() > Terrain.vision_radius(float(o["r"]), adv):
					continue
				if _sight_clear(op, upos):
					seen = true
					break
			u.visible = seen
	for id in buildings:
		var b: Node3D = buildings[id]
		if b.side == my_side:
			b.visible = true
		else:
			b.visible = _fog_state.get(_fog_cell(b.global_position.x, b.global_position.z), 0) == 2
	# Fog covers the world: standing props outside current vision hide
	# (12-31 report 2: trees/river/paths floated over the fog sheet — the
	# sheet now lifts above the ribbons AND props hide by cell).
	for p in _fog_props:
		if p != null and is_instance_valid(p):
			p.visible = _fog_state.get(
					_fog_cell(p.global_position.x, p.global_position.z), 0) == 2
	for root in _fog_roots:
		if root != null and is_instance_valid(root):
			for ch in root.get_children():
				ch.visible = _fog_state.get(
						_fog_cell(ch.global_position.x, ch.global_position.z),
						0) == 2

func _build_camera() -> void:
	camera_rig = Node3D.new()
	add_child(camera_rig)
	camera = Camera3D.new()
	camera_rig.add_child(camera)
	camera.position = Vector3(0, cam_zoom, cam_zoom * 0.7)
	camera.rotation = Vector3(deg_to_rad(-50), 0, 0)
	camera_rig.position = cam_target
	_cam_base = camera_rig.position

func _ground_point(screen_pos: Vector2) -> Vector3:
	var from := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	if abs(dir.y) < 0.001:
		return cam_target
	# Ray vs heightfield: start from the y=0 plane, then refine against the
	# terrain so orders land on the visible surface on slopes.
	var t := -from.y / dir.y
	var p := from + dir * t
	for i in 3:
		var dy: float = p.y - Terrain.height_at(p.x, p.z,
				_terrain_seed, _terrain_amp, _terrain_bases)
		t -= dy / dir.y
		p = from + dir * t
	return p

# ---------- input ----------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F11:
		_toggle_visuals_menu()
		return
	# T toggles the playtest report panel (user idea 12-30). While the panel's
	# LineEdit has focus the GUI consumes typed keys, so T only fires from the
	# game side; ESC (handled in _handle_key) closes the panel.
	if event is InputEventKey and event.pressed \
			and event.keycode == KEY_T and _report != null:
		_set_report_open(not _report.open)
		get_viewport().set_input_as_handled()
		return
	# F12: self-capture the game framebuffer (a verification channel for
	# headless/remote setups where no screen capture is available).
	if event is InputEventKey and event.pressed and event.keycode == KEY_F12:
		var img := get_viewport().get_texture().get_image()
		img.save_png("user://shot.png")
		print("SHOT_SAVED ", OS.get_user_data_dir() + "/shot.png")
	if event is InputEventMouseMotion and camera != null:
		_mouse_seen = true
		_last_mouse_ground = _ground_point(event.position)
	if placement_kind != "":
		if event is InputEventMouseMotion:
			_update_ghost(event.position)
			return
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				_confirm_placement()
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				_cancel_placement()
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and event.pressed \
				and event.keycode == KEY_ESCAPE:
			_cancel_placement()
			get_viewport().set_input_as_handled()
			return
	# Point-target spells arm a pending cast: the next left click on the
	# ground chooses the target (user 12-26: clicking a magic button used to
	# fire the spell at the button's screen position). ESC/right cancels.
	# Placed AFTER the placement-mode block so building placement keeps the
	# click; hotkeys are 1-4 (classic RTS hero-slot convention) because W collides
	# with the WASD camera pan (gate find, 12-26).
	if not _pending_point_cast.is_empty():
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				_resolve_pending_cast(_ground_point(event.position))
				get_viewport().set_input_as_handled()
				return
			if event.button_index == MOUSE_BUTTON_RIGHT:
				_pending_point_cast = {}
				get_viewport().set_input_as_handled()
				return
		if event is InputEventKey and event.pressed \
				and event.keycode == KEY_ESCAPE:
			_pending_point_cast = {}
			return
	# Ability hotkeys 1/2/3/4 (user 12-26: keyboard shortcuts for actions).
	# Modifier guard: Ctrl+1-9 is control-group assign/recall.
	if event is InputEventKey and event.pressed:
		var hk := [KEY_1, KEY_2, KEY_3, KEY_4]
		for i in 4:
			if event.keycode == hk[i] \
					and not event.ctrl_pressed and not event.alt_pressed \
					and not event.shift_pressed and not event.meta_pressed:
				_hotkey_cast(i)
				return
	if event is InputEventKey and event.pressed:
		_handle_key(event)
		return
	if event is InputEventMouseMotion:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_update_drag(event.position)
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: cam_zoom = max(8.0, cam_zoom - 3.0)
			MOUSE_BUTTON_WHEEL_DOWN: cam_zoom = min(50.0, cam_zoom + 3.0)
			MOUSE_BUTTON_LEFT:
				if event.double_click:
					_dragging = false
					_drag_rect.visible = false
					_double_click_select(event.position)
				else:
					_drag_start = event.position
					_dragging = false
			MOUSE_BUTTON_RIGHT:
				_right_click_order(event.position)
		camera.position = Vector3(0, cam_zoom, cam_zoom * 0.7)
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _dragging:
			_box_select(_drag_start, event.position)
		else:
			_click_select(event.position)
		_dragging = false
		_drag_rect.visible = false

func _handle_key(event: InputEventKey) -> void:
	var digit := _digit_of(event)
	if digit >= 0:
		if event.ctrl_pressed:
			_assign_group(digit)
		elif event.shift_pressed:
			_add_to_group(digit)
		else:
			_recall_group(digit)
		return
	if _report != null and _report.open and event.keycode == KEY_ESCAPE:
		_set_report_open(false)
		return
	if event.keycode == KEY_ESCAPE:
		# Classic behavior first: ESC cancels attack-move / clears selection.
		# With nothing selected (solo only), it opens the pause menu.
		if not _attack_move_mode and selected.is_empty() \
				and selected_building == null and solo:
			toggle_pause()
			return
		_attack_move_mode = false
		_clear_selection()
	if event.keycode == KEY_C:
		follow_selected = not follow_selected
		return
	if event.keycode == KEY_X and not selected.is_empty():
		_attack_move_mode = not _attack_move_mode
	if event.keycode == KEY_F:
		fog_enabled = not fog_enabled
		_update_fog()

func toggle_attack_move() -> void:
	if not selected.is_empty():
		_attack_move_mode = not _attack_move_mode

func _digit_of(event: InputEventKey) -> int:
	if event.keycode >= KEY_1 and event.keycode <= KEY_9:
		return event.keycode - KEY_1 + 1
	if event.keycode >= KEY_KP_1 and event.keycode <= KEY_KP_9:
		return event.keycode - KEY_KP_1 + 1
	return -1

func _update_drag(pos: Vector2) -> void:
	if not _dragging:
		if _drag_start.distance_to(pos) <= 6.0:
			return
		_dragging = true
	var r := Rect2(_drag_start, Vector2.ZERO).expand(pos)
	_drag_rect.position = r.position
	_drag_rect.size = r.size
	_drag_rect.visible = true

func _mp_active() -> bool:
	# True while the ENet connection is live — is_server()/rpc on a dead
	# peer spams "multiplayer instance isn't active" every frame.
	var mp := multiplayer.multiplayer_peer
	return mp != null \
		and mp.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

# ---------- hit-stop (combat impact pass, backlog 12-27 evening #1) ----------
# Per-unit freeze on impact: the units a hit touches stop for a few frames so
# the blow has weight; the rest of the world keeps simulating (lane creeps,
# AI timers and netcode pacing stay honest). Decay runs on real delta in
# _process — shake/flashes must NOT freeze with the sim.
const HITSTOP_LIGHT := 0.06   # ~3-4 frames at 60 fps
const HITSTOP_HEAVY := 0.15   # ~8-10 frames; past ~10 it reads as stutter
var _hitstop := {}            # unit instance_id -> seconds remaining

func request_hitstop(units: Array, dur := HITSTOP_LIGHT) -> void:
	var d := clampf(dur, 0.0, HITSTOP_HEAVY)
	for u_raw in units:
		if u_raw is Node3D:
			var u: Node3D = u_raw
			if u.hp > 0.0:
				var key := int(u.get_instance_id())
				_hitstop[key] = maxf(float(_hitstop.get(key, 0.0)), d)

func unit_frozen(u: Node3D) -> bool:
	return _hitstop.has(int(u.get_instance_id()))

# ---------- minimap specimen pings (backlog 12-27 evening #5) ----------
# A fading Warden-mark on every player's minimap: right-click the minimap to
# mark a spot; LAN clients ask the host, who relays with the sender's side.
var minimap_pings: Array = []   # [{"pos": Vector3, "side": int, "t": float}]
const PING_LIFE := 3.0

func add_minimap_ping(pos: Vector3, side: int) -> void:
	minimap_pings.append({"pos": pos, "side": side, "t": PING_LIFE})
	while minimap_pings.size() > 12:
		minimap_pings.remove_at(0)

func request_minimap_ping(pos: Vector3) -> void:
	if solo or not _mp_active():
		add_minimap_ping(pos, my_side)
		Sound.play("ping", -4.0, 1.0, 0.2)
		return
	if multiplayer.is_server():
		# Host: add locally once, then broadcast — clients hear the sting too.
		add_minimap_ping(pos, my_side)
		Sound.play("ping", -4.0, 1.0, 0.2)
		net_ping.rpc(pos, my_side)
	else:
		# Client: ask the host; its relay comes back through net_ping (no
		# local pre-add — that double-added the sender's own ping).
		net_ping_request.rpc_id(1, pos)

@rpc("any_peer", "unreliable_ordered")
func net_ping_request(pos: Vector3) -> void:
	# Client pings reach the host first; the host relays with the sender's side.
	if not multiplayer.is_server():
		return
	var sender := _sender_side()
	if sender < 0:
		return
	add_minimap_ping(pos, sender)
	Sound.play("ping", -4.0, 1.0, 0.2)
	net_ping.rpc(pos, sender)

@rpc("authority", "unreliable_ordered")
func net_ping(pos: Vector3, side: int) -> void:
	add_minimap_ping(pos, side)
	Sound.play("ping", -4.0, 1.0, 0.2)

func _process(delta: float) -> void:
	if _paused:
		return
	_match_seconds += delta
	_tel_acc += delta
	if _tel_acc >= 0.2:
		_tel_acc = 0.0
		_tel_sample()
	# River shimmer (advisor #7, safe subset): a slow opaque albedo pulse on the
	# current ribbon — no shader/transparency (target-GL traps). Depth darkening
	# (deep body vs shallow current) already reads; this adds gentle motion.
	_river_t += delta
	if _river_current_mat != null:
		var s := 1.0 + sin(_river_t * 1.7) * 0.06
		_river_current_mat.albedo_color = Color(s, s * 1.03, s * 1.06)
	for hid in _hitstop.keys():
		var ht: float = float(_hitstop[hid]) - delta
		if ht <= 0.0:
			_hitstop.erase(hid)
		else:
			_hitstop[hid] = ht
	for i in range(minimap_pings.size() - 1, -1, -1):
		var pg: Dictionary = minimap_pings[i]
		pg["t"] = float(pg["t"]) - delta
		if float(pg["t"]) <= 0.0:
			minimap_pings.remove_at(i)
	# Lane roads + road-following decor settle once sides are known (M1).
	var road_key := "%d" % spawned_sides.size()
	if spawned_sides.size() >= 2 and _roads_key != road_key:
		_roads_key = road_key
		_rebuild_lane_decor()
	_update_unit_bars()
	_pulse_braziers(delta)
	_bird_chirp(delta)
	var move := Vector3.ZERO
	# WASD is polled, not event-driven: gate it while the report panel is open
	# so typing a message doesn't pan the camera.
	if _report == null or not _report.open:
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): move.z -= 1
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): move.z += 1
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): move.x -= 1
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): move.x += 1
	if move != Vector3.ZERO:
		cam_target += move * cam_pan_speed * delta
	if _mouse_seen:
		_edge_pan(get_viewport().get_mouse_position(),
				get_viewport().get_visible_rect().size, delta)
	if follow_selected:
		_follow_selected(delta)
	cam_target.x = clamp(cam_target.x, -78, 78)
	cam_target.z = clamp(cam_target.z, -78, 78)
	# Frame-rate-independent smoothing, responsive for pan (no look-ahead:
	# the lead + deadzone read as sluggish/bouncy WASD, user playtest 12-29).
	var k := 1.0 - exp(-CAM_LERP_RATE * delta)
	_cam_base = _cam_base.lerp(cam_target, k)
	camera_rig.position = _cam_base + Fx.camera_offset()

	if _mp_active() and not solo and multiplayer.is_server():
		_replicate_timer += delta
		if _replicate_timer >= REPLICATE_INTERVAL:
			_replicate_timer = 0.0
			_replicate_transforms.rpc(_pack_transforms())
			_replicate_economy.rpc(_pack_economy())

	if solo:
		_ai_timer += delta
		if _ai_timer >= 2.5 and ai_sides.size() == 1:
			_ai_timer = 0.0
			_wander_enemies()
		_ai_tick_timer += delta
		if _ai_tick_timer >= 2.5:
			_ai_tick_timer = 0.0
			for s in ai_sides:
				_ai_tick_for(int(s))
	elif _mp_active() and multiplayer.is_server() and not _lan_ai_sides.is_empty():
		# Dropped LAN players keep fighting under AI control.
		_ai_tick_timer += delta
		if _ai_tick_timer >= 2.5:
			_ai_tick_timer = 0.0
			for s in _lan_ai_sides:
				_ai_tick_for(int(s))

	if solo or (_mp_active() and multiplayer.is_server()):
		_tick_hero_respawns(delta)
		_tick_construction(delta)

	_fog_timer += delta
	if _fog_timer >= 0.25:
		_fog_timer = 0.0
		_update_fog()
		_update_items()

	# Auto-acquire: idle units attack nearby enemies (host/solo simulates).
	if solo or (_mp_active() and multiplayer.is_server()):
		_acquire_timer += delta
		if _acquire_timer >= 0.4:
			_acquire_timer = 0.0
			_acquire_targets()

	# Hero Arena: lane-creep waves + passive gold trickle (sim side).
	if game_mode == "hero_arena" and (solo or (_mp_active() and multiplayer.is_server())):
		_lane_creep_timer += delta
		if _lane_creep_timer >= LANE_CREEP_INTERVAL:
			_lane_creep_timer = 0.0
			_spawn_lane_wave()
		_trickle_timer += delta
		if _trickle_timer >= TRICKLE_INTERVAL:
			_trickle_timer = 0.0
			for side in economy:
				economy[side].gold += TRICKLE_GOLD

	_update_hp_bars()
	_update_building_hp_bars()

# Mouse edge-pan (RTS standard): cursor near a screen border drifts the
# camera that way. Gated on _mouse_seen so headless runs never drift.
func _edge_pan(mouse_pos: Vector2, vp_size: Vector2, delta: float) -> void:
	var edge := 28.0
	if mouse_pos.x <= edge:
		cam_target.x -= cam_pan_speed * delta
	elif mouse_pos.x >= vp_size.x - edge:
		cam_target.x += cam_pan_speed * delta
	if mouse_pos.y <= edge:
		cam_target.z -= cam_pan_speed * delta
	elif mouse_pos.y >= vp_size.y - edge:
		cam_target.z += cam_pan_speed * delta

# Soft camera follow: while enabled (C), drift toward the selection
# centroid at a capped speed so the view never snaps.
func _follow_selected(delta: float) -> void:
	if selected.is_empty():
		return
	var c := Vector3.ZERO
	var n := 0
	for id in selected:
		var u: Node3D = units.get(int(id))
		if u != null and u.hp > 0.0:
			c += u.global_position
			n += 1
	if n == 0:
		return
	c /= float(n)
	c.y = 0
	var to := c - cam_target
	# Deadzone: don't chase sub-deadzone jitter (feels calm when idling).
	if to.length() < CAM_DEADZONE:
		return
	var max_step := 12.0 * delta
	if to.length_squared() > max_step * max_step:
		to = to.normalized() * max_step
	cam_target += to


# ---------- navigation (A* over a coarse grid) ----------
# Units path around static obstacles (buildings, trees/mines, border ring)
# instead of beelining. Coarse grid + linear-min A* (3600 cells is trivial);
# if no path is found the caller falls back to a straight line so a unit is
# never stuck. The grid is rebuilt lazily when marked dirty.
const NAV_CELL := 3.0
const NAV_HALF := 88.0
var _nav_dirty := true
var _nav_n := 0
var _nav_blocked := PackedByteArray()

func _mark_nav_dirty() -> void:
	_nav_dirty = true

func _nav_cell(x: float, z: float) -> Vector2i:
	var n := _nav_n
	return Vector2i(clampi(int((x + NAV_HALF) / NAV_CELL), 0, n - 1),
			clampi(int((z + NAV_HALF) / NAV_CELL), 0, n - 1))

func _nav_center(cx: int, cz: int) -> Vector3:
	return Vector3(-NAV_HALF + (float(cx) + 0.5) * NAV_CELL, 0.0,
			-NAV_HALF + (float(cz) + 0.5) * NAV_CELL)

func _build_nav_grid() -> void:
	_nav_n = int((NAV_HALF * 2.0) / NAV_CELL) + 1
	var n := _nav_n
	var g := PackedByteArray()
	g.resize(n * n)
	for cz in n:
		for cx in n:
			var c := _nav_center(cx, cz)
			if Vector2(c.x, c.z).length() > NAV_HALF:
				g[cz * n + cx] = 1
	for bid in buildings:
		var b: Node3D = buildings[bid]
		if b == null or not is_instance_valid(b) or b.hp <= 0.0:
			continue
		var s: Vector3 = b.nav_footprint()
		var half := Vector2(s.x, s.z) * 0.5 + Vector2(0.8, 0.8)
		var bp := Vector2(b.global_position.x, b.global_position.z)
		var lo := _nav_cell(bp.x - half.x, bp.y - half.y)
		var hi := _nav_cell(bp.x + half.x, bp.y + half.y)
		for cz in range(lo.y, hi.y + 1):
			for cx in range(lo.x, hi.x + 1):
				g[cz * n + cx] = 1
	for rid in resources:
		var r: Node3D = resources[rid]
		if r == null or not is_instance_valid(r):
			continue
		var rad := 1.6 if str(r.get_meta("kind", "tree")) == "tree" else 2.2
		var rp := Vector2(r.global_position.x, r.global_position.z)
		var lo := _nav_cell(rp.x - rad, rp.y - rad)
		var hi := _nav_cell(rp.x + rad, rp.y + rad)
		for cz in range(lo.y, hi.y + 1):
			for cx in range(lo.x, hi.x + 1):
				g[cz * n + cx] = 1
	_nav_blocked = g
	_nav_dirty = false

func _nav_free(cell: Vector2i) -> Vector2i:
	var n := _nav_n
	if cell.x < 0 or cell.y < 0 or cell.x >= n or cell.y >= n:
		return Vector2i(-1, -1)
	if _nav_blocked[cell.y * n + cell.x] == 0:
		return cell
	# Spiral outward for the nearest free cell.
	for rad in range(1, 8):
		for dy in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if max(abs(dx), abs(dy)) != rad:
					continue
				var c := Vector2i(cell.x + dx, cell.y + dy)
				if c.x >= 0 and c.y >= 0 and c.x < n and c.y < n \
						and _nav_blocked[c.y * n + c.x] == 0:
					return c
	return Vector2i(-1, -1)

func nav_path(from: Vector3, to: Vector3) -> Array:
	if _nav_dirty:
		_build_nav_grid()
	var n := _nav_n
	var s := _nav_free(_nav_cell(from.x, from.z))
	var t := _nav_free(_nav_cell(to.x, to.z))
	if s == Vector2i(-1, -1) or t == Vector2i(-1, -1):
		return []
	if s == t:
		return [ _nav_center(t.x, t.y) ]
	# 8-dir BFS with a visited set: correct connectivity without cost/heuristic
	# pitfalls (the grid is small; a linear queue is plenty).
	var came := {}
	var seen := {}
	var q: Array = [s]
	seen[s.y * n + s.x] = true
	var found := false
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		if c == t:
			found = true
			break
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var nx := c.x + dx
				var ny := c.y + dy
				if nx < 0 or ny < 0 or nx >= n or ny >= n:
					continue
				var ni := ny * n + nx
				if _nav_blocked[ni] != 0 or seen.has(ni):
					continue
				if dx != 0 and dy != 0:
					if _nav_blocked[c.y * n + nx] != 0 \
							or _nav_blocked[ny * n + c.x] != 0:
						continue
				seen[ni] = true
				came[ni] = c.y * n + c.x
				q.append(Vector2i(nx, ny))
	if not found:
		return []
	var path: Array = []
	var curi := t.y * n + t.x
	var guard := 0
	while curi != s.y * n + s.x and guard < 5000:
		guard += 1
		var c: Vector2i = _cell_of(curi, n)
		path.append(_nav_center(c.x, c.y))
		curi = came[curi]
	path.reverse()
	return path

func _cell_of(idx: int, n: int) -> Vector2i:
	return Vector2i(idx % n, int(idx / n))

# ---------- ground items ----------

func _spawn_item(pos: Vector3, i_name: String, effects: Dictionary) -> void:
	var it := Node3D.new()
	it.set_script(load("res://scripts/item.gd"))
	it.position = pos
	it.position.y = terrain_height(pos)
	add_child(it)
	it.setup(i_name, effects)
	_items.append(it)

@rpc("authority", "reliable")
func net_spawn_item(pos: Vector3, i_name: String, effects: Dictionary) -> void:
	_spawn_item(pos, i_name, effects)

# World SFX: play locally and broadcast to clients so LAN players hear the
# fight (sim events live on the host; clients would otherwise be silent).
func world_sfx(sfx: String, pos: Vector3, vol_db := 0.0, pitch := 1.0, throttle := 0.0) -> void:
	# Distance-based volume: how close the fight is to THIS machine's camera.
	var d: float = cam_target.distance_to(pos)
	var gain := clampf(1.0 - d / 70.0, 0.0, 1.0)
	if gain > 0.03:
		Sound.play(sfx, vol_db + linear_to_db(maxf(gain, 0.05)), pitch, throttle)
	if _mp_active() and not solo and multiplayer.is_server():
		net_sfx.rpc(sfx, pos, vol_db, pitch)

@rpc("authority", "unreliable_ordered")
func net_sfx(sfx: String, pos: Vector3, vol_db: float, pitch: float) -> void:
	# Attenuate by distance to this machine's camera for a fair local mix.
	var d: float = cam_target.distance_to(pos)
	var atten := clampf(1.0 - d / 70.0, 0.0, 1.0)
	if atten < 0.03:
		return
	Sound.play(sfx, vol_db + linear_to_db(maxf(atten, 0.05)), pitch)

func _apply_item(hero: Node3D, it: Node3D) -> void:
	_apply_item_effects(hero, it.item_name, it.effects)

# Applies an item's stat effects to a hero (shared by camp drops + shop buys).
func _apply_item_effects(hero: Node3D, item_name: String, effects: Dictionary) -> void:
	hero.inventory.append(item_name)
	for key in effects:
		match key:
			"damage": hero.attack_damage += effects[key]
			"armor": hero.armor += effects[key]
			"max_hp":
				hero.max_hp += effects[key]
				hero.hp += effects[key]
			"speed": hero._speed += effects[key]

# ---------- Item shop (Hero Arena) ----------
func get_shop_items() -> Array:
	return SHOP_ITEMS

func _hero_for_side(side: int) -> Node3D:
	for id in units:
		var u: Node3D = units[id]
		if u.unit_type == "hero" and u.side == side and u.hp > 0.0:
			return u
	return null

# Buys a shop item for the given side's hero. Returns true if purchased.
func buy_item(side: int, index: int) -> bool:
	if index < 0 or index >= SHOP_ITEMS.size():
		return false
	var hero: Node3D = _hero_for_side(side)
	if hero == null:
		return false
	var def: Dictionary = SHOP_ITEMS[index]
	var cost: int = int(def.get("cost", 0))
	if int(economy[side]["gold"]) < cost:
		Sound.play("error")
		return false
	economy[side]["gold"] = int(economy[side]["gold"]) - cost
	var effects: Dictionary = def.get("effects", {})
	_apply_item_effects(hero, str(def.get("name", "Item")), effects)
	Sound.play("buy")
	_tut_advance()
	return true

func request_buy_item(index: int) -> void:
	if my_side == -1:
		return
	if solo or multiplayer.is_server():
		buy_item(my_side, index)
	else:
		rpc_id(1, "cmd_buy_item", my_side, index)

@rpc("any_peer", "reliable")
func cmd_buy_item(side: int, index: int) -> void:
	if not multiplayer.is_server():
		return
	if _sender_side() != side:
		return
	if buy_item(side, index):
		var def: Dictionary = SHOP_ITEMS[index]
		net_apply_item.rpc(side, str(def.get("name", "Item")), def.get("effects", {}))

@rpc("authority", "reliable")
func net_apply_item(side: int, item_name: String, effects: Dictionary) -> void:
	# Mirror a purchase's stat effects onto every machine's copy of the hero.
	var hero: Node3D = _hero_for_side(side)
	if hero != null:
		_apply_item_effects(hero, item_name, effects)
	Sound.play("buy")

func _update_items() -> void:
	for it in _items.duplicate():
		if not is_instance_valid(it):
			_items.erase(it)
			continue
		if not (solo or multiplayer.is_server()):
			continue  # clients only mirror pickups via net_item_taken
		# Nearest hero within 2.5 m picks the item up.
		var best: Node3D = null
		var best_d := 6.25
		for id in units:
			var u: Node3D = units[id]
			if u.unit_type != "hero" or u.hp <= 0.0:
				continue
			var d: float = u.global_position.distance_squared_to(it.global_position)
			if d < best_d:
				best_d = d
				best = u
		if best != null:
			var taken_pos: Vector3 = it.global_position
			var i_name: String = it.item_name
			var i_effects: Dictionary = it.effects
			_apply_item(best, it)
			_items.erase(it)
			it.queue_free()
			if not solo:
				net_item_taken.rpc(taken_pos)
				net_apply_item.rpc(best.side, i_name, i_effects)

@rpc("authority", "reliable")
func net_item_taken(pos: Vector3) -> void:
	for it in _items.duplicate():
		if is_instance_valid(it) and it.global_position.distance_to(pos) < 2.5:
			_items.erase(it)
			it.queue_free()
			return

func _acquire_targets() -> void:
	for id in units:
		var u: Node3D = units[id]
		if u.combat_target != null:
			continue
		if u.state != u.State.IDLE and u.state != u.State.ATTACK_MOVE:
			continue
		# Creeps only engage inside their leash.
		if u.unit_type == "creep" \
				and u.global_position.distance_squared_to(u.leash_center) > u.leash_radius * u.leash_radius:
			continue
		var best: Node3D = null
		var best_d: float = u.aggro_range * u.aggro_range
		for oid in units:
			var e: Node3D = units[oid]
			if e.side == u.side or e.hp <= 0.0 or not e.visible:
				continue
			var d: float = u.global_position.distance_squared_to(e.global_position)
			if d < best_d:
				best_d = d
				best = e
		# Building siege: creeps always (lane pushes); attack-move units also
		# engage structures in range (12-31 report: "enemy soldiers don't ever
		# attack buildings" — AI waves marched to the enemy base and never
		# razed it). Classic-RTS stance semantics: attack-move engages
		# everything, the idle/defend stance does not.
		if u.unit_type == "creep" or u.state == u.State.ATTACK_MOVE:
			for bid in buildings:
				var b: Node3D = buildings[bid]
				if b.side == u.side or b.hp <= 0.0 or not b.visible:
					continue
				var bd: float = u.global_position.distance_squared_to(b.global_position)
				if bd < best_d:
					best_d = bd
					best = b
		if best != null:
			u.set_attack_target(best)

func _make_hp_bar() -> Dictionary:
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	bg.size = Vector2(42, 6)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_layer.add_child(bg)
	var fg := ColorRect.new()
	fg.size = Vector2(40, 4)
	fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_layer.add_child(fg)
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	lbl.add_theme_constant_override("outline_size", 3)
	_hp_layer.add_child(lbl)
	return {"bg": bg, "fg": fg, "label": lbl}

func _update_hp_bars() -> void:
	var vp := get_viewport().get_visible_rect().size
	for id in units:
		var u: Node3D = units[id]
		var bars: Dictionary = _hp_bars.get(id, {})
		var ratio: float = u.hp_ratio()
		var sp := _to_screen(u.global_position + Vector3(0, 2.2, 0))
		var on_screen := sp.x >= -60 and sp.x <= vp.x + 60 and sp.y >= -60 and sp.y <= vp.y + 60
		# Dota-style status labels + numeric HP (P4 HUD fidelity).
		var status := ""
		if u.speed_mod < 0.999:
			status = " SLOWED"
		elif u.shield > 0.0:
			status = " SHIELDED"
		var show: bool = on_screen and (ratio < 0.999 or id in selected \
				or status != "")
		if not show:
			if not bars.is_empty():
				bars["bg"].visible = false
				bars["fg"].visible = false
				bars["label"].visible = false
			continue
		if bars.is_empty():
			bars = _make_hp_bar()
			_hp_bars[id] = bars
		bars["bg"].visible = true
		bars["fg"].visible = true
		bars["bg"].position = sp - Vector2(21, 3)
		bars["fg"].position = sp - Vector2(20, 2)
		bars["fg"].size = Vector2(40 * clampf(ratio, 0.0, 1.0), 4)
		bars["fg"].color = Color(0.2, 0.9, 0.2) if ratio > 0.5 else (
			Color(0.95, 0.8, 0.1) if ratio > 0.25 else Color(0.9, 0.2, 0.2))
		bars["label"].visible = true
		var txt := status
		if u.unit_type == "hero" or id in selected:
			txt = "%d/%d%s" % [int(u.hp), int(u.max_hp), status]
		bars["label"].text = txt
		bars["label"].position = sp - Vector2(34, 14)
		bars["label"].modulate = Color(0.95, 0.75, 0.3) if status != "" \
				else Color.WHITE

func _update_building_hp_bars() -> void:
	var vp := get_viewport().get_visible_rect().size
	for bid in buildings:
		var b: Node3D = buildings[bid]
		var bars: Dictionary = _bhp_bars.get(bid, {})
		var ratio: float = b.hp / b.max_hp if b.max_hp > 0.0 else 0.0
		var kind: String = b.kind
		var sp := _to_screen(b.global_position + Vector3(0, Visuals.building_height(kind) + 0.8, 0))
		var on_screen := sp.x >= -60 and sp.x <= vp.x + 60 and sp.y >= -60 and sp.y <= vp.y + 60
		var is_sel: bool = selected_building != null and selected_building.building_id == bid
		var show: bool = on_screen and b.visible and (ratio < 0.999 or is_sel)
		if not show:
			if not bars.is_empty():
				bars["bg"].visible = false
				bars["fg"].visible = false
			continue
		if bars.is_empty():
			bars = _make_hp_bar()
			_bhp_bars[bid] = bars
		bars["bg"].visible = true
		bars["fg"].visible = true
		bars["bg"].position = sp - Vector2(21, 3)
		bars["fg"].position = sp - Vector2(20, 2)
		bars["fg"].size = Vector2(40 * clampf(ratio, 0.0, 1.0), 4)
		bars["fg"].color = Color(0.2, 0.9, 0.2) if ratio > 0.5 else (
			Color(0.95, 0.8, 0.1) if ratio > 0.25 else Color(0.9, 0.2, 0.2))

func _physics_process(_delta: float) -> void:
	# Simple unit separation: units push apart so they don't stack.
	if not (solo or multiplayer.is_server()):
		return
	var ids := units.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: Node3D = units[ids[i]]
			var b: Node3D = units[ids[j]]
			var dv := a.global_position - b.global_position
			dv.y = 0
			var dist := dv.length()
			if dist > 0.001 and dist < 1.0:
				var push := dv.normalized() * (1.0 - dist) * 0.5
				a.global_position += push
				b.global_position -= push

func _wander_enemies() -> void:
	for id in units:
		var u: Node3D = units[id]
		if u.side == my_side or u.unit_type != "soldier":
			continue
		var offset := Vector3(randf_range(-8, 8), 0, randf_range(-8, 8))
		var t := u.global_position + offset
		t.x = clamp(t.x, -90, 90)
		t.z = clamp(t.z, -90, 90)
		u.set_move_target(t)

# ---------- enemy AI (solo mode, side 1) ----------

func _ai_tick_for(side: int) -> void:
	if not economy.has(side) or not spawned_sides.has(side):
		return
	# Per-side wave timer: the shared counter advanced twice per tick cycle,
	# so side 0 fired the scheduled push and reset it before side 1's check
	# ran in the same tick — side 1 skipped every wave_time push (P6 probe,
	# 12-27: hard 0/9 units).
	var wt: float = float(_ai_wave_timers.get(side, 0.0)) + 2.5
	var e: Dictionary = economy[side]
	var diff: Dictionary = AI_DIFFICULTY.get(ai_difficulty, AI_DIFFICULTY["normal"])
	var reserve: float = float(diff.get("reserve", 100.0))
	if float(diff.get("trickle", 0.0)) > 0.0:
		e.gold += int(diff.get("trickle", 0.0))

	# Survey our stuff.
	var workers := 0
	var soldiers := 0
	var has_hero := false
	var farms := 0
	var has_barracks := false
	var has_altar := false
	var has_blacksmith := false
	var townhall: Node3D = null
	var idle_workers: Array = []
	var miners := 0
	var mine: Node3D = null
	var own_base := _base_pos(side)
	for rid in resources:
		var r: Node3D = resources[rid]
		# Own mine only: the dict order put side 0's mine first, so side 1's
		# workers were ordered across the map (P6 asymmetry, 12-27 probe).
		if r.resource_type == "gold" and mine == null \
				and r.global_position.distance_to(own_base) < 20.0:
			mine = r
	for id in units:
		var u: Node3D = units[id]
		if u.side != side:
			continue
		if u.unit_type == "worker":
			workers += 1
			if u.resource == mine and mine != null:
				miners += 1
			if u.state == u.State.IDLE and u.resource == null:
				idle_workers.append(u)
		elif u.unit_type == "soldier":
			soldiers += 1
		else:
			has_hero = true
	for id in buildings:
		var b: Node3D = buildings[id]
		if b.side != side:
			continue
		match b.kind:
			"farm": farms += 1
			"barracks": has_barracks = true
			"altar": has_altar = true
			"blacksmith": has_blacksmith = true
			"townhall": townhall = b

	# 1) Put idle workers to work: 3 on gold, the rest on the nearest tree.
	for u in idle_workers:
		var target: Node3D = null
		if mine != null and miners < 3:
			target = mine
			miners += 1
		else:
			var best_d := 1e18
			for rid in resources:
				var r: Node3D = resources[rid]
				if r.resource_type != "lumber":
					continue
				var d: float = u.global_position.distance_squared_to(r.global_position)
				if d < best_d:
					best_d = d
					target = r
		if target != null and townhall != null:
			u.set_gather_order(target, townhall)

	# 2) Build order (one structure per tick, keep a gold reserve).
	var base := _base_pos(side)
	if farms == 0 and food_used(side) >= food_cap(side) - 2 and e.gold >= COST_FARM:
		_ai_place(side, "farm", base + Vector3(-8, 0, -10))
	elif not has_barracks and e.gold >= COST_BARRACKS + 100:
		_ai_place(side, "barracks", base + Vector3(8, 0, -10))
	elif not has_altar and has_barracks and e.gold >= COST_ALTAR + 100:
		_ai_place(side, "altar", base + Vector3(0, 0, -14))
	elif not has_blacksmith and has_altar and e.gold >= COST_BLACKSMITH + 150:
		_ai_place(side, "blacksmith", base + Vector3(-6, 0, -16))

	# 3) Train (keep a gold reserve so the economy keeps humming).
	if workers < 4 and townhall != null and e.gold >= COST_WORKER + reserve:
		_train_unit(side, "worker")
	elif has_barracks and soldiers < int(diff.get("soldier_cap", 6)) and e.gold >= COST_SOLDIER + reserve:
		_train_unit(side, "soldier")
	elif has_altar and not has_hero and e.gold >= COST_HERO + reserve:
		_train_unit(side, "hero")

	# 4) Attack waves: push when the army is ready, or on the difficulty timer.
	var army := soldiers + (1 if has_hero else 0)
	if (army >= int(diff.get("wave_army", 5)) \
			or wt >= float(diff.get("wave_time", 240.0))) and townhall != null:
		var dropoff := _find_dropoff(1 - side)
		var aim := dropoff.global_position if dropoff != null else _base_pos(1 - side)
		var ids: Array = []
		for id in units:
			var u: Node3D = units[id]
			if u.side == side and (u.unit_type == "soldier" or u.unit_type == "hero"):
				ids.append(id)
		for id in ids:
			units[id].set_attack_move(aim + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)))
		wt = 0.0
	_ai_wave_timers[side] = wt

	# 5) Base defense: foes near our base get attacked back.
	var threat: Node3D = null
	var threat_d := 324.0  # 18 m
	for oid in units:
		var en: Node3D = units[oid]
		# Enemies of THIS side: the old `!= 0` check made side 0's AI blind
		# to side 1 raids in AI-vs-AI (P6 asymmetry, 12-27 probe).
		if en.side == side or en.hp <= 0.0:
			continue
		var d: float = en.global_position.distance_squared_to(base)
		if d < threat_d:
			threat_d = d
			threat = en
	if threat != null:
		for oid in units:
			var u2: Node3D = units[oid]
			if u2.side == side and (u2.unit_type == "soldier" or u2.unit_type == "hero") \
					and u2.combat_target == null and u2.state != u2.State.ATTACK_MOVE:
				u2.set_attack_move(threat.global_position)

	# 6) The hero spends its kit / Classic nova+heal.
	_ai_hero_combat(side)
	# 7) The AI hero spends surplus gold on shop items.
	_ai_shop(side)
	# 7b) Dota-mode squad growth.
	if game_mode == "hero_arena":
		_ai_squad(side)
	# 8) Blacksmith upgrades once the forge stands.
	if has_blacksmith:
		if not upgrades[side].attack and e.gold >= COST_UPGRADE + 200:
			_buy_upgrade(side, "attack")
		elif not upgrades[side].armor and e.gold >= COST_UPGRADE + 200:
			_buy_upgrade(side, "armor")

# AI shopping: keep a 300g reserve, buy the first affordable item, stop at 4.
# ---------- Hero Arena squad growth ----------

func request_squad_tier() -> void:
	if my_side == -1:
		return
	if solo or multiplayer.is_server():
		_squad_tier(my_side)
	else:
		rpc_id(1, "cmd_squad_tier", my_side)

func request_squad_boost() -> void:
	if my_side == -1:
		return
	if solo or multiplayer.is_server():
		_squad_boost(my_side)
	else:
		rpc_id(1, "cmd_squad_boost", my_side)

@rpc("any_peer", "reliable")
func cmd_squad_tier(side: int) -> void:
	if not multiplayer.is_server():
		return
	if _sender_side() != side:
		return
	_squad_tier(side)

@rpc("any_peer", "reliable")
func cmd_squad_boost(side: int) -> void:
	if not multiplayer.is_server():
		return
	if _sender_side() != side:
		return
	_squad_boost(side)

func _squad_tier(side: int) -> void:
	if game_mode != "hero_arena":
		return
	var tier: int = int(squad_tier.get(side, 0))
	if tier + 1 >= SQUAD_TIERS.size():
		return
	var cost: int = int(SQUAD_TIER_COST[tier + 1])
	if int(economy.get(side, {}).get("gold", 0)) < cost:
		return
	economy[side].gold -= cost
	squad_tier[side] = tier + 1
	_apply_squad_stats(side)

func _squad_boost(side: int) -> void:
	if game_mode != "hero_arena":
		return
	var cost: int = int(SQUAD_BOOST_COST)
	if int(economy.get(side, {}).get("gold", 0)) < cost:
		return
	economy[side].gold -= cost
	squad_boosts[side] = int(squad_boosts.get(side, 0)) + 1
	_apply_squad_stats(side)

func _apply_squad_stats(side: int) -> void:
	var t: Dictionary = SQUAD_TIERS[int(squad_tier.get(side, 0))]
	var mult := 1.0 + 0.1 * float(squad_boosts.get(side, 0))
	for id in units:
		var u: Node3D = units[id]
		if u.side != side or u.unit_type != "soldier":
			continue
		var ratio: float = u.hp / u.max_hp if u.max_hp > 0.0 else 1.0
		u.max_hp = float(t.hp) * mult
		u.hp = u.max_hp * ratio
		u.attack_damage = float(t.damage) * mult

# AI parity: the Dota-mode AI spends spare gold on squad tiers/boosts too.
func _ai_squad(side: int) -> void:
	var gold: int = int(economy.get(side, {}).get("gold", 0))
	var tier: int = int(squad_tier.get(side, 0))
	if tier + 1 < SQUAD_TIERS.size() \
			and gold >= int(SQUAD_TIER_COST[tier + 1]) + 200:
		_squad_tier(side)
		return
	if gold >= int(SQUAD_BOOST_COST) + 200:
		_squad_boost(side)

func _ai_shop(side: int) -> void:
	var h: Node3D = null
	for id in units:
		var u: Node3D = units[id]
		if u.side == side and u.unit_type == "hero" and u.hp > 0.0:
			h = u
			break
	if h == null or h.inventory.size() >= 4:
		return
	var gold: int = int(economy.get(side, {}).get("gold", 0))
	if gold < 300:
		return
	for i in SHOP_ITEMS.size():
		var cost: int = int(SHOP_ITEMS[i].get("cost", 0))
		if cost <= gold - 300:
			buy_item(side, i)
			return

# AI hero combat: one cast per tick keeps the AI from dumping its whole
# mana bar at once. Kit heroes run their ability rotation at the nearest
# enemy player unit; Classic heroes nova in melee and heal when hurt.
func _ai_hero_combat(side: int) -> void:
	var h: Node3D = null
	for id in units:
		var u: Node3D = units[id]
		if u.side == side and u.unit_type == "hero" and u.hp > 0.0:
			h = u
			break
	if h == null:
		return
	# Classic emergency heal is self-preservation (no foe needed).
	if not h.has_kit():
		if h.level >= 4 and h.hp / maxf(h.max_hp, 1.0) < 0.45 and h.try_heal():
			return
	# Nearest living enemy PLAYER unit (creeps are handled by squad aggro).
	var foe: Node3D = null
	var best_d := INF
	for id in units:
		var e: Node3D = units[id]
		if e.side == side or e.side < 0 or e.hp <= 0.0:
			continue
		var d: float = h.global_position.distance_squared_to(e.global_position)
		if d < best_d:
			best_d = d
			foe = e
	if h.has_kit():
		if foe == null:
			return
		var fd: float = sqrt(best_d)
		for spell_id in h.kit_ability_ids():
			var sp: Dictionary = Abilities.spell(str(spell_id))
			var kind: String = str(sp.get("target", "self"))
			var ok := false
			match kind:
				"enemy":
					if fd <= float(sp.get("range", 0.0)):
						ok = h.cast_spell(str(spell_id), foe.global_position, foe)
				"point":
					if fd <= float(sp.get("range", 0.0)):
						ok = h.cast_spell(str(spell_id), foe.global_position)
				"self":
					# Self buff: use it while in contact with the enemy.
					if fd <= 8.0:
						ok = h.cast_spell(str(spell_id), h.global_position)
				"self_aoe":
					if fd <= float(sp.get("radius", 0.0)):
						ok = h.cast_spell(str(spell_id), h.global_position)
			if ok:
				break  # one cast per tick
	else:
		# Classic hero: nova when a foe is inside the blast radius.
		if foe != null and h.level >= 2 \
				and h.global_position.distance_to(foe.global_position) <= 6.0:
			h.try_nova()

func _ai_place(side: int, kind: String, pos: Vector3) -> void:
	if _placement_valid(pos, side):
		_place_building(side, kind, pos)
		return
	# ME (12-28): the wanted spot can be rejected (tree canopy / river band —
	# the AI used to drop structures straight over scattered trees). Spiral
	# outward for a nearby valid patch so the build order never stalls.
	for ring in range(1, 5):
		for a in range(8):
			var ang := float(a) / 8.0 * TAU + float(ring) * 0.39
			var alt := pos + Vector3(cos(ang) * float(ring) * 3.0, 0.0,
					sin(ang) * float(ring) * 3.0)
			if _placement_valid(alt, side):
				_place_building(side, kind, alt)
				return

# ---------- hero abilities (routed like other commands) ----------

func _first_selected_hero() -> Node3D:
	for id in selected:
		if units.has(id):
			var u: Node3D = units[id]
			if u.unit_type == "hero":
				return u
	return null

func request_nova(h: Node3D = null) -> void:
	var hero: Node3D = h if h != null else _first_selected_hero()
	if hero == null:
		return
	if solo or multiplayer.is_server():
		hero.try_nova()
	else:
		rpc_id(1, "cmd_nova", hero.unit_id)

func request_heal(h: Node3D = null) -> void:
	var hero: Node3D = h if h != null else _first_selected_hero()
	if hero == null:
		return
	if solo or multiplayer.is_server():
		hero.try_heal()
	else:
		rpc_id(1, "cmd_heal", hero.unit_id)

@rpc("any_peer", "reliable")
func cmd_nova(uid: int) -> void:
	if not multiplayer.is_server():
		return
	var u: Node3D = units.get(uid)
	if u != null and u.side == _sender_side():
		u.try_nova()

@rpc("any_peer", "reliable")
func cmd_heal(uid: int) -> void:
	if not multiplayer.is_server():
		return
	var u: Node3D = units.get(uid)
	if u != null and u.side == _sender_side():
		u.try_heal()

# ---------- Hero Arena casting ----------

func request_cast(uid: int, spell_id: String) -> void:
	var u: Node3D = units.get(uid)
	if u == null or not u.has_kit() or u.hp <= 0.0:
		return
	_tel_event("cast side=%d spell=%s" % [int(u.side), spell_id])
	var sp: Dictionary = Abilities.spell(spell_id)
	if sp.is_empty():
		return
	var target_uid := -1
	var target_point := _last_mouse_ground
	var kind: String = sp.get("target", "self")
	if kind == "enemy":
		var t := _cast_target_unit(u, float(sp.get("range", 0.0)))
		target_uid = t.unit_id if t != null else -1
	elif kind == "point":
		if u.side == my_side and my_side != -1:
			# Arm targeting mode instead of firing at the last mouse ground,
			# which sits under the button the player just clicked.
			_pending_point_cast = {"uid": uid, "spell": spell_id}
			return
		target_point = _last_mouse_ground if _last_mouse_ground != Vector3.ZERO else cam_target
	if solo or multiplayer.is_server():
		_apply_cast(uid, spell_id, target_uid, target_point)
	else:
		rpc_id(1, "cmd_cast", uid, spell_id, target_uid, target_point)

func _resolve_pending_cast(point: Vector3) -> void:
	var uid: int = int(_pending_point_cast.get("uid", -1))
	var spell_id: String = str(_pending_point_cast.get("spell", ""))
	_pending_point_cast = {}
	if uid < 0 or spell_id == "":
		return
	if solo or multiplayer.is_server():
		_apply_cast(uid, spell_id, -1, point)
	else:
		rpc_id(1, "cmd_cast", uid, spell_id, -1, point)


func _hotkey_cast(idx: int) -> void:
	if my_side == -1:
		return
	var hero: Node3D = null
	for id in units:
		var u: Node3D = units[id]
		if u.side == my_side and u.unit_type == "hero" and u.hp > 0.0:
			hero = u
			break
	if hero == null:
		return
	var ids: Array = hero.kit_ability_ids()
	if idx < ids.size():
		request_cast(hero.unit_id, str(ids[idx]))
		return
	# Classic hero has no kit: 1 = Holy Nova, 2 = Lay on Hands, and they cast
	# on my hero regardless of selection (user 12-26 report: "the magic didn't
	# have a shortcut (holy nova)" in a normal game).
	if idx == 0:
		request_nova(hero)
	elif idx == 1:
		request_heal(hero)


func _apply_cast(uid: int, spell_id: String, target_uid: int, target_point: Vector3) -> void:
	var u: Node3D = units.get(uid)
	if u == null:
		return
	var tu: Node3D = units.get(target_uid) if target_uid >= 0 else null
	u.cast_spell(spell_id, target_point, tu)
	_tut_advance()

func _cast_target_unit(hero: Node3D, rng: float) -> Node3D:
	for id in selected:
		var u: Node3D = units.get(id)
		if u != null and u.side != hero.side and u.hp > 0.0 \
				and hero.global_position.distance_to(u.global_position) <= rng:
			return u
	var best: Node3D = null
	var best_d := rng * rng
	for id in units:
		var u2: Node3D = units[id]
		if u2.side == hero.side or u2.hp <= 0.0:
			continue
		var d: float = hero.global_position.distance_squared_to(u2.global_position)
		if d <= best_d:
			best_d = d
			best = u2
	return best

@rpc("any_peer", "reliable")
func cmd_cast(uid: int, spell_id: String, target_uid: int, target_point: Vector3) -> void:
	if not multiplayer.is_server():
		return
	if not units.has(uid):
		return
	var u: Node3D = units[uid]
	var sender := multiplayer.get_remote_sender_id()
	if peer_side.get(sender, -1) != u.side:
		return
	_apply_cast(uid, spell_id, target_uid, target_point)

# ---------- selection & orders ----------

func _set_selection(ids: Array[int]) -> void:
	selected = ids
	selected_building = null
	_refresh_selection_visuals()

func _clear_selection() -> void:
	selected = []
	selected_building = null
	_refresh_selection_visuals()

func _to_screen(pos: Vector3) -> Vector2:
	return camera.unproject_position(pos)

func _click_select(screen_pos: Vector2) -> void:
	var hit := _ground_point(screen_pos)
	# Nearest own unit under the cursor?
	var best := -1
	var best_d := 2.25
	for id in units:
		var u: Node3D = units[id]
		if u.side != my_side:
			continue
		var d: float = u.global_position.distance_squared_to(hit)
		if d < best_d:
			best_d = d
			best = id
	if best >= 0:
		_set_selection([best])
		return
	# Own/enemy building?
	var b := _building_near(hit)
	if b != null:
		selected = []
		selected_building = b
		_refresh_selection_visuals()
		return
	_clear_selection()

func _double_click_select(screen_pos: Vector2) -> void:
	# Classic behavior: double-click a unit selects all units of its type on screen.
	var hit := _ground_point(screen_pos)
	var best: Node3D = null
	var best_d := 2.25
	for id in units:
		var u: Node3D = units[id]
		if u.side != my_side:
			continue
		var d: float = u.global_position.distance_squared_to(hit)
		if d < best_d:
			best_d = d
			best = u
	if best == null:
		return
	select_all_of_type(best.unit_type)

func select_all_of_type(type: String) -> void:
	var vp := get_viewport().get_visible_rect().size
	var ids: Array[int] = []
	for id in units:
		var u: Node3D = units[id]
		if u.side != my_side or u.unit_type != type:
			continue
		var sp := _to_screen(u.global_position + Vector3(0, 1, 0))
		if sp.x >= 0 and sp.x <= vp.x and sp.y >= 0 and sp.y <= vp.y:
			ids.append(id)
	if not ids.is_empty():
		_set_selection(ids)

func _box_select(a: Vector2, b: Vector2) -> void:
	var rect := Rect2(a, Vector2.ZERO).expand(b)
	var ids: Array[int] = []
	for id in units:
		var u: Node3D = units[id]
		if u.side != my_side:
			continue
		if rect.has_point(_to_screen(u.global_position + Vector3(0, 1, 0))):
			ids.append(id)
	if ids.is_empty():
		_clear_selection()
	else:
		_set_selection(ids)

# ---------- control groups ----------

func _assign_group(n: int) -> void:
	if selected.is_empty():
		return
	control_groups[n] = selected.duplicate()

func _add_to_group(n: int) -> void:
	if selected.is_empty():
		return
	var g: Array = control_groups.get(n, [])
	for id in selected:
		if not g.has(id):
			g.append(id)
	control_groups[n] = g

func _recall_group(n: int) -> void:
	var g: Array = control_groups.get(n, [])
	var valid: Array[int] = []
	for id in g:
		if units.has(id):
			valid.append(id)
	if valid.is_empty():
		return
	_set_selection(valid)
	_center_camera_on_selection()

func _center_camera_on_selection() -> void:
	if selected.is_empty():
		return
	var sum := Vector3.ZERO
	for id in selected:
		sum += units[id].global_position
	cam_target = sum / selected.size()
	cam_target.x = clamp(cam_target.x, -78, 78)
	cam_target.z = clamp(cam_target.z, -78, 78)

## Public camera API (used by the HUD minimap click-to-center).
func center_camera_on(pos: Vector3) -> void:
	cam_target = Vector3(clamp(pos.x, -90, 90), 0, clamp(pos.z, -90, 90))

## Ground height at a world position (terrain mesh + gameplay agree).
func terrain_height(p: Vector3) -> float:
	return Terrain.height_at(p.x, p.z, _terrain_seed, _terrain_amp, _terrain_bases)

func _right_click_order(screen_pos: Vector2) -> void:
	var hit := _ground_point(screen_pos)

	# 0) Attack-move mode: click issues an attack-move order.
	if _attack_move_mode and not selected.is_empty():
		_attack_move_mode = false
		_order_attack_move(hit)
		return

	# 0b) Enemy unit/building under cursor + selection -> attack order.
	var enemy := _enemy_near(hit)
	if enemy != null and not selected.is_empty():
		_order_attack(selected.duplicate(), enemy)
		return

	# 1) Workers selected + clicked resource -> gather order.
	var res := _resource_near(hit)
	if res != null and not selected.is_empty():
		_order_gather(selected.duplicate(), res)
		return

	# 2) Units selected -> move order.
	if not selected.is_empty():
		if solo or multiplayer.is_server():
			_apply_move(hit)
		else:
			rpc_id(1, "cmd_move", selected.duplicate(), hit)

func _enemy_near(hit: Vector3) -> Node3D:
	# Enemy units first (1.5 m), then enemy buildings (4 m).
	# Entities hidden by fog cannot be targeted.
	var best: Node3D = null
	var best_d := 2.25
	for id in units:
		var u: Node3D = units[id]
		if u.side == my_side or not u.visible:
			continue
		var d: float = u.global_position.distance_squared_to(hit)
		if d < best_d:
			best_d = d
			best = u
	if best != null:
		return best
	best_d = 16.0
	for id in buildings:
		var b: Node3D = buildings[id]
		if b.side == my_side or not b.visible:
			continue
		var d: float = b.global_position.distance_squared_to(hit)
		if d < best_d:
			best_d = d
			best = b
	return best

func _order_attack(ids: Array, target: Node3D) -> void:
	if solo or multiplayer.is_server():
		_apply_attack(ids, target)
	else:
		if target.get("unit_id") != null:
			rpc_id(1, "cmd_attack", ids, target.unit_id, 0)
		else:
			rpc_id(1, "cmd_attack", ids, 0, target.building_id)

func _apply_attack(ids: Array, target: Node3D) -> void:
	for id in ids:
		if units.has(id):
			units[id].set_attack_target(target)

@rpc("any_peer", "reliable")
func cmd_attack(ids: Array, uid: int, bid: int) -> void:
	if not multiplayer.is_server():
		return
	if not _ids_own_side(ids, _sender_side()):
		return
	var target: Node3D = null
	if uid > 0:
		target = units.get(uid)
	elif bid > 0:
		target = buildings.get(bid)
	if target != null:
		_apply_attack(ids, target)

func _order_attack_move(point: Vector3) -> void:
	if solo or multiplayer.is_server():
		_apply_attack_move(point)
	else:
		rpc_id(1, "cmd_attack_move", selected.duplicate(), point)

func _apply_attack_move(point: Vector3) -> void:
	for id in selected:
		if units.has(id):
			units[id].set_attack_move(point)

@rpc("any_peer", "reliable")
func cmd_attack_move(ids: Array, point: Vector3) -> void:
	if not multiplayer.is_server():
		return
	if not _ids_own_side(ids, _sender_side()):
		return
	for id in ids:
		if units.has(int(id)):
			units[int(id)].set_attack_move(point)

func _apply_move(target: Vector3) -> void:
	var n := selected.size()
	for i in n:
		var id: int = int(selected[i])
		if units.has(id):
			units[id].set_move_target(target + _formation_offset(i, n))

## Deterministic formation spread so a group ordered to one point arrives
## side-by-side instead of stacking on the same spot and jostling (the
## "bump into each other" playtest complaint). Golden-angle spiral, stable
## per index so the group keeps its shape while marching.
func _formation_offset(index: int, count: int) -> Vector3:
	if count <= 1:
		return Vector3.ZERO
	var ang := float(index) * 2.399963
	var rad := 0.85 * sqrt(float(index) + 0.5)
	return Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)

@rpc("any_peer", "reliable")
func cmd_move(ids: Array, target: Vector3) -> void:
	if not multiplayer.is_server():
		return
	if not _ids_own_side(ids, _sender_side()):
		return
	# The host must NOT adopt the client's selection — apply to ids only.
	var n := ids.size()
	for i in n:
		var id := int(ids[i])
		if units.has(id):
			units[id].set_move_target(target + _formation_offset(i, n))

func _order_gather(ids: Array, res: Node3D) -> void:
	if solo or multiplayer.is_server():
		_apply_gather(ids, res)
	else:
		rpc_id(1, "cmd_gather", ids, res.resource_id)

@rpc("any_peer", "reliable")
func cmd_gather(ids: Array, rid: int) -> void:
	if not multiplayer.is_server():
		return
	if not _ids_own_side(ids, _sender_side()):
		return
	if resources.has(rid):
		_apply_gather(ids, resources[rid])

func _apply_gather(ids: Array, res: Node3D) -> void:
	for id in ids:
		if not units.has(id):
			continue
		var u: Node3D = units[id]
		if u.unit_type != "worker":
			continue
		u.set_gather_order(res, _find_dropoff(u.side))

func _resource_near(hit: Vector3) -> Node3D:
	var best: Node3D = null
	var best_d := 9.0  # 3 m radius
	for id in resources:
		var r: Node3D = resources[id]
		var d: float = r.global_position.distance_squared_to(hit)
		if d < best_d:
			best_d = d
			best = r
	return best

func _building_near(hit: Vector3) -> Node3D:
	var best: Node3D = null
	var best_d := 16.0
	for id in buildings:
		var b: Node3D = buildings[id]
		var d: float = b.global_position.distance_squared_to(hit)
		if d < best_d:
			best_d = d
			best = b
	return best

func _refresh_selection_visuals() -> void:
	for id in units:
		units[id].set_selected(id in selected)

# ---------- economy ----------

func deposit(worker: Node3D) -> void:
	if not economy.has(worker.side):
		return
	if worker.carry_type == "gold":
		economy[worker.side].gold += worker.carrying
	elif worker.carry_type == "lumber":
		economy[worker.side].lumber += worker.carrying
	worker.carrying = 0

func food_cap(side: int) -> int:
	var farms := 0
	for id in buildings:
		var b: Node3D = buildings[id]
		if b.side == side and b.kind == "farm":
			farms += 1
	return mini(FOOD_BASE + farms * FOOD_PER_FARM, FOOD_MAX)

func food_used(side: int) -> int:
	var used := 0
	for id in units:
		var u: Node3D = units[id]
		if u.side == side:
			used += u.food_cost
	return used

# ---------- training ----------

func request_train_worker() -> void:
	_train_cmd("worker")

func request_train_soldier() -> void:
	_train_cmd("soldier")

func request_train_hero() -> void:
	_train_cmd("hero")

func _train_cmd(kind: String) -> void:
	if my_side == -1:
		return
	if solo or multiplayer.is_server():
		_train_unit(my_side, kind)
	else:
		rpc_id(1, "cmd_train", my_side, kind)

@rpc("any_peer", "reliable")
func cmd_train(side: int, kind: String) -> void:
	if not multiplayer.is_server():
		return
	if _sender_side() != side:
		return
	_train_unit(side, kind)

func _train_unit(side: int, kind: String) -> void:
	if game_mode == "hero_arena":
		return  # Dota mode: squad grows via tiers/boosts, no training
	var cost: int = {"worker": COST_WORKER, "soldier": COST_SOLDIER, "hero": COST_HERO}.get(kind, COST_WORKER)
	var needed: String = {"worker": "townhall", "soldier": "barracks", "hero": "altar"}.get(kind, "townhall")
	var source: Node3D = null
	for id in buildings:
		var b: Node3D = buildings[id]
		if b.side == side and b.kind == needed:
			source = b
			break
	if source == null or source.under_construction:
		return  # the source structure is still being raised
	if economy[side].gold < cost:
		return
	var fc: int = {"worker": 1, "soldier": 2, "hero": 3}.get(kind, 1)
	if food_used(side) + fc > food_cap(side):
		return  # need a farm
	economy[side].gold -= cost
	var pos := source.global_position + Vector3(randf_range(-2, 2), 0, 5)
	var uid := _next_unit_id
	_next_unit_id += 1
	_spawn_unit(uid, pos, SIDE_COLORS.get(side, Color.WHITE), side, kind)
	if kind == "worker":
		_tut_advance()
	# Apply this side's blacksmith upgrades to the new unit.
	if kind == "soldier" and upgrades.has(side):
		var u: Node3D = units[uid]
		if upgrades[side].attack:
			u.attack_damage += UPGRADE_ATTACK_BONUS
		if upgrades[side].armor:
			u.armor += UPGRADE_ARMOR_BONUS

# ---------- building placement ----------

func toggle_placement(kind: String) -> void:
	if placement_kind == kind:
		_cancel_placement()
		return
	_cancel_placement()
	placement_kind = kind
	_ghost = MeshInstance3D.new()
	var box := BoxMesh.new()
	match kind:
		"farm": box.size = Vector3(3, 2.2, 3)
		"barracks": box.size = Vector3(5, 3, 5)
		"tower": box.size = Vector3(2.5, 4.5, 2.5)
		"blacksmith": box.size = Vector3(4, 2.8, 4)
		"altar": box.size = Vector3(4.5, 3.2, 4.5)
	_ghost.mesh = box
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.2, 0.9, 0.2, 0.45)
	_ghost.material_override = mat
	add_child(_ghost)

func _placement_cost(kind: String) -> int:
	match kind:
		"farm": return COST_FARM
		"barracks": return COST_BARRACKS
		"tower": return COST_TOWER
		"blacksmith": return COST_BLACKSMITH
		"altar": return COST_ALTAR
	return 0

func _update_ghost(screen_pos: Vector2) -> void:
	if _ghost == null:
		return
	var pos := _ground_point(screen_pos)
	pos.y = 0
	_ghost.position = pos
	var ok := _placement_valid(pos)
	_ghost.get_active_material(0).albedo_color = Color(0.2, 0.9, 0.2, 0.45) if ok else Color(0.9, 0.2, 0.2, 0.45)

func _placement_valid(pos: Vector3, side: int = -1) -> bool:
	var s := side if side != -1 else my_side
	if s == -1:
		return false
	if abs(pos.x) > 90 or abs(pos.z) > 90:
		return false
	if not economy.has(s) or economy[s].gold < _placement_cost(placement_kind):
		return false
	for id in buildings:
		var b: Node3D = buildings[id]
		if b.global_position.distance_to(pos) < 6.0:
			return false
	# ME (12-28): buildings may not sit ON the river or inside a tree canopy
	# (playtest: "placed anywhere / trees and artifacts end up inside them").
	# Horizontal radii keep terrain height out of the clearance tests.
	var p2 := Vector2(pos.x, pos.z)
	if _river_dist(p2) < 7.0:
		return false
	for rid in resources:
		var r: Node3D = resources[rid]
		if r.get("resource_type") != "lumber":
			continue
		var rp: Vector3 = r.global_position
		if Vector2(rp.x, rp.z).distance_to(p2) < 4.5:
			return false
	return true

func _confirm_placement() -> void:
	var pos := _ground_point(get_viewport().get_mouse_position())
	pos.y = 0
	if not _placement_valid(pos):
		return
	var kind := placement_kind
	_cancel_placement()
	if solo or multiplayer.is_server():
		_place_building(my_side, kind, pos)
	else:
		rpc_id(1, "cmd_place", my_side, kind, pos)

@rpc("any_peer", "reliable")
func cmd_place(side: int, kind: String, pos: Vector3) -> void:
	if not multiplayer.is_server():
		return
	if _sender_side() != side:
		return
	_place_building(side, kind, pos)

func _place_building(side: int, kind: String, pos: Vector3) -> void:
	if game_mode == "hero_arena" and kind != "tower":
		return  # Dota mode: no construction except towers (user 12-26)
	if economy[side].gold < _placement_cost(kind):
		return
	economy[side].gold -= _placement_cost(kind)
	_spawn_building(side, kind, pos)
	if kind == "barracks":
		_tut_advance()

func _cancel_placement() -> void:
	placement_kind = ""
	if _ghost:
		_ghost.queue_free()
		_ghost = null

# ---------- blacksmith upgrades ----------

func request_buy_upgrade(which: String) -> void:
	if my_side == -1:
		return
	if solo or multiplayer.is_server():
		_buy_upgrade(my_side, which)
	else:
		rpc_id(1, "cmd_buy_upgrade", my_side, which)

@rpc("any_peer", "reliable")
func cmd_buy_upgrade(side: int, which: String) -> void:
	if not multiplayer.is_server():
		return
	if _sender_side() != side:
		return
	_buy_upgrade(side, which)

func _has_blacksmith(side: int) -> bool:
	for id in buildings:
		var b: Node3D = buildings[id]
		if b.side == side and b.kind == "blacksmith" \
				and not b.under_construction:
			return true
	return false

func _buy_upgrade(side: int, which: String) -> void:
	if not upgrades.has(side) or upgrades[side].get(which, true):
		return
	if not _has_blacksmith(side):
		return
	if economy[side].gold < COST_UPGRADE:
		return
	economy[side].gold -= COST_UPGRADE
	upgrades[side][which] = true
	# Apply retroactively to existing soldiers of that side.
	for id in units:
		var u: Node3D = units[id]
		if u.side != side or u.unit_type != "soldier":
			continue
		if which == "attack":
			u.attack_damage += UPGRADE_ATTACK_BONUS
		elif which == "armor":
			u.armor += UPGRADE_ARMOR_BONUS

# ---------- replication ----------

func _pack_transforms() -> Array:
	var out: Array = []
	for id in units:
		out.append([id, units[id].position, units[id].hp_ratio()])
	return out

@rpc("authority", "unreliable_ordered")
func _replicate_transforms(packed: Array) -> void:
	var alive := {}
	for entry in packed:
		var uid: int = entry[0]
		alive[uid] = true
		if units.has(uid):
			units[uid].snap_to(entry[1], entry[2])
	# Remove units the host no longer has (died).
	for uid in units.keys():
		if not alive.has(uid):
			units[uid].queue_free()
			units.erase(uid)
			selected.erase(uid)

func _pack_economy() -> Array:
	var out: Array = []
	for side in economy:
		out.append([side, economy[side].gold, economy[side].lumber])
	return out

@rpc("authority", "unreliable_ordered")
func _replicate_economy(packed: Array) -> void:
	for entry in packed:
		if not economy.has(entry[0]):
			economy[entry[0]] = {"gold": 0, "lumber": 0}
		economy[entry[0]].gold = entry[1]
		economy[entry[0]].lumber = entry[2]