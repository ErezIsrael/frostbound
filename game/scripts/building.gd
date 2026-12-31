extends Node3D
## A building: town hall (trains workers, dropoff), farm (+food), barracks
## (trains soldiers), tower (attacks enemies), blacksmith (upgrades).
## Buildings have HP; towers fight back. They do not move.

const Visuals := preload("res://scripts/visuals.gd")

var building_id := -1
var side := -1
var kind := "townhall"   # "townhall" | "farm" | "barracks" | "tower" | "blacksmith"
var arena: Node3D = null
var sim_enabled := false

# Combat
var hp := 150.0
var max_hp := 150.0
var armor := 0.0
var armor_type := "fortified"

# Tower combat stats
var attack_damage := 0.0
var attack_range := 0.0
var attack_cooldown := 1.2
var attack_type := "pierce"
var _cooldown := 0.0
var _beam_timer := 0.0
var _beam: MeshInstance3D

# Construction (user 12-28: structures must be BUILT, not pop in — the
# playtest wanted workers raising buildings). While under construction a
# building is fragile, rises out of the ground inside a scaffold, and is
# inert (no tower fire / no training) until the build timer — accelerated
# by nearby workers — completes.
var under_construction := false
var build_progress := 0.0
var build_time := 7.0
var build_bonus := 0.0
var _scaffold: Node3D = null

const STATS := {
	"townhall": {"hp": 500.0, "armor": 5.0},
	"farm": {"hp": 220.0, "armor": 0.0},
	"barracks": {"hp": 350.0, "armor": 2.0},
	"tower": {"hp": 250.0, "armor": 4.0},
	"blacksmith": {"hp": 300.0, "armor": 3.0},
	"altar": {"hp": 400.0, "armor": 4.0},
}

const SIZES := {
	"townhall": Vector3(6, 3.5, 6),
	"farm": Vector3(3, 2.2, 3),
	# 12-31 report fix: the barracks GLB is a sprawling compound (~10 m
	# across) — the old 5 m footprint let soldiers stand visually inside
	# the walls (push radius is max(fp)*0.5 + margin).
	"barracks": Vector3(10, 3, 10),
	"tower": Vector3(2.5, 4.5, 2.5),
	"blacksmith": Vector3(4, 2.8, 4),
	"altar": Vector3(4.5, 3.2, 4.5),
}

const TOWER_STATS := {"damage": 15.0, "range": 11.0, "cooldown": 1.2}

func nav_footprint() -> Vector3:
	return SIZES.get(kind, Vector3(3, 2, 3))

func setup(b_side: int, b_kind: String, b_id: int) -> void:
	side = b_side
	kind = b_kind
	building_id = b_id

	var s: Dictionary = STATS.get(kind, {"hp": 150.0, "armor": 0.0})
	max_hp = s.hp
	hp = max_hp
	armor = s.armor

	if kind == "tower":
		attack_damage = TOWER_STATS.damage
		attack_range = TOWER_STATS.range
		attack_cooldown = TOWER_STATS.cooldown
		_make_beam()

	var side_color := Color(0.2, 0.4, 0.9) if side == 0 else Color(0.9, 0.3, 0.2)
	var top_y := 2.0
	var b3d: Node3D = Visuals.building_model3d(kind)
	if b3d != null:
		add_child(b3d)
		top_y = Visuals.building_height(kind)
		Visuals.normalize_model3d(b3d, top_y)
		for mi in Visuals._mesh_instances(b3d):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if side >= 0:
			Visuals.tint_model(b3d, side_color, 0.22)
	else:
		var spr := Visuals.building_sprite(kind)
		if spr != null:
			add_child(spr)
			spr.modulate = Color(1, 1, 1).lerp(side_color, 0.40)
			top_y = Visuals.building_height(kind)
		else:
			# No art for this kind — keep the placeholder box.
			var mesh := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = SIZES.get(kind, Vector3(3, 2, 3))
			mesh.mesh = box
			var mat := StandardMaterial3D.new()
			var base := Color(0.55, 0.5, 0.45)
			match kind:
				"townhall": base = Color(0.7, 0.65, 0.55)
				"tower": base = Color(0.45, 0.45, 0.5)
				"blacksmith": base = Color(0.5, 0.42, 0.35)
				"barracks": base = Color(0.6, 0.52, 0.45)
				"altar": base = Color(0.62, 0.58, 0.72)
			mat.albedo_color = base if side == 0 else base.lerp(Color(0.6, 0.2, 0.2), 0.35)
			mesh.material_override = mat
			mesh.position = Vector3(0, box.size.y / 2.0, 0)
			add_child(mesh)
			top_y = box.size.y

	# Side banner: pole + colored flag so teams read at RTS distance.
	var pole := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.1
	cyl.bottom_radius = 0.1
	cyl.height = 3.0
	pole.mesh = cyl
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = side_color
	pole.material_override = pmat
	pole.position = Vector3(0, top_y + 1.5, 0)
	add_child(pole)
	var flag := MeshInstance3D.new()
	var fbox := BoxMesh.new()
	fbox.size = Vector3(1.5, 0.8, 0.06)
	flag.mesh = fbox
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = side_color
	flag.material_override = fmat
	flag.position = Vector3(0.8, top_y + 2.6, 0)
	add_child(flag)

	# Soft blob shadow under the footprint.
	var shadow := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	shadow.mesh = sm
	var shmat := StandardMaterial3D.new()
	shmat.albedo_color = Color(0, 0, 0, 0.3)
	shmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow.material_override = shmat
	var foot: Vector3 = SIZES.get(kind, Vector3(3, 2, 3))
	shadow.scale = Vector3(foot.x * 1.15, 0.06, foot.z * 1.15)
	shadow.position = Vector3(0, 0.02, 0)
	add_child(shadow)

