extends Node
## Fx: the presentation layer's engine room. Autoload.
## Screen shake, floating damage numbers, impact sparks, lightning bolts,
## expanding rings, death/destruction bursts, per-school spell VFX, shield
## bubbles, heal sparkles. Every effect is code-built (no asset deps),
## short-lived, and self-freeing; all spawners are null-safe so headless
## tests and client machines never crash on a missing parent.

const SCHOOL_COLORS := {
	"stasis": Color(0.62, 0.55, 1.0),
	"surge": Color(0.45, 0.9, 1.0),
	"ember": Color(1.0, 0.55, 0.2),
	"biomass": Color(0.55, 1.0, 0.5),
	"void": Color(0.72, 0.42, 1.0),
	"radiance": Color(1.0, 0.95, 0.7),
}

## R5 zone-aware atmosphere: the ambient particle field takes on the colour
## of the biome it drifts through (same smooth bilinear quadrant blend as
## Terrain.zone_tint), so cool NW reads ice-blue, warm NE gold, lush SW
## teal-green, ashen SE tan — the air matches the ground (R1).
static func zone_ambient_tint(x: float, z: float, summer: bool) -> Color:
	var u := clampf(x / 60.0, -1.0, 1.0) * 0.5 + 0.5
	var v := clampf(z / 60.0, -1.0, 1.0) * 0.5 + 0.5
	var nw: Color
	var ne: Color
	var sw: Color
	var se: Color
	if summer:
		nw = Color(0.70, 0.85, 1.00)  # cool ice-blue
		ne = Color(1.00, 0.86, 0.55)  # warm gold
		sw = Color(0.62, 1.00, 0.80)  # lush teal-green
		se = Color(0.86, 0.80, 0.68)  # ashen tan
	else:
		nw = Color(0.72, 0.84, 1.00)
		ne = Color(0.95, 0.88, 0.72)
		sw = Color(0.70, 0.92, 0.88)
		se = Color(0.84, 0.85, 0.90)
	return nw.lerp(ne, u).lerp(sw.lerp(se, u), v)

var _shake := 0.0          # current screen-shake energy, 0..1
var _shake_dir := Vector3.ZERO     # directional bias (zero = omni) — combat impact
# Accessibility (advisor): user-facing shake strength (0 = fully off) and a
# reduce-flashing switch that dims full-screen flashes.
var shake_scale := 1.0
var reduce_flashing := false
var _recent_nums: Array = []       # recent damage-number spawns [{"pos": Vector3, "t": float}] for spread
var _dmg_stacks := {}              # stack_key -> {"node": Label3D, "tween": Tween, "total": float, "t": float}
const STACK_WINDOW := 0.5          # seconds; same-key hits inside this window merge
var _flash_layer: CanvasLayer
var _flash_rect: ColorRect


## Brief full-screen tint flash (ultimate casts, chunk 3 light anchors):
## a 2D ColorRect faded out over ~0.6 s. Size is re-read at fire time so
## window resizes never leave a stale rect.
func screen_flash(color: Color, peak := 0.32) -> void:
	if reduce_flashing:
		peak *= 0.35
	if _flash_layer == null:
		_flash_layer = CanvasLayer.new()
		_flash_layer.layer = 60
		add_child(_flash_layer)
		_flash_rect = ColorRect.new()
		_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_flash_layer.add_child(_flash_rect)
	var vp := get_viewport()
	if vp != null:
		_flash_rect.position = Vector2.ZERO
		_flash_rect.size = vp.get_visible_rect().size
	_flash_rect.color = Color(color.r, color.g, color.b, peak)
	var tw := create_tween()
	tw.tween_property(_flash_rect, "color:a", 0.0, 0.6)
const SHAKE_MAX := 1.0
const SHAKE_DECAY := 2.4   # energy per second

# Shared meshes (created once, reused by every effect instance).
static var _box_mesh: BoxMesh
static var _sphere_mesh: SphereMesh

static func _unit_box() -> BoxMesh:
	if _box_mesh == null:
		_box_mesh = BoxMesh.new()
		_box_mesh.size = Vector3(1, 1, 1)
	return _box_mesh

