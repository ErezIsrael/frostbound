extends Node3D
## One RTS unit: worker (gathers resources) or soldier (fighter).
## Simulation (movement, gathering, combat) runs only where sim_enabled is
## true (host or solo). Clients snap to replicated positions + hp ratios.

enum State { IDLE, GO_RESOURCE, GATHERING, GO_DROPOFF, ATTACK, ATTACK_MOVE,
		DEPOSITING }

const Visuals := preload("res://scripts/visuals.gd")
const UnitAnimations := preload("res://scripts/unit_animations.gd")
const Abilities := preload("res://scripts/abilities.gd")

const TRIP_AMOUNT := 10
const GATHER_TIME := 1.5
const ARRIVE_DIST_SQ := 0.3
const SOLID_MARGIN := 0.55   # unit radius vs building walls (solid walls)
const STUCK_BREAK_S := 2.0   # no-movement window before the stuck breaker
const DEPOSIT_TIME := 0.45  # gold/lumber deposit beat at the dropoff wall

# Original stats tuned for the skeleton scale (classic-RTS-inspired, not identical).
const STATS := {
	"worker": {
		"hp": 80.0, "damage": 6.0, "range": 1.6, "cooldown": 1.2,
		"armor": 0.0, "armor_type": "medium", "attack_type": "normal", "aggro": 5.0,
	},
	"soldier": {
		"hp": 130.0, "damage": 12.0, "range": 1.9, "cooldown": 1.5,
		"armor": 2.0, "armor_type": "medium", "attack_type": "normal", "aggro": 8.0,
	},
	"hero": {
		"hp": 350.0, "damage": 22.0, "range": 2.0, "cooldown": 1.3,
		"armor": 4.0, "armor_type": "heavy", "attack_type": "normal", "aggro": 9.0,
	},
	"creep": {
		"hp": 70.0, "damage": 8.0, "range": 1.7, "cooldown": 1.4,
		"armor": 0.0, "armor_type": "medium", "attack_type": "normal", "aggro": 6.0,
	},
}

const XP_LEVEL_THRESHOLDS := [0, 0, 100, 250, 450, 700, 1000]  # cumulative xp to reach level idx
const NOVA_DAMAGE := 45.0
const NOVA_RADIUS := 6.0
const NOVA_COOLDOWN := 12.0
const HEAL_AMOUNT := 130.0
const HEAL_COOLDOWN := 20.0
const CLEAVE_RADIUS := 2.5
const CLEAVE_FRACTION := 0.5
const ESCORT_FOLLOW_DIST := 7.0
const ESCORT_STOP_DIST := 4.0

var unit_id := -1
var side := -1
var unit_type := "worker"   # "worker" | "soldier" | "hero" | "creep"
var food_cost := 1
var sim_enabled := true
var arena: Node3D = null

# Combat
var hp := 80.0
var max_hp := 80.0
var armor := 0.0
var armor_type := "medium"
var attack_type := "normal"
var attack_damage := 6.0
var attack_range := 1.6
var attack_cooldown := 1.2
var aggro_range := 5.0
# Stuck breaker state (see _step_to): no-movement window + nav re-path.
var _stuck_t := 0.0
var _stuck_last := Vector3.ZERO
var _stuck_path: Array = []
var combat_target: Node3D = null   # enemy unit or building
var escort_leader: Node3D = null   # squad escort: follow + defend this unit (hero)
var _explicit_move := false        # explicit move order: wins over escort-follow until arrival
var _path: Array = []              # A* waypoints for the current move order
var _path_idx := 0
var _cooldown := 0.0
var _rep_hp_ratio := 1.0           # visual hp for clients (replicated)

var _color := Color.WHITE
var _target := Vector3.ZERO
var _speed := 4.0
var _selected_ring: MeshInstance3D
var _team_ring: MeshInstance3D

# Visual animation state (runs on every machine, sim or client).
var _body: Node3D          # sprite or fallback mesh — the animated part
var _body3d := false       # true when a GLB model drives the visuals
var _vis_base_scale := Vector3.ONE  # setup-time body scale (sprite 1.2x or
							# the 3D normalize scale); animation modulates THIS
var _anim_player: AnimationPlayer
var _anim_clips := {}      # state -> clip name (3D skeletal animation)
var _lunge := 0.0          # attack lunge energy (3D motion layer)
var march_path: Array = []  # lane waypoints (M1 map skeleton); empty = straight march
var march_idx := 0
var _lunge_dir := Vector3.ZERO
var _body_home := Vector3.ZERO   # normalized 3D body offset (lunge anchor)
## Chunk 4: units read small on huge plazas vs reference RTS frames; the
## visual body is scaled up (gameplay radii/ranges untouched).
const UNIT_VIS_SCALE := 1.2
var _sprite_tint := Color.WHITE  # team tint + readability gain for sprites
var vis_height := 2.0            # rendered body height (overhead bar anchor)
var _body_base_y := 0.0
var _shadow: MeshInstance3D
var _anim_phase := randf() * TAU   # per-unit offset: crowds never bob in lockstep
var _stride_phase := randf() * TAU
var _idle_phase := randf() * TAU
var _attack_pulse := 0.0
var _windup := 0.0             # wind-up telegraph countdown (melee readability, backlog #2)
const WINDUP_TIME := 0.2       # seconds from swing commit to blow landing
var _flash := 0.0             # hit-flash energy (1 = white hit, decays)
var _last_pos := Vector3.ZERO
var _dying := false

# Sprite-sheet animation playback state (idle / walk / attack).
var _anim_name := ""
var _anim_frame := 0
var _anim_timer := 0.0
var _anim_frames := 0
var _anim_fps := 0.0
var _anim_loop := true

# Gathering state.
var state := State.IDLE
var resource: Node3D = null       # tree or gold mine
var dropoff: Node3D = null        # town hall
var carrying := 0
var carry_type := ""              # "gold" | "lumber"
var _deposit_timer := 0.0
var _gather_timer := 0.0

# Hero progression / abilities.
var xp := 0
var level := 1
var nova_cooldown := 0.0
var heal_cooldown := 0.0
var inventory: Array = []

# Hero Arena spell system (active only when hero_kit != "").
var hero_kit := ""              # kit id from abilities.gd ("" = Classic hero)
var mana := 0.0
var mana_max := 0.0
var mana_regen := 0.0
var ability_cds := {}           # spell_id -> seconds remaining
var shield := 0.0               # temporary hp that absorbs damage
var shield_timer := 0.0
var speed_mod := 1.0            # movement-speed multiplier (slow effects)
var slow_timer := 0.0