const BUILD_TIMES := {
	"farm": 5.0, "barracks": 8.0, "tower": 8.0,
	"blacksmith": 8.0, "altar": 10.0,
}

## Begin the construction phase: fragile, sunken, scaffolded until done.
func begin_construction() -> void:
	if under_construction:
		return
	under_construction = true
	build_progress = 0.0
	build_time = float(BUILD_TIMES.get(kind, 7.0))
	hp = max_hp * 0.35
	scale = Vector3(0.3, 0.3, 0.3)
	_make_scaffold()

func _tick_construction(delta: float) -> void:
	if not under_construction:
		return
	build_progress += (1.0 / maxf(build_time, 0.1) + build_bonus) * delta
	var s := lerpf(0.3, 1.0, clampf(build_progress, 0.0, 1.0))
	scale = Vector3(s, s, s)
	if build_progress >= 1.0:
		finish_construction()

## Complete the build: full HP, full size, scaffold gone, functional.
func finish_construction() -> void:
	if not under_construction:
		return
	under_construction = false
	build_progress = 1.0
	hp = max_hp
	scale = Vector3.ONE
	if _scaffold != null and is_instance_valid(_scaffold):
		_scaffold.queue_free()
	_scaffold = null
	if arena != null:
		Fx.impact(arena, global_position + Vector3.UP * 1.5,
				Color(0.85, 0.8, 0.65), 8)
		arena.world_sfx("building_hit", global_position, -4.0, 1.05, 0.12)

func _make_scaffold() -> void:
	_scaffold = Node3D.new()
	add_child(_scaffold)
	var foot: Vector3 = SIZES.get(kind, Vector3(3, 2, 3))
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.46, 0.37, 0.25)
	wood.roughness = 1.0
	var h := foot.y + 1.6
	for i in 4:
		var pole := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.09
		cyl.bottom_radius = 0.11
		cyl.height = h
		cyl.radial_segments = 6
		pole.mesh = cyl
		pole.material_override = wood
		var sx := 1.0 if (i == 0 or i == 1) else -1.0
		var sz := 1.0 if (i == 0 or i == 2) else -1.0
		pole.position = Vector3(sx * foot.x * 0.55, h * 0.5,
				sz * foot.z * 0.55)
		_scaffold.add_child(pole)

func _make_beam() -> void:
	_beam = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.08, 0.08, 1.0)
	_beam.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.9, 0.3, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam.material_override = mat
	_beam.visible = false
	add_child(_beam)

func take_damage(amount: float, from_attack_type: String, attacker_side := -99,
		from_dir := Vector3.ZERO) -> void:
	if hp <= 0.0:
		return
	var rules := load("res://scripts/combat_rules.gd")
	var dmg: float = rules.final_damage(amount, from_attack_type, armor, armor_type)
	hp -= dmg
	if arena:
		Fx.damage_number(arena, global_position + Vector3.UP * 3.2,
			str(int(roundf(dmg))), Color(1.0, 0.75, 0.5), 22, from_dir,
			"b%d|hp" % building_id, dmg)
		Fx.impact(arena, global_position + Vector3.UP * randf_range(1.0, 2.5),
			Color(1.0, 0.8, 0.5), 4)
		if dmg >= 25.0:
			Fx.add_shake(0.12, from_dir)
		if arena != null:
			arena.world_sfx("building_hit", global_position, -6.0, randf_range(0.9, 1.1), 0.1)
	if hp <= 0.0:
		hp = 0.0
		if arena:
			arena.on_building_died(building_id)
		_die_visual()

func _die_visual() -> void:
	# Fade the building out instead of popping it — with debris and a shake.
	if arena:
		Fx.building_debris(arena, global_position, Color(0.6, 0.55, 0.5))
		Fx.add_shake(0.5)
	set_physics_process(false)
	var tw := create_tween()
	tw.set_parallel(true)
	for c in get_children():
		if c is Sprite3D:
			tw.tween_property(c, "modulate:a", 0.0, 0.5)
		elif c is MeshInstance3D:
			var m := (c as MeshInstance3D).get_active_material(0) as StandardMaterial3D
			if m:
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				tw.tween_property(m, "albedo_color:a", 0.0, 0.5)
	tw.set_parallel(false)
	tw.tween_callback(queue_free)

func _physics_process(delta: float) -> void:
	if hp <= 0.0:
		return
	if under_construction:
		return  # inert while raising; the arena ticks the build timer
	if not sim_enabled or kind != "tower":
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	if _beam_timer > 0.0:
		_beam_timer -= delta
		if _beam_timer <= 0.0 and _beam:
			_beam.visible = false
	if _cooldown > 0.0 or arena == null:
		return
	# Fire at the nearest enemy unit in range.
	var best: Node3D = null
	var best_d := attack_range * attack_range
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == side or u.hp <= 0.0 or not u.visible:
			continue
		var d: float = global_position.distance_squared_to(u.global_position)
		if d < best_d:
			best_d = d
			best = u
	if best == null:
		return
	_cooldown = attack_cooldown
	best.take_damage(attack_damage * randf_range(0.85, 1.15), attack_type, side)
	_show_beam(best.global_position + Vector3(0, 1.0, 0))
	if arena:
		Fx.impact(arena, best.global_position + Vector3.UP, Color(1.0, 0.9, 0.3), 5)

func _show_beam(target_pos: Vector3) -> void:
	if _beam == null:
		return
	var from := global_position + Vector3(0, 4.0, 0)
	var to := target_pos
	var mid := (from + to) / 2.0
	_beam.global_position = mid
	_beam.look_at(to)
	_beam.scale = Vector3(1, 1, from.distance_to(to))
	_beam.visible = true
	_beam_timer = 0.12