static func _unit_sphere() -> SphereMesh:
	if _sphere_mesh == null:
		_sphere_mesh = SphereMesh.new()
		_sphere_mesh.radius = 1.0
		_sphere_mesh.height = 2.0
		_sphere_mesh.radial_segments = 12
		_sphere_mesh.rings = 8
	return _sphere_mesh

func _process(delta: float) -> void:
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * SHAKE_DECAY)
		if _shake <= 0.001:
			_shake_dir = Vector3.ZERO
	for i in range(_recent_nums.size() - 1, -1, -1):
		var rn: Dictionary = _recent_nums[i]
		rn["t"] = float(rn["t"]) - delta
		if float(rn["t"]) <= 0.0:
			_recent_nums.remove_at(i)
	for sid in _dmg_stacks.keys():
		var st: Dictionary = _dmg_stacks[sid]
		st["t"] = float(st["t"]) - delta
		if float(st["t"]) <= 0.0 or not is_instance_valid(st["node"]):
			_dmg_stacks.erase(sid)
	_ambient_update(delta)

# ---------------------------------------------------------------- shake

# ---------------------------------------------------------------- ambient layer (P9)

var _ambient := {}
var _ambient_t := 0.0


## Per-theme ambient particle layer (summer petals / winter frost motes):
## small quads drifting in a camera-centred volume. Additive/alpha effect
## quads are the proven target-GL channel; no shaders, no GPU particles.
func start_ambient_fx(theme: String, cam: Node3D) -> void:
	if _ambient.has("root"):
		(_ambient["root"] as Node3D).queue_free()
	var root := Node3D.new()
	root.name = "ambient_fx"
	add_child(root)
	var summer := theme == "summer"
	var tex: Texture2D = load("res://art/fx/petal.png" if summer
			else "res://art/fx/mote.png")
	var count := 36 if summer else 28
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 if summer else 4343
	var parts: Array = []
	for i in count:
		var q := MeshInstance3D.new()
		q.mesh = QuadMesh.new()
		(q.mesh as QuadMesh).size = Vector2(0.22, 0.22) if summer else Vector2(0.3, 0.3)
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = tex
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if summer:
			mat.albedo_color = Color(1.0, 0.75, 0.85, 0.85)
		else:
			mat.albedo_color = Color(0.85, 0.88, 0.95, 0.5)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		q.material_override = mat
		q.position = Vector3(rng.randf_range(-30, 30),
				rng.randf_range(0.5, 10), rng.randf_range(-30, 30))
		root.add_child(q)
		parts.append({"n": q, "ph": rng.randf_range(0.0, TAU),
				"base": mat.albedo_color})
	_ambient = {"root": root, "parts": parts, "cam": cam, "summer": summer}


func _ambient_update(delta: float) -> void:
	if not _ambient.has("root") or not is_instance_valid(_ambient["root"]):
		return
	_ambient_t += delta
	var root: Node3D = _ambient["root"]
	# The camera belongs to the arena tree — it dies with the match; check
	# validity BEFORE assigning (a freed reference throws on assignment).
	if _ambient.has("cam") and _ambient["cam"] != null \
			and is_instance_valid(_ambient["cam"]):
		var cam: Node3D = _ambient["cam"]
		root.global_position = cam.global_position
	var summer: bool = _ambient["summer"]
	for part in _ambient["parts"]:
		if not is_instance_valid(part["n"]):
			continue
		var n: Node3D = part["n"]
		var ph: float = part["ph"]
		# R5 zone-aware atmosphere: tint the particle toward the biome colour
		# it is drifting through (world = camera-following root + local pos).
		var world := root.global_position + n.position
		var tint := zone_ambient_tint(world.x, world.z, summer)
		var b: Color = part["base"]
		var pmat := (n as MeshInstance3D).material_override as StandardMaterial3D
		if pmat != null:
			pmat.albedo_color = Color(lerpf(b.r, tint.r, 0.55),
					lerpf(b.g, tint.g, 0.55), lerpf(b.b, tint.b, 0.55), b.a)
		if summer:
			n.position.y -= delta * 0.55
			n.position.x += sin(_ambient_t * 0.8 + ph) * delta * 0.7
			n.position.z += cos(_ambient_t * 0.6 + ph) * delta * 0.5
			if n.position.y < 0.3:
				n.position.y = 10.0
		else:
			n.position.x += sin(_ambient_t * 0.4 + ph) * delta * 0.25
			n.position.z += cos(_ambient_t * 0.35 + ph) * delta * 0.25
			n.position.y += sin(_ambient_t * 0.5 + ph) * delta * 0.12
		if n.position.x > 30.0 or n.position.x < -30.0:
			n.position.x = -signf(n.position.x) * 30.0
		if n.position.z > 30.0 or n.position.z < -30.0:
			n.position.z = -signf(n.position.z) * 30.0
		if n.position.y > 11.0:
			n.position.y = 0.5