# Creep behavior.
var bounty := 0            # gold credited to the killer's side
var xp_value := 0          # xp granted on death
var leash_center := Vector3.ZERO
var leash_radius := 12.0

# Kill credit (set by take_damage callers).
var _attacker_side := -99

func setup(color: Color, unit_side: int, id: int, type := "worker") -> void:
	_color = color
	side = unit_side
	unit_id = id
	unit_type = type
	food_cost = {"worker": 1, "soldier": 2, "hero": 3}.get(type, 0)
	_target = global_position
	_speed = 4.6 if type == "hero" else (3.6 if type == "creep" else 4.0)

	# Hero Arena kit: initialize mana from the kit.
	if hero_kit != "" and Abilities.KITS.has(hero_kit):
		var kit: Dictionary = Abilities.KITS[hero_kit]
		mana_max = float(kit.get("mana_max", 100.0))
		mana = mana_max
		mana_regen = float(kit.get("mana_regen", 2.0))

	var s: Dictionary = STATS.get(type, STATS.worker)
	max_hp = s.hp
	hp = max_hp
	armor = s.armor
	armor_type = s.armor_type
	attack_type = s.attack_type
	attack_damage = s.damage
	attack_range = s.range
	attack_cooldown = s.cooldown
	aggro_range = s.aggro

	var spr := _hero_or_unit_sprite(type)
	# Readability pass: units read as specks at RTS zoom — bump the 3D visual
	# height ~10% (gameplay radii/ranges untouched) so silhouettes carry.
	var h3d: float = {"worker": 1.75, "soldier": 1.95, "creep": 1.5}.get(type, 2.4)
	vis_height = h3d
	var body3d: Node3D = Visuals.model3d(type, hero_kit)
	if body3d != null:
		# 3D pivot: real model + skeletal clips when the GLB provides them.
		add_child(body3d)
		Visuals.normalize_model3d(body3d, h3d)
		# Larger grounding lift so feet clear the heightfield on slopes (units
		# were still "drowning", user playtest 12-29).
		body3d.position.y += 0.12
		_body_home = body3d.position
		for mi in Visuals._mesh_instances(body3d):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_body = body3d
		_body3d = true
		var ap := body3d.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap != null:
			_anim_player = ap
			_wire_anim_clips(ap)
			_merge_rig_clips(ap)
	elif spr != null:
		add_child(spr)
		_body = spr
	else:
		# No art for this type (e.g. creeps) — keep the placeholder capsule.
		var m := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		if type == "worker":
			cap.radius = 0.35
			cap.height = 1.2
			m.position = Vector3(0, 0.6, 0)
		else:
			cap.radius = 0.5
			cap.height = 1.8
			m.position = Vector3(0, 0.9, 0)
		m.mesh = cap
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		m.material_override = mat
		add_child(m)
		_body = m
	if _body != null and not _body3d:
		# 3D bodies keep the normalize_model3d scale (world height == h3d);
		# overwriting it here flattened 3D units to 1.2 and broke the
		# normalize foot offset (12-28 root-cause probe telemetry).
		_body.scale = Vector3.ONE * UNIT_VIS_SCALE
	if _body != null:
		_vis_base_scale = _body.scale
	if side >= 0 and _body != null:
		_tint_team(color)
	if _body != null:
		_body_base_y = _body.position.y

	# Soft blob shadow grounds the unit on the ground (big depth cue).
	var shadow := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	shadow.mesh = sm
	var shmat := StandardMaterial3D.new()
	shmat.albedo_color = Color(0, 0, 0, 0.60)
	shmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow.material_override = shmat
	shadow.scale = Vector3(1.38, 0.08, 1.05)
	shadow.position = Vector3(0, 0.02, 0)
	add_child(shadow)
	_shadow = shadow

	# Selection ring (hidden until selected).
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.77
	torus.outer_radius = 0.94
	ring.mesh = torus
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(1, 1, 0.2, 0.0)
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = rmat
	ring.position = Vector3(0, 0.05, 0)
	add_child(ring)
	_selected_ring = ring

	# Team ring: always-on side-colored footprint (classic-RTS readability at
	# a glance, pulls the P3 identity win forward).
	var team_ring := MeshInstance3D.new()
	var ttorus := TorusMesh.new()
	ttorus.inner_radius = 0.78
	ttorus.outer_radius = 0.91
	team_ring.mesh = ttorus
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(color.r, color.g, color.b, 0.85)
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	team_ring.material_override = tmat
	team_ring.position = Vector3(0, 0.03, 0)
	add_child(team_ring)
	_team_ring = team_ring

func hp_ratio() -> float:
	if sim_enabled:
		return hp / max_hp if max_hp > 0.0 else 0.0
	return _rep_hp_ratio

func set_hp_ratio(r: float) -> void:
	_rep_hp_ratio = r

# ---------- hero progression ----------

func gain_xp(amount: int) -> void:
	if unit_type != "hero":
		return
	xp += amount
	while level < 6 and xp >= XP_LEVEL_THRESHOLDS[level + 1]:
		_level_up()

func set_hero_level(lv: int) -> void:
	if unit_type != "hero":
		return
	while level < lv:
		_level_up()

func _level_up() -> void:
	level += 1
	max_hp += 40.0
	hp = minf(max_hp, hp + 40.0)
	attack_damage += 4.0
	armor += 0.5
	if arena:
		Fx.damage_number(arena, global_position + Vector3.UP * 2.6,
			"LEVEL " + str(level), Color(1.0, 0.9, 0.3), 30)
		Fx.ring(arena, global_position, 2.0, Color(1.0, 0.9, 0.4), 0.6)
		Fx.add_shake(0.15)
	if arena != null:
		arena.world_sfx("levelup", global_position, -4.0, 1.0, 0.1)

func try_nova() -> bool:
	if unit_type != "hero" or level < 2 or nova_cooldown > 0.0 or hp <= 0.0:
		return false
	nova_cooldown = NOVA_COOLDOWN
	if arena:
		Fx.ring(arena, global_position, NOVA_RADIUS, Color(1.0, 0.95, 0.6), 0.45)
		Fx.impact(arena, global_position + Vector3.UP, Color(1.0, 0.95, 0.6), 12)
		Fx.add_shake(0.2)
	if arena == null:
		return true
	# Collect targets first (take_damage can free units mid-iteration).
	var targets: Array = []
	for id in arena.units:
		var e: Node3D = arena.units[id]
		if e.side == side or e.hp <= 0.0:
			continue
		if global_position.distance_to(e.global_position) <= NOVA_RADIUS:
			targets.append(e)
	for e in targets:
		e.take_damage(NOVA_DAMAGE, "magic", side)
	return true

func try_heal() -> bool:
	if unit_type != "hero" or level < 4 or heal_cooldown > 0.0 or hp <= 0.0:
		return false
	heal_cooldown = HEAL_COOLDOWN
	hp = minf(max_hp, hp + HEAL_AMOUNT)
	if arena:
		Fx.heal_burst(arena, global_position)
		Fx.damage_number(arena, global_position + Vector3.UP * 2.2,
			"+" + str(int(HEAL_AMOUNT)), Color(0.4, 1.0, 0.5), 24)
	if arena != null:
		arena.world_sfx("heal", global_position, -4.0, 1.0, 0.1)
	return true

# ---------- Hero Arena spell system ----------

# Team readability: tint 3D models / sprites toward the side color.
func _tint_team(color: Color) -> void:
	if _body3d:
		# Bright regenerated textures (083c30b) no longer need the HDR gain
		# that compensated the old dark meshes — gain>1 over a bright texture
		# clips to white and read monochrome. Tint at moderate strength, no
		# gain, no emission.
		# Lower tint so painted armor/detail shows (user playtest 12-29: "soldiers
		# should have some painting, not all blue/red"); team identity stays on
		# the ground rings + overhead bars.
		Visuals.tint_model(_body, color, 0.35, 1.0, 0.0)
	elif _body is Sprite3D:
		# Unit art is dark steel on a bright field — at RTS distance it read as
		# black blobs (user F12 report, 12-26). Brighten while keeping the team
		# hue readable: lighter team blend + gain above 1.0 on the modulate.
		# Stored in _sprite_tint: _animate_visuals composes flash/slow ON TOP of
		# it every frame (it used to overwrite the tint with white/gray — the
		# "soldiers and creeps are still gray" report).
		var tinted := Color(1, 1, 1).lerp(color, 0.55)
		_sprite_tint = Color(
				tinted.r * 1.45, tinted.g * 1.45, tinted.b * 1.55, 1.0)
		(_body as Sprite3D).modulate = _sprite_tint

func _hero_or_unit_sprite(type: String) -> Sprite3D:
	if hero_kit != "":
		var kit: Dictionary = Abilities.KITS.get(hero_kit, {})
		var path: String = kit.get("sprite", "")
		if path != "" and ResourceLoader.exists(path):
			return Visuals.sprite_at(path, 2.2)
	return Visuals.unit_sprite(type)

func has_kit() -> bool:
	return hero_kit != "" and Abilities.KITS.has(hero_kit)

func kit_ability_ids() -> Array:
	return Abilities.kit_abilities(hero_kit) if has_kit() else []

func cast_spell(spell_id: String, target_point: Vector3, target_unit: Node3D = null) -> bool:
	if not has_kit() or hp <= 0.0:
		return false
	var sp: Dictionary = Abilities.spell(spell_id)
	if sp.is_empty():
		return false
	var kit: Dictionary = Abilities.KITS[hero_kit]
	var owns: bool = spell_id in kit.get("spells", []) or spell_id == kit.get("ultimate", "")
	if not owns:
		return false
	if float(ability_cds.get(spell_id, 0.0)) > 0.0:
		return false
	var cost := float(sp.get("mana", 0.0))
	if mana < cost:
		return false
	var kind: String = sp.get("target", "self")
	var rng := float(sp.get("range", 0.0))
	if rng > 0.0 and (kind == "enemy" or kind == "point"):
		var cp: Vector3 = target_unit.global_position if (target_unit != null and is_instance_valid(target_unit)) else target_point
		if global_position.distance_to(cp) > rng:
			return false
	mana -= cost
	ability_cds[spell_id] = float(sp.get("cooldown", 0.0))
	var school := str(sp.get("school", ""))
	var center := _effect_center(kind, target_point, target_unit)
	var fx_parent := _fx_parent()
	if fx_parent != null:
		Fx.spell_vfx(fx_parent, school, spell_id, global_position, center,
			float(sp.get("radius", 0.0)), target_unit != null)
	_resolve_effects(sp, kind, target_point, target_unit)
	# Impact feel (combat impact pass): freeze the units a spell touched —
	# heavier for ultimates; self-only casts (shields/heals) never freeze.
	if arena != null:
		var froz: Array = [self]
		var sp_rad := float(sp.get("radius", 0.0))
		if sp_rad > 0.0:
			for oid in arena.units:
				var eu: Node3D = arena.units[oid]
				if eu == self or eu.side == side or eu.hp <= 0.0:
					continue
				if center.distance_to(eu.global_position) <= sp_rad:
					froz.append(eu)
		if target_unit != null and is_instance_valid(target_unit) \
				and not froz.has(target_unit):
			froz.append(target_unit)
		if froz.size() > 1:
			arena.request_hitstop(froz, arena.HITSTOP_HEAVY
					if spell_id == kit.get("ultimate", "") else arena.HITSTOP_LIGHT)
	if spell_id == kit.get("ultimate", ""):
		Fx.screen_flash(Fx.SCHOOL_COLORS.get(school, Color(1.0, 0.7, 0.4)))
	if arena != null:
		arena.world_sfx("cast_storm" if school == "surge" else "cast_frost",
				global_position, 0.0, 1.0)
	return true

func _fx_parent() -> Node:
	if arena != null and is_instance_valid(arena):
		return arena
	var p := get_parent()
	return p if p != null else null