# ---------------------------------------------------------------- shake

func add_shake(amount: float, dir := Vector3.ZERO) -> void:
	_shake = clampf(_shake + amount, 0.0, SHAKE_MAX)
	if dir.length_squared() > 0.001:
		_shake_dir = dir.normalized()

func camera_offset() -> Vector3:
	if _shake <= 0.001:
		_shake_dir = Vector3.ZERO
		return Vector3.ZERO
	var s := _shake * _shake * 0.45 * shake_scale  # quadratic; scaled by user shake strength
	var jitter := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0) * 0.5,
		randf_range(-1.0, 1.0))
	if _shake_dir.length_squared() > 0.001:
		# Directional (combat impact): bias along the attack direction, keep
		# the jitter modest so the blow reads as coming from somewhere.
		return (_shake_dir * 0.7 + jitter * 0.5) * s
	return jitter * s

# ---------------------------------------------------------------- helpers

static func _mat(color: Color, emissive := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emissive:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 1.6
	return m

static func _spark(parent: Node, pos: Vector3, color: Color,
		vel: Vector3, size: float, dur: float, delay := 0.0) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _unit_box()
	mi.material_override = _mat(color, true)
	mi.scale = Vector3.ONE * size
	parent.add_child(mi)
	mi.global_position = pos
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(mi, "global_position", pos + vel, dur)
	# MeshInstance3D has no modulate — fade the (per-spark) material instead.
	tw.parallel().tween_property(mi.material_override, "albedo_color:a", 0.0, dur)
	tw.tween_callback(mi.queue_free)

# ---------------------------------------------------------------- damage numbers

func damage_number(parent: Node, pos: Vector3, text: String,
		color := Color.WHITE, font_size := 26, dir := Vector3.ZERO,
		stack_key := "", stack_value := 0.0) -> Label3D:
	if parent == null or not is_instance_valid(parent):
		return null
	var val := stack_value
	if val <= 0.0:
		val = text.to_float()
	# Stacking (combat impact): rapid same-key hits merge into the live number.
	if stack_key != "":
		var st: Dictionary = _dmg_stacks.get(stack_key, {})
		if not st.is_empty() and float(st["t"]) > 0.0 and is_instance_valid(st["node"]):
			st["total"] = float(st["total"]) + val
			st["t"] = STACK_WINDOW
			var sn: Label3D = st["node"]
			sn.text = str(int(roundf(float(st["total"]))))
			if st.get("tween") != null:
				st["tween"].kill()
			st["tween"] = _pop_refresh(sn)
			return sn
	# Spread: push away from recent spawns so rapid hits don't overlap.
	var spawn := pos + Vector3(randf_range(-0.3, 0.3), 0.0, 0.0)
	for rn in _recent_nums:
		var rp: Vector3 = rn["pos"]
		var off := Vector3(spawn.x - rp.x, 0.0, spawn.z - rp.z)
		var ol := off.length()
		if ol < 1.0:
			off = off.normalized() if ol > 0.001 else \
				Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized()
			spawn += off * (1.0 - ol) * 0.6
	_recent_nums.append({"pos": spawn, "t": 1.0})
	while _recent_nums.size() > 24:
		_recent_nums.remove_at(0)
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = font_size
	lbl.outline_size = clampi(int(font_size * 0.18), 4, 10)
	lbl.modulate = color
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.pixel_size = 0.014
	lbl.scale = Vector3(1.35, 1.35, 1.35)  # pop-in
	parent.add_child(lbl)
	lbl.global_position = spawn
	var fly := spawn + Vector3.UP * 1.15
	if dir.length_squared() > 0.001:
		fly += dir.normalized() * 0.7  # fly along the hit direction
	var tw := lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position", fly, 0.85) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(lbl, "scale", Vector3.ONE, 0.12) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.4).set_delay(0.45)
	tw.chain().tween_callback(lbl.queue_free)
	if stack_key != "":
		_dmg_stacks[stack_key] = {"node": lbl, "tween": tw, "total": val, "t": STACK_WINDOW}
	return lbl

func _pop_refresh(lbl: Label3D) -> Tween:
	# A stacked hit re-pops the live number in place and restarts its fade.
	var tw := lbl.create_tween()
	tw.tween_property(lbl, "scale", Vector3(1.2, 1.2, 1.2), 0.08) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 0.5, 0.4) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.25).set_delay(0.2)
	tw.chain().tween_callback(lbl.queue_free)
	return tw