func _resolve_effects(sp: Dictionary, kind: String, target_point: Vector3, target_unit: Node3D) -> void:
	var spell_radius := float(sp.get("radius", 0.0))
	for eff in sp.get("effects", []):
		var etype: String = eff.get("type", "")
		match etype:
			"damage":
				if target_unit != null and is_instance_valid(target_unit):
					target_unit.take_damage(float(eff.get("amount", 0.0)), "magic", side)
			"aoe_damage":
				var center := _effect_center(kind, target_point, target_unit)
				_aoe_damage(center, float(eff.get("radius", spell_radius)), float(eff.get("amount", 0.0)))
			"heal":
				var amt := float(eff.get("amount", 0.0))
				if target_unit != null and is_instance_valid(target_unit):
					target_unit.heal_units(amt)
					if arena:
						Fx.heal_burst(arena, target_unit.global_position)
				else:
					heal_units(amt)
					if arena:
						Fx.heal_burst(arena, global_position)
					Fx.damage_number(arena, global_position + Vector3.UP * 2.2,
						"+" + str(int(amt)), Color(0.4, 1.0, 0.5), 24)
				if arena != null:
					arena.world_sfx("heal", global_position, -4.0, 1.0, 0.1)
			"shield":
				grant_shield(float(eff.get("amount", 0.0)), float(eff.get("duration", 5.0)))
				Fx.shield_bubble(self, float(eff.get("duration", 5.0)))
				if arena != null:
					arena.world_sfx("shield", global_position, -4.0, 1.0, 0.1)
			"slow":
				var factor := float(eff.get("factor", 0.5))
				var dur := float(eff.get("duration", 3.0))
				if kind == "enemy" and target_unit != null and is_instance_valid(target_unit):
					target_unit.apply_slow(factor, dur)
				else:
					var aoe_center := _effect_center(kind, target_point, target_unit)
					_aoe_slow(aoe_center, float(eff.get("radius", spell_radius)), factor, dur)

func _effect_center(kind: String, target_point: Vector3, target_unit: Node3D) -> Vector3:
	if target_unit != null and is_instance_valid(target_unit):
		return target_unit.global_position
	if kind == "point":
		return target_point
	return global_position

func _aoe_damage(center: Vector3, radius: float, amount: float) -> void:
	if arena == null:
		return
	var victims: Array = []
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u == self or u.side == side or u.hp <= 0.0:
			continue
		if u.global_position.distance_to(center) <= radius:
			victims.append(u)
	for u in victims:
		u.take_damage(amount, "magic", side)

func _aoe_slow(center: Vector3, radius: float, factor: float, dur: float) -> void:
	if arena == null:
		return
	var targets: Array = []
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == side or u.hp <= 0.0:
			continue
		if u.global_position.distance_to(center) <= radius:
			targets.append(u)
	for u in targets:
		u.apply_slow(factor, dur)

func heal_units(amount: float) -> void:
	if hp <= 0.0:
		return
	hp = minf(max_hp, hp + amount)

func grant_shield(amount: float, duration: float) -> void:
	shield = maxf(shield, amount)
	shield_timer = maxf(shield_timer, duration)

func apply_slow(factor: float, dur: float) -> void:
	speed_mod = minf(speed_mod, factor)
	slow_timer = maxf(slow_timer, dur)

# ---------- orders ----------

# Soft separation: nearby units gently push apart instead of stacking into
# blobs (classic-RTS-style collision). Radii stay under melee attack range so
# fighting units are never pushed out of engagement.
const SEPARATE_DIST := 1.1
const SEPARATE_PUSH := 0.06

func _separate() -> void:
	if arena == null or hp <= 0.0:
		return
	# A unit under an explicit move order is committed to its formation slot;
	# pushing it sideways every frame is what made ordered groups drift and
	# jostle. Skip separation while moving (idle/combat units still separate).
	if _explicit_move:
		return
	var push := Vector3.ZERO
	var count := 0
	for oid in arena.units:
		if int(oid) == unit_id:
			continue
		var o: Node3D = arena.units[oid]
		if o == null or o.hp <= 0.0:
			continue
		var off: Vector3 = global_position - o.global_position
		off.y = 0
		var d := off.length()
		if d > 0.0001 and d < SEPARATE_DIST:
			push += (off / d) * (SEPARATE_DIST - d)
			count += 1
		elif d <= 0.0001:
			# Perfect stack: zero-length offset has no direction — fan out
			# deterministically by unit id (golden angle).
			var ang := float(unit_id) * 2.399963
			push += Vector3(cos(ang), 0, sin(ang)) * SEPARATE_DIST
			count += 1
	if count == 0:
		return
	var step := (push / float(count)).limit_length(SEPARATE_PUSH)
	global_position += step * get_physics_process_delta_time() * 60.0

## Solid walls (user 12-29): soldiers/heroes/workers never walk through a
## building — circle push-out against each footprint. Creeps keep marching
## their lane path (war waves are not pedestrians).
func _solid_buildings() -> void:
	if arena == null or hp <= 0.0:
		return
	if unit_type != "soldier" and unit_type != "hero" \
			and unit_type != "worker":
		return
	for bid in arena.buildings:
		var b: Node3D = arena.buildings[bid]
		if b == null or b.hp <= 0.0:
			continue
		var fp: Vector3 = b.nav_footprint()
		var rad: float = maxf(fp.x, fp.z) * 0.5 + SOLID_MARGIN
		var off: Vector3 = global_position - b.global_position
		off.y = 0
		var d := off.length()
		if d < rad and d > 0.001:
			global_position = b.global_position + (off / d) * rad


func set_move_target(t: Vector3) -> void:
	# Cancels combat and gathering; if carrying, head to the dropoff first.
	combat_target = null
	_explicit_move = true
	_stuck_t = 0.0
	_stuck_path = []
	if carrying > 0 and dropoff and is_instance_valid(dropoff):
		state = State.GO_DROPOFF
		_target = dropoff.global_position
	else:
		state = State.IDLE
		resource = null
		_target = t
	# Direct movement (classic-RTS feel): user playtest 12-29 — the A* detour read as
	# "go around to get there" and spoiled the point-and-go feel. Separation
	# handles unit spacing; creeps keep their lane march_path.
	_path = []
	_path_idx = 0

# Auto-reassignment: when the current resource depletes, pick the nearest
# live one (tree or mine) instead of standing idle (user playtest 12-29).
func _find_work() -> void:
	if arena == null or dropoff == null or not is_instance_valid(dropoff):
		return
	var best: Node3D = null
	var bd := 1e9
	for rid in arena.resources:
		var r: Node3D = arena.resources[rid]
		if r == null or not is_instance_valid(r):
			continue
		if r.get("amount") != null and float(r.amount) <= 0.0:
			continue
		var d: float = global_position.distance_to(r.global_position)
		if d < bd:
			bd = d
			best = r
	if best != null:
		set_gather_order(best, dropoff)

func set_gather_order(res: Node3D, drop: Node3D) -> void:
	combat_target = null
	_stuck_t = 0.0
	_stuck_path = []
	resource = res
	dropoff = drop
	if carrying > 0 and drop and is_instance_valid(drop):
		state = State.GO_DROPOFF
		_target = drop.global_position
	elif res and is_instance_valid(res):
		state = State.GO_RESOURCE
		_target = res.global_position
	else:
		state = State.IDLE

func set_attack_target(target: Node3D) -> void:
	combat_target = target
	_path = []

func set_attack_move(point: Vector3) -> void:
	combat_target = null
	_stuck_t = 0.0
	_stuck_path = []
	state = State.ATTACK_MOVE
	_target = point

func snap_to(pos: Vector3, ratio := 1.0) -> void:
	global_position = pos
	set_hp_ratio(ratio)

func set_selected(on: bool) -> void:
	if _selected_ring:
		var mat := _selected_ring.get_active_material(0) as StandardMaterial3D
		if mat:
			mat.albedo_color.a = 0.9 if on else 0.0

# ---------- damage ----------

func take_damage(amount: float, from_attack_type: String, attacker_side := -99,
		from_dir := Vector3.ZERO) -> void:
	if not sim_enabled or hp <= 0.0:
		return
	if attacker_side != -99:
		_attacker_side = attacker_side
	var rules := load("res://scripts/combat_rules.gd")
	var dmg: float = rules.final_damage(amount, from_attack_type, armor, armor_type)
	var absorbed := 0.0
	if shield > 0.0:
		absorbed = minf(shield, dmg)
		shield -= absorbed
		dmg -= absorbed
		if absorbed > 0.5 and arena:
			Fx.damage_number(arena, global_position + Vector3.UP * 2.5,
				str(int(absorbed)), Color(0.55, 0.85, 1.0), 20, from_dir,
				"%d|shield" % unit_id, absorbed)
	if arena != null and attacker_side != -99 and attacker_side != side:
		arena.note_damage(attacker_side, side, absorbed + dmg)
	if dmg > 0.5 and arena:
		Fx.damage_number(arena, global_position + Vector3.UP * 2.2,
			str(int(roundf(dmg))), Color.WHITE, 24, from_dir,
			"%d|hp" % unit_id, dmg)
		if dmg >= 30.0 or (unit_type == "hero" and dmg >= 15.0):
			Fx.add_shake(0.1, from_dir)
	_flash = 1.0
	hp -= dmg
	if hp <= 0.0:
		hp = 0.0
		if arena:
			arena.on_unit_died(unit_id, global_position)
		_die_visual()

func _die_visual() -> void:
	# Fade + sink out instead of popping (the sim already removed the unit).
	if arena != null:
		arena.world_sfx("death", global_position, 0.0, randf_range(0.9, 1.1), 0.12)
	var fx_parent := _fx_parent()
	if fx_parent != null:
		Fx.death_burst(fx_parent, global_position, _color)
		if unit_type == "hero":
			Fx.add_shake(0.35)
	_dying = true
	set_physics_process(false)
	if _shadow:
		_shadow.queue_free()
	if _selected_ring:
		_selected_ring.queue_free()
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "position:y", -0.25, 0.45).set_ease(Tween.EASE_IN)
	if _body is Sprite3D:
		tw.tween_property(_body, "modulate:a", 0.0, 0.45)
	elif _body3d:
		# 3D death: topple over instead of fading.
		tw.tween_property(_body, "rotation:z", 1.45, 0.5).set_ease(Tween.EASE_IN)
	tw.set_parallel(false)
	tw.tween_callback(queue_free)

# ---------- simulation ----------