# ---------------------------------------------------------------- impacts & bolts

func impact(parent: Node, pos: Vector3, color: Color, count := 6) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	for i in count:
		var dir := Vector3(randf_range(-1, 1), randf_range(0.2, 1.4),
			randf_range(-1, 1)).normalized()
		_spark(parent, pos, color, dir * randf_range(0.5, 1.4),
			randf_range(0.05, 0.13), randf_range(0.22, 0.4))

func bolt(parent: Node, from: Vector3, to: Vector3, color: Color,
		width := 0.09, jitter := 0.4) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var segs := 7
	var pts: Array = []
	var dir := to - from
	var length := dir.length()
	if length < 0.05:
		return
	dir = dir / length
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 0.001:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	var up2 := dir.cross(side).normalized()
	for i in segs + 1:
		var t := float(i) / float(segs)
		var p := from.lerp(to, t)
		if i > 0 and i < segs:
			p += side * randf_range(-jitter, jitter) * length * 0.12
			p += up2 * randf_range(-jitter, jitter) * length * 0.12
		pts.append(p)
	for i in segs:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var mid := (a + b) * 0.5
		var seg_len := a.distance_to(b)
		var mi := MeshInstance3D.new()
		mi.mesh = _unit_box()
		mi.material_override = _mat(color, true)
		parent.add_child(mi)
		mi.global_position = mid
		mi.scale = Vector3(width, width, seg_len * 1.25)
		if absf((b - a).normalized().dot(Vector3.UP)) > 0.985:
			mi.rotation = Vector3(PI * 0.5, 0, 0)  # vertical: look_at degenerates
		else:
			mi.look_at(b)
		var tw := mi.create_tween()
		tw.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.18)
		tw.tween_callback(mi.queue_free)
	# Bright flash light at the impact point.
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = 6.0
	parent.add_child(light)
	light.global_position = to
	var ltw := light.create_tween()
	ltw.tween_property(light, "light_energy", 2.2, 0.05)
	ltw.tween_property(light, "light_energy", 0.0, 0.22)
	ltw.tween_callback(light.queue_free)

func ring(parent: Node, pos: Vector3, radius: float, color: Color,
		dur := 0.5) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius * 0.88
	torus.outer_radius = radius
	torus.rings = 24
	torus.ring_segments = 8
	mi.mesh = torus
	mi.material_override = _mat(color, true)
	parent.add_child(mi)
	mi.global_position = pos + Vector3.UP * 0.15
	mi.scale = Vector3.ONE * 0.25
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * 1.1, dur) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(mi.material_override, "albedo_color:a", 0.0, dur)
	tw.chain().tween_callback(mi.queue_free)

# ---------------------------------------------------------------- deaths & destruction