func _physics_process(delta: float) -> void:
	# Hit-stop (combat impact): the clash partners freeze a few frames so the
	# blow has weight; the rest of the world keeps simulating.
	if arena != null and arena.unit_frozen(self):
		return
	_animate_visuals(delta)
	if not sim_enabled:
		return
	# Stuck-breaker tracking: moving states that stop moving for the window
	# accumulate; anything else resets the window.
	if state == State.GO_RESOURCE or state == State.GO_DROPOFF \
			or state == State.ATTACK_MOVE:
		if global_position.distance_squared_to(_stuck_last) < 0.0004:
			_stuck_t += delta
		else:
			# Moving again: reset the window. The re-path is NOT cleared here
			# — it must survive the first moving frame or the breaker
			# degrades to a one-off nudge (gate e8d0d1e review); the path
			# dies on waypoint exhaustion, arrival or a new order.
			_stuck_t = 0.0
			_stuck_last = global_position
	else:
		_stuck_last = global_position
		_stuck_t = 0.0
	_cooldown = maxf(0.0, _cooldown - delta)
	nova_cooldown = maxf(0.0, nova_cooldown - delta)
	heal_cooldown = maxf(0.0, heal_cooldown - delta)
	# Hero Arena resources / status timers.
	if hero_kit != "" and mana_max > 0.0:
		mana = minf(mana_max, mana + mana_regen * delta)
		for k in ability_cds.keys():
			ability_cds[k] = maxf(0.0, float(ability_cds[k]) - delta)
	if shield_timer > 0.0:
		shield_timer -= delta
		if shield_timer <= 0.0:
			shield = 0.0
	if slow_timer > 0.0:
		slow_timer -= delta
		if slow_timer <= 0.0:
			speed_mod = 1.0
	_separate()
	_solid_buildings()
	if arena != null:
		global_position.y = arena.terrain_height(global_position) \
				+ arena.road_lift_at(Vector2(global_position.x,
					global_position.z))

	# Combat takes priority when a valid target exists.
	if combat_target != null:
		if not is_instance_valid(combat_target) or combat_target.hp <= 0.0 \
				or combat_target.side == side:
			combat_target = null
			_windup = 0.0  # the pending swing dies with the target (no stale tell)
			if state == State.ATTACK:
				state = State.IDLE
				if unit_type == "creep":
					_target = _creep_resume_target()
		else:
			state = State.ATTACK
	# Creeps never chase beyond their leash.
	if unit_type == "creep" and state == State.ATTACK \
			and global_position.distance_to(leash_center) > leash_radius:
		combat_target = null
		_windup = 0.0
		state = State.IDLE
		_target = _creep_resume_target()
	if state == State.ATTACK and combat_target != null:
		_combat_step(delta)
		return

	match state:
		State.GO_RESOURCE:
			if _step_to(resource.global_position if is_instance_valid(resource) else _target, delta):
				if is_instance_valid(resource) and resource.amount > 0:
					state = State.GATHERING
					_gather_timer = GATHER_TIME
				else:
					resource = null
					_find_work()
					if resource == null:
						state = State.IDLE
		State.GATHERING:
			if not is_instance_valid(resource) or resource.amount <= 0:
				resource = null
				_find_work()
				if resource == null:
					state = State.IDLE
				return
			_gather_timer -= delta
			if _gather_timer <= 0.0:
				carrying = resource.harvest(TRIP_AMOUNT)
				carry_type = resource.resource_type
				_gather_timer = GATHER_TIME
				if dropoff and is_instance_valid(dropoff):
					state = State.GO_DROPOFF
					_target = dropoff.global_position
				else:
					state = State.IDLE
		State.GO_DROPOFF:
			# Solid walls stop the worker at the dropoff's rim: "arrived"
			# means at the wall, then a short deposit beat before the pay.
			var dpos: Vector3 = dropoff.global_position \
					if is_instance_valid(dropoff) else _target
			var dd: Vector3 = dpos - global_position
			dd.y = 0
			var reach := SOLID_MARGIN + 0.9
			if is_instance_valid(dropoff):
				var dfp: Vector3 = dropoff.nav_footprint()
				reach += maxf(dfp.x, dfp.z) * 0.5
			if dd.length() <= reach:
				if state != State.DEPOSITING:
					state = State.DEPOSITING
					_deposit_timer = DEPOSIT_TIME
					if _body3d:
						_lunge = 1.0
						_lunge_dir = dd.normalized() \
								if dd.length_squared() > 0.001 \
								else Vector3.FORWARD
					if arena != null:
						arena.world_sfx("gold", global_position,
								-6.0, 1.0, 0.05)
			else:
				_step_to(dpos, delta)
		State.DEPOSITING:
			_deposit_timer -= delta
			if _deposit_timer <= 0.0:
				if arena and is_instance_valid(dropoff):
					arena.deposit(self)
					Fx.impact(arena, global_position + Vector3.UP * 1.4,
							Color(1.0, 0.84, 0.3), 6)
				if is_instance_valid(resource) and resource.amount > 0:
					state = State.GO_RESOURCE
					_target = resource.global_position
				else:
					resource = null
					_find_work()
					if resource == null:
						state = State.IDLE
		State.ATTACK_MOVE:
			if _step_to(_target, delta):
				state = State.IDLE
		State.IDLE:
			# Squad escort: follow + defend the hero when idle (Model C).
			# An explicit move order wins until the soldier arrives.
			if not _explicit_move \
					and escort_leader != null and is_instance_valid(escort_leader) \
					and escort_leader.hp > 0.0 and combat_target == null:
				var lead_d: float = global_position.distance_to(escort_leader.global_position)
				if lead_d > ESCORT_FOLLOW_DIST:
					_target = escort_leader.global_position
				elif lead_d < ESCORT_STOP_DIST:
					_target = global_position
			if _step_to(_target, delta):
				_explicit_move = false  # order fulfilled — escort resumes
				# Lane march (M1): advance to the next waypoint on arrival.
				if march_idx < march_path.size():
					march_idx += 1
					if march_idx < march_path.size():
						_target = march_path[march_idx]
					else:
						march_path = []  # destination reached

## Creeps on a lane path resume their current waypoint after combat; the
## leash center is only the fallback for pathless creeps (camp guards).
func _creep_resume_target() -> Vector3:
	if march_idx < march_path.size():
		return march_path[march_idx]
	return leash_center

func _combat_step(delta: float) -> void:
	# The target may have been freed (death anim finished, or client-side
	# removal via transform replication) — drop stale targets instead of
	# dereferencing a freed object.
	if combat_target == null or not is_instance_valid(combat_target) \
			or combat_target.hp <= 0.0:
		combat_target = null
		_windup = 0.0
		return
	var d := global_position.distance_to(combat_target.global_position)
	# Buildings are solid: melee range is measured from the WALL, not the
	# center, and the approach ring sits outside the footprint (user 12-29).
	var is_bld: bool = combat_target.get("kind") != null
	var bld_rad := 0.0
	if is_bld:
		var fp: Vector3 = combat_target.nav_footprint()
		bld_rad = maxf(fp.x, fp.z) * 0.5
	if d - bld_rad > attack_range:
		_windup = 0.0  # target slipped away — the committed swing fizzles
		# Surround, not stack: approach a per-unit slot on a ring around the
		# target so attackers spread instead of pushing each other (user
		# playtest 12-29).
		var ang := float(unit_id) * 2.399963
		var ring := combat_target.global_position + Vector3(
				cos(ang), 0, sin(ang)) * (bld_rad + attack_range * 0.7)
		_step_to(ring, delta)
		return
	# Orbit: slide tangentially around the target so attackers CIRCLE it
	# instead of freezing on the near side (user playtest 12-29).
	if combat_target != null:
		var to_t := combat_target.global_position - global_position
		to_t.y = 0
		if to_t.length() > 0.01:
			var tang := Vector3(-to_t.z, 0.0, to_t.x).normalized()
			global_position += tang * _speed * 0.45 * delta
	if _cooldown <= 0.0 and _windup <= 0.0:
		# Wind-up telegraph (melee readability, backlog #2): commit the swing
		# with a brief visible wind-up; the blow lands WINDUP_TIME later so
		# the defender gets a readable tell. Cadence commits now (no DPS loss).
		_cooldown = attack_cooldown
		_windup = WINDUP_TIME
		if arena != null:
			# Swing layer (backlog #3): a quiet whoosh telegraphs the commit.
			arena.world_sfx("swing", global_position, -9.0,
					randf_range(0.95, 1.1), 0.04)
		return
	if _windup > 0.0:
		_windup -= delta
		if _windup > 0.0:
			return
		# --- the blow lands ---
		_attack_pulse = 1.0
		if _body3d:
			_lunge = 1.0
			var ld := combat_target.global_position - global_position
			ld.y = 0
			_lunge_dir = ld.normalized() if ld.length_squared() > 0.001 else Vector3.FORWARD
		var dmg := attack_damage * randf_range(0.8, 1.2)
		if arena != null:
			# Layered impact (backlog #3): heavy blows get the low-band variant.
			arena.world_sfx("hit_heavy" if dmg >= 40.0 else "hit",
					global_position, -6.0, randf_range(0.9, 1.15), 0.05)
		if arena:
			Fx.melee_clash(arena, global_position, combat_target.global_position)
		var hit_dir := combat_target.global_position - global_position
		hit_dir.y = 0.0
		if combat_target.has_method("take_damage"):
			combat_target.take_damage(dmg, attack_type, side, hit_dir)
		# Combat-scale feedback: spark density scales with hit strength.
		if arena != null and is_instance_valid(combat_target):
			var tier := 6 if dmg < 20.0 else (10 if dmg < 40.0 else 14)
			# Against a building the sparks land on the WALL facing the
			# attacker, not at the footprint center.
			var spark_at := combat_target.global_position + Vector3.UP
			if is_bld:
				var to_wall := global_position - combat_target.global_position
				to_wall.y = 0
				if to_wall.length_squared() > 0.001:
					spark_at = combat_target.global_position \
							+ to_wall.normalized() * (bld_rad + 0.2) \
							+ Vector3.UP * 1.2
			Fx.impact(arena, spark_at, Color(1.0, 0.9, 0.6), tier)
			# Impact feel (combat impact pass): freeze the clash partners a
			# few frames and shake along the swing direction.
			arena.request_hitstop([self, combat_target], arena.HITSTOP_LIGHT)
			Fx.add_shake(0.05, hit_dir)
			# Clash spacing (backlog #2): micro knockback opens a gap at the
			# moment of impact, so a 4-way melee reads as individual duels.
			# Buildings never move — only units get shoved.
			if combat_target.hp > 0.0 and hit_dir.length_squared() > 0.001 \
					and combat_target.get("unit_type") != null:
				combat_target.global_position += hit_dir.normalized() * 0.3
		# Hero cleave: splash half damage to nearby enemies of the target.
		if unit_type == "hero" and arena != null:
			var tp: Vector3 = combat_target.global_position
			var splash: Array = []
			for oid in arena.units:
				var e: Node3D = arena.units[oid]
				if e == combat_target or e.side == side or e.hp <= 0.0:
					continue
				if tp.distance_to(e.global_position) <= CLEAVE_RADIUS:
					splash.append(e)
			for e in splash:
				e.take_damage(dmg * CLEAVE_FRACTION, attack_type, side, hit_dir)
			if not splash.is_empty():
				arena.request_hitstop(splash, arena.HITSTOP_LIGHT)

func _step_to(target: Vector3, delta: float) -> bool:
	# Stuck breaker: after STUCK_BREAK_S of no movement in a moving state the
	# unit re-paths around statics on the nav grid (12-31 report: "worker is
	# stuck" — tangential steering can orbit a wall head-on and pull/push
	# equilibriums freeze a mover solid).
	if _stuck_t >= STUCK_BREAK_S and arena != null:
		if _stuck_path.is_empty():
			_stuck_path = arena.nav_path(global_position, target)
			if _stuck_path.is_empty():
				_stuck_t = 0.0   # fully walled in: behave as before
		elif Vector2(_stuck_path[0].x - global_position.x,
				_stuck_path[0].z - global_position.z).length() < 0.6:
			_stuck_path.remove_at(0)
	if not _stuck_path.is_empty():
		target = _stuck_path[0]
	var to := target - global_position
	to.y = 0
	if to.length_squared() <= ARRIVE_DIST_SQ:
		_stuck_path = []
		return true
	var dir := _steer_around(to.normalized(), to)
	global_position += dir * _speed * speed_mod * delta
	return false

## Probe the next step; when a building footprint blocks it, slide around
## the wall toward the target side instead of stalling head-on (the hard
## push-out in _solid_buildings guarantees we never actually enter).
func _steer_around(step: Vector3, to: Vector3) -> Vector3:
	if arena == null:
		return step
	if unit_type != "soldier" and unit_type != "hero" \
			and unit_type != "worker":
		return step
	for bid in arena.buildings:
		var b: Node3D = arena.buildings[bid]
		if b == null or b.hp <= 0.0:
			continue
		var fp: Vector3 = b.nav_footprint()
		var rad: float = maxf(fp.x, fp.z) * 0.5 + SOLID_MARGIN
		var probe: Vector3 = global_position + step * 0.7
		var off: Vector3 = probe - b.global_position
		off.y = 0
		if off.length() < rad:
			var tang := Vector3(-off.z, 0, off.x)
			if tang.dot(to) < 0:
				tang = -tang
			return tang
	return step

# ---------- visuals: sprite-sheet animation, then procedural fallback ----------

const RIG_EXTRA_CLIPS := [
	["res://art/models3d/rigs/hero_idle.glb", "Idle", "idle"],
	["res://art/models3d/rigs/hero_run.glb", "Running", "walk"],
	["res://art/models3d/rigs/hero_attack.glb", "Attack", "attack"],
]

## Mixamo ships one FBX per clip; each converted GLB carries mesh+rig+one
## animation. Pull the extra animations into the body player's library so a
## single skeleton drives walk/idle/attack.
func _merge_rig_clips(ap: AnimationPlayer) -> void:
	var lib := ap.get_animation_library("")
	for entry in RIG_EXTRA_CLIPS:
		var pk: Variant = load(str(entry[0]))
		if not (pk is PackedScene):
			continue
		var inst: Node = (pk as PackedScene).instantiate()
		var ep := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ep == null or ep.get_animation_list().is_empty():
			inst.queue_free()
			continue
		var src: Animation = ep.get_animation(ep.get_animation_list()[0])
		var clip_name := str(entry[1])
		if lib.has_animation(clip_name):
			lib.remove_animation(clip_name)
		lib.add_animation(clip_name, src.duplicate())
		inst.queue_free()
		var state := str(entry[2])
		if state == "walk" and _anim_clips.has("walk"):
			continue  # prefer the body's own Walking clip
		_anim_clips[state] = clip_name

func _wire_anim_clips(ap: AnimationPlayer) -> void:
	# Map clip names (Mixamo/TRELLIS conventions) to our three states.
	for name in ap.get_animation_list():
		var lower := name.to_lower()
		var anim := ap.get_animation(name)
		var state := ""
		if "walk" in lower or "run" in lower:
			state = "walk"
			anim.loop_mode = Animation.LOOP_LINEAR
		elif "idle" in lower:
			state = "idle"
			anim.loop_mode = Animation.LOOP_LINEAR
		elif "attack" in lower or "slash" in lower or "swing" in lower \
				or "melee" in lower or "cast" in lower:
			state = "attack"
		if state != "" and not _anim_clips.has(state):
			_anim_clips[state] = name