# Dota-dome-scale ultimate shell: a translucent emission dome that blooms
# outward then fades (self-freeing like every other effect node).
func dome(parent: Node, pos: Vector3, radius: float, color: Color,
		dur := 2.0) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	sph.rings = 16
	sph.radial_segments = 24
	mi.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, 0.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.8
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.position = pos
	mi.scale = Vector3.ONE * 0.3
	parent.add_child(mi)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE, 0.45) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.38, 0.2)
	tw.chain().tween_interval(maxf(0.0, dur - 1.2))
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 1.0)
	tw.tween_callback(mi.queue_free)

func death_burst(parent: Node, pos: Vector3, color: Color) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	for i in 9:
		var dir := Vector3(randf_range(-1, 1), randf_range(0.6, 1.8),
			randf_range(-1, 1)).normalized()
		_spark(parent, pos + Vector3.UP * 0.8, color, dir * randf_range(0.8, 2.0),
			randf_range(0.08, 0.2), randf_range(0.4, 0.7))
	ring(parent, pos, 1.6, Color(1, 1, 1, 0.5), 0.4)

func building_debris(parent: Node, pos: Vector3, color: Color) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	for i in 14:
		var dir := Vector3(randf_range(-1, 1), randf_range(0.8, 2.2),
			randf_range(-1, 1)).normalized()
		_spark(parent, pos + Vector3.UP * randf_range(0.5, 2.5), color,
			dir * randf_range(1.2, 3.2), randf_range(0.15, 0.4),
			randf_range(0.5, 0.9))
	# Dust: slow grey puffs rising.
	for i in 6:
		_spark(parent, pos + Vector3(randf_range(-1.5, 1.5), 0.4,
			randf_range(-1.5, 1.5)), Color(0.55, 0.52, 0.5, 0.7),
			Vector3(randf_range(-0.4, 0.4), randf_range(0.8, 1.6),
				randf_range(-0.4, 0.4)), randf_range(0.4, 0.9), 1.1)
	ring(parent, pos, 3.2, Color(1, 0.8, 0.5, 0.6), 0.6)

# ---------------------------------------------------------------- spell VFX

## Dispatch a spell's visual. `from` = caster pos, `center` = effect center,
## `radius` = AoE radius (0 if single-target), `has_target` = aimed at a unit.
func spell_vfx(parent: Node, school: String, spell_id: String, from: Vector3,
		center: Vector3, radius: float, has_target: bool) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var col: Color = SCHOOL_COLORS.get(school, Color.WHITE)
	match spell_id:
		"stasis_strike":
			bolt(parent, from + Vector3.UP * 1.4, center + Vector3.UP * 1.0,
				col, 0.06, 0.2)
			impact(parent, center + Vector3.UP, col, 8)
			add_shake(0.08)
		"crystal_aegis":
			pass  # bubble is spawned by the unit (needs to follow the owner)
		"tremor":
			ring(parent, center, radius, col, 0.45)
			for i in 8:
				var a := TAU * float(i) / 8.0
				var p := center + Vector3(cos(a), 0, sin(a)) * radius * 0.7
				_spark(parent, p + Vector3.UP * 0.2, col,
					Vector3(cos(a), 2.6, sin(a)) * 0.5, 0.16, 0.5, float(i) * 0.02)
			add_shake(0.12)
		"judgment":
			bolt(parent, center + Vector3(randf_range(-2, 2), 26.0,
				randf_range(-2, 2)), center, col, 0.2, 0.45)
			ring(parent, center, radius, col, 0.5)
			impact(parent, center + Vector3.UP, col, 14)
			add_shake(0.3)
		"discharge":
			bolt(parent, from + Vector3.UP * 1.5, center + Vector3.UP * 1.0,
				col, 0.08, 0.35)
			impact(parent, center + Vector3.UP, col, 10)
			add_shake(0.1)
		"cascade":
			bolt(parent, from + Vector3.UP * 1.5, center + Vector3.UP * 1.0,
				col, 0.09, 0.4)
			ring(parent, center, 5.0, col, 0.4)
			impact(parent, center + Vector3.UP, col, 10)
			add_shake(0.14)
		"noise_field":
			for i in 3:
				ring(parent, center, radius * (0.5 + 0.25 * float(i)), col, 0.7)
			for i in 10:
				var a := randf() * TAU
				var r := randf() * radius
				_spark(parent, center + Vector3(cos(a), 0.3, sin(a)) * r, col,
					Vector3.UP * randf_range(0.5, 1.2), 0.08, 0.5,
					float(i) * 0.05)
		"root_access":
			bolt(parent, center + Vector3(randf_range(-2, 2), 26.0,
				randf_range(-2, 2)), center, col, 0.22, 0.5)
			ring(parent, center, radius, col, 0.55)
			impact(parent, center + Vector3.UP, col, 16)
			dome(parent, center, radius, Color(0.75, 0.8, 1.0), 2.0)
			add_shake(0.45)
		_:
			# Generic: a colored pulse so no spell is ever silent visually.
			if has_target:
				bolt(parent, from + Vector3.UP * 1.4, center + Vector3.UP,
					col, 0.07, 0.3)
			ring(parent, center, maxf(radius, 1.5), col, 0.5)