func _desired_anim(moving: bool) -> String:
	if state == State.ATTACK and combat_target != null \
			and global_position.distance_to(combat_target.global_position) <= attack_range:
		return "attack"
	if moving:
		return "walk"
	return "idle"

# Plays the sprite-sheet animation for the current state. Returns true when a
# sheet is driving the body (caller then skips the procedural bob).
func _update_sprite_anim(delta: float, moving: bool) -> bool:
	var want := _desired_anim(moving)
	if _anim_player != null and _anim_clips.has(want):
		if _anim_name != want:
			_anim_name = want
			_anim_player.play(_anim_clips[want])
		return true
	if not (_body is Sprite3D):
		return false
	var spr := _body as Sprite3D
	# Kit heroes use their kit-specific sheet (placeholder pairing until the
	# Phase 1 art pass: orr/vess ride hero_frost, ninth/veil ride hero_storm).
	var atype := unit_type
	if atype == "hero" and hero_kit != "":
		atype = "hero_storm" if (hero_kit == "ninth" or hero_kit == "veil") else "hero_frost"
	var def: Dictionary = UnitAnimations.get_anim(atype, want)
	if def.is_empty():
		_anim_name = ""
		return false
	if _anim_name != want:
		var tex: Texture2D = null
		if def.has("texture"):
			tex = def.texture
		elif def.has("sheet"):
			tex = load(def.get("sheet", ""))
		if tex == null:
			_anim_name = ""
			return false
		spr.texture = tex
		spr.hframes = int(def.get("frames", 1))
		spr.vframes = 1
		spr.frame = 0
		# Sheets are 256px tall while static art is 1024px: recompute the
		# world scale or the sheet renders at a quarter height.
		if spr.has_meta("world_h"):
			spr.pixel_size = float(spr.get_meta("world_h")) / float(tex.get_height())
		_anim_name = want
		_anim_frames = spr.hframes
		_anim_fps = float(def.get("fps", 8.0))
		_anim_loop = bool(def.get("loop", true))
		_anim_frame = 0
		_anim_timer = 0.0
	if _anim_frames > 1:
		_anim_timer += delta
		var frame_dur := 1.0 / maxf(_anim_fps, 0.01)
		while _anim_timer >= frame_dur:
			_anim_timer -= frame_dur
			_anim_frame += 1
			if _anim_frame >= _anim_frames:
				_anim_frame = 0 if _anim_loop else _anim_frames - 1
		spr.frame = _anim_frame
	return true

func _animate_visuals(delta: float) -> void:
	if _dying or _body == null:
		return
	# Hit-flash + slow tint (applies to both procedural and sheet animation).
	if _body is Sprite3D:
		if _flash > 0.0:
			_flash = maxf(0.0, _flash - delta * 7.0)
		# Compose ON TOP of the stored team tint (not overwrite it).
		var mod := _sprite_tint
		if speed_mod < 0.999:
			mod = mod.lerp(Color(0.62, 0.78, 1.0), 0.55)
		if _flash > 0.0:
			mod = mod.lerp(Color.WHITE, _flash)
		if _windup > 0.0:
			# Wind-up tell (melee readability): a warm flash that fades as the
			# swing approaches — brightest at commit, gone at impact.
			mod = mod.lerp(Color(1.0, 0.88, 0.45),
					0.55 * clampf(_windup / WINDUP_TIME, 0.0, 1.0))
		(_body as Sprite3D).modulate = mod
	var prev := _last_pos
	_last_pos = global_position
	var dpos := global_position - prev
	var walking := dpos.length_squared() > 0.000001
	if _body3d and walking:
		# Face the direction of travel (3D models have a real front).
		var target_yaw := atan2(dpos.x, dpos.z)
		_body.rotation.y = lerp_angle(_body.rotation.y, target_yaw,
			clampf(10.0 * delta, 0.0, 1.0))
		# Stride: roll side-to-side + slight forward lean while moving.
		_stride_phase += delta * 9.0
		_body.rotation.z = sin(_stride_phase) * 0.05
		_body.rotation.x = lerp(_body.rotation.x, -0.07,
				clampf(8.0 * delta, 0.0, 1.0))
	if _body3d and _lunge > 0.0:
		# Attack lunge: lean the whole model into the strike (anchored to home).
		_lunge = maxf(0.0, _lunge - delta * 4.0)
		_body.position.x = _body_home.x + _lunge_dir.x * _lunge * 0.22
		_body.position.z = _body_home.z + _lunge_dir.z * _lunge * 0.22
	# Facing: the sheet art faces LEFT, so mirror the sprite only while
	# travelling RIGHT (user playtest 12-26: with the old condition the hero
	# walked around with its back to where it was going). Runs BEFORE the
	# sprite-anim early return so sprites actually flip.
	if absf(dpos.x) > 0.0004 and _body is Sprite3D:
		(_body as Sprite3D).flip_h = dpos.x > 0.0
	if _update_sprite_anim(delta, walking):
		return  # sprite-sheet animation drives the body; skip procedural motion
	if walking:
		_anim_phase += delta * 9.0
		_body.position.y = _body_base_y + absf(sin(_anim_phase)) * 0.13
	else:
		_idle_phase += delta * 2.2
		_body.position.y = _body_base_y + absf(sin(_idle_phase)) * 0.02
	if _attack_pulse > 0.0:
		_attack_pulse = maxf(0.0, _attack_pulse - delta * 3.5)
		_body.scale = _vis_base_scale * (1.0 + _attack_pulse * 0.16)
	elif walking:
		# Walk squash & stretch (vertical, synced to the bob): the body
		# compresses as the step lands and elongates at the top — subtle
		# weight so a sheetless unit never reads as a rigid cardboard card
		# (user playtest 12-28). x/z hold the base visual scale (the
		# ground_units_test locks the 1.2x footprint on x).
		var b := absf(sin(_anim_phase))
		_body.scale = Vector3(_vis_base_scale.x,
				_vis_base_scale.y * (0.94 + b * 0.10), _vis_base_scale.z)
	else:
		# Idle breathing so standing units are never statues.
		_body.scale = _vis_base_scale * (1.0 + sin(_idle_phase) * 0.012)