func blizzard(parent: Node, center: Vector3, radius: float, dur: float) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	ring(parent, center, radius, Color(0.7, 0.88, 1.0, 0.8), dur * 0.5)
	var light := OmniLight3D.new()
	light.light_color = Color(0.6, 0.8, 1.0)
	light.omni_range = radius * 2.2
	parent.add_child(light)
	light.global_position = center + Vector3.UP * 3.0
	var ltw := light.create_tween()
	ltw.tween_property(light, "light_energy", 1.6, 0.3)
	ltw.tween_property(light, "light_energy", 0.0, dur - 0.3)
	ltw.tween_callback(light.queue_free)
	for i in 26:
		var a := randf() * TAU
		var r := sqrt(randf()) * radius
		var top := center + Vector3(cos(a), 0, sin(a)) * r + Vector3.UP * randf_range(5.0, 8.0)
		_spark(parent, top, Color(0.85, 0.93, 1.0, 0.9),
			Vector3(randf_range(-0.5, 0.5), -1.0, randf_range(-0.5, 0.5))
				* randf_range(4.0, 7.0), randf_range(0.07, 0.16),
			randf_range(0.7, 1.1), float(i) * (dur * 0.03))

func heal_burst(parent: Node, pos: Vector3) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var col := Color(0.35, 1.0, 0.5)
	for i in 9:
		_spark(parent, pos + Vector3(randf_range(-0.7, 0.7), randf_range(0.2, 1.0),
			randf_range(-0.7, 0.7)), col, Vector3.UP * randf_range(0.9, 1.8),
			randf_range(0.06, 0.13), randf_range(0.5, 0.8), float(i) * 0.04)
	ring(parent, pos, 1.4, Color(0.4, 1.0, 0.55, 0.7), 0.5)

func shield_bubble(owner: Node3D, duration: float) -> void:
	if owner == null or not is_instance_valid(owner):
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _unit_sphere()
	mi.scale = Vector3.ONE * 1.5
	mi.position = Vector3.UP * 1.1
	var m := _mat(Color(0.55, 0.85, 1.0, 0.28), true)
	mi.material_override = m
	owner.add_child(mi)
	# Pulse.
	var tw := mi.create_tween()
	tw.set_loops(int(duration / 0.6))
	tw.tween_property(mi, "scale", Vector3.ONE * 1.62, 0.3)
	tw.tween_property(mi, "scale", Vector3.ONE * 1.5, 0.3)
	# Fade out near the end, then free (owner death frees it earlier).
	var tw2 := mi.create_tween()
	tw2.tween_interval(maxf(0.0, duration - 0.5))
	tw2.tween_property(m, "albedo_color:a", 0.0, 0.5)
	tw2.tween_callback(mi.queue_free)

# ---------------------------------------------------------------- melee feedback

func melee_clash(parent: Node, attacker_pos: Vector3, target_pos: Vector3) -> void:
	var mid := (attacker_pos + target_pos) * 0.5 + Vector3.UP * 1.0
	impact(parent, mid, Color(1.0, 0.9, 0.55), 4)