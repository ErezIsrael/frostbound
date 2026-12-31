extends Node
## Headless test: elevation-aware visibility (12-31 intake — "height
## difference with a visibility mechanism").
## 1) Terrain.sight_blocked agrees with an independent 0.5 m brute-force
##    occluder scan on the natural map, and both blocked and clear pairs
##    exist there;
## 2) Terrain.vision_radius: base / no low-ground penalty / monotone / capped;
## 3) controlled geometry (amp 0 + a known hill): fog marking from the crest
##    marks EXACTLY the cells inside the elevation-bonus radius with clear
##    line of sight, and at least one cell beyond the base radius (the
##    height bonus actually fires);
## 4) controlled geometry: ridges block _sight_clear, the crest sees over,
##    and through _update_fog an enemy behind a ridge stays hidden from a
##    blocked observer and becomes visible from a clear-LOS position.

const Terrain := preload("res://scripts/terrain.gd")

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("FAIL: ", msg)

func _h(x: float, z: float, arena) -> float:
	return Terrain.height_at(x, z, arena._terrain_seed,
			arena._terrain_amp, arena._terrain_bases)

func _eye_obs(x: float, z: float, arena) -> float:
	return _h(x, z, arena) + Terrain.SIGHT_EYE_OBS

func _eye_tgt(x: float, z: float, arena) -> float:
	return _h(x, z, arena) + Terrain.SIGHT_EYE_TGT

## Independent occluder check: 0.5 m march, terrain above the sight line.
func _brute_occluded(a: Vector2, b: Vector2, arena) -> bool:
	var ah := _eye_obs(a.x, a.y, arena)
	var bh := _eye_tgt(b.x, b.y, arena)
	var n := int(a.distance_to(b) / 0.5)
	for k in range(1, n):
		var t := float(k) / float(n)
		var x := a.x + (b.x - a.x) * t
		var z := a.y + (b.y - a.y) * t
		if Terrain.height_at(x, z, arena._terrain_seed,
				arena._terrain_amp, arena._terrain_bases) > ah + (bh - ah) * t:
			return true
	return false

func _ready() -> void:
	var arena = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.no_construction = true
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	# --- 1) sight_blocked vs brute force on the natural map --------------
	var pts: Array[Vector2] = []
	for gz in range(-5, 6):
		for gx in range(-5, 6):
			pts.append(Vector2(gx * 12.0, gz * 12.0))
	var blocked_n := 0
	var clear_n := 0
	var blk_sample: Array = []
	var clr_sample: Array = []
	for i in pts.size():
		for j in range(i + 1, pts.size()):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[j]
			var d: float = a.distance_to(b)
			if d < 14.0 or d > 50.0:
				continue
			var blk := Terrain.sight_blocked(a.x, a.y, _eye_obs(a.x, a.y, arena),
					b.x, b.y, _eye_tgt(b.x, b.y, arena),
					arena._terrain_seed, arena._terrain_amp, arena._terrain_bases)
			if blk:
				blocked_n += 1
				if blk_sample.size() < 5:
					blk_sample.append([a, b])
			else:
				clear_n += 1
				if clr_sample.size() < 5:
					clr_sample.append([a, b])
	if blocked_n == 0:
		_fail("no blocked sight pairs on the map — relief too gentle for the mechanism")
	if clear_n == 0:
		_fail("no clear sight pairs — the LOS check blocks everything")
	for pair in blk_sample:
		var pa: Vector2 = pair[0]
		var pb: Vector2 = pair[1]
		if not _brute_occluded(pa, pb, arena):
			_fail("sight_blocked blocked a pair the brute force sees clear")
	for pair in clr_sample:
		var qa: Vector2 = pair[0]
		var qb: Vector2 = pair[1]
		if _brute_occluded(qa, qb, arena):
			_fail("sight_blocked cleared a pair the brute force sees blocked")

	# --- 2) vision radius bonus ------------------------------------------
	var r0 := Terrain.vision_radius(7.0, 0.0)
	if r0 != 7.0:
		_fail("zero advantage should keep the base radius, got %f" % r0)
	if Terrain.vision_radius(7.0, -4.0) != 7.0:
		_fail("low ground should not lose radius")
	var r1 := Terrain.vision_radius(7.0, 1.0)
	var r3 := Terrain.vision_radius(7.0, 3.0)
	if not (r0 < r1 and r1 < r3):
		_fail("vision radius must grow with height advantage")
	var rmax := Terrain.vision_radius(7.0, Terrain.VIS_BONUS_MAX_ADV)
	if Terrain.vision_radius(7.0, Terrain.VIS_BONUS_MAX_ADV + 20.0) != rmax:
		_fail("vision radius must cap at the max advantage")

	# --- 2b) fog cells conform to the terrain ------------------------------
	# (12-31 report: flat quads at cell-centre height fragmented into a
	# black/green mosaic on the new relief — cells must be subdivided meshes
	# sampling terrain_height per vertex. Runs on the natural map, before
	# section 3 swaps in controlled geometry.)
	var quads: Array = arena._fog_quads
	if quads.size() != 625:
		_fail("fog grid wrong: %d quads" % quads.size())
	var fog_checked := 0
	var fog_lift: float = arena.road_lift_value() + 0.45
	for qi in range(0, quads.size(), 7):
		var q: MeshInstance3D = quads[qi]
		var st: ArrayMesh = q.mesh
		if st == null or st.get_surface_count() != 1:
			_fail("fog cell %d has no mesh" % qi)
			break
		var fverts: PackedVector3Array = \
				st.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		if fverts.size() != (arena.FOG_SUB + 1) * (arena.FOG_SUB + 1):
			_fail("fog cell %d not subdivided (%d verts)" % [qi, fverts.size()])
			break
		var bad := 0
		for v in fverts:
			var th: float = arena.terrain_height(
					Vector3(v.x, 0.0, v.z)) + fog_lift
			if absf(v.y - th) > 0.001:
				bad += 1
		if bad > 0:
			_fail("fog cell %d has %d vertices off the terrain" % [qi, bad])
			break
		fog_checked += 1
	if fog_checked == 0:
		_fail("no fog cells checked")
	# The sheet must lift above the raised road ribbons, or paths/river
	# float over the fog (12-31 report 2).
	if fog_lift <= arena.road_lift_value():
		_fail("fog lift does not clear the road ribbon lift")

	# --- 2c) fog covers standing props (12-31 report 2) ------------------
	arena._update_fog()
	var base0: Vector3 = arena._base_pos(0)
	var far_tree: Node3D = null
	for rid in arena.resources:
		var r: Node3D = arena.resources[rid]
		if r == null or not is_instance_valid(r):
			continue
		if not str(r.get_script().resource_path).ends_with("tree.gd"):
			continue
		var d0: float = Vector2(r.global_position.x - base0.x,
				r.global_position.z - base0.z).length()
		if d0 > 45.0 and far_tree == null:
			far_tree = r
	if far_tree == null:
		_fail("no far tree to test fog prop hiding")
	else:
		if far_tree.visible:
			_fail("far tree visible inside unexplored fog")
		var uid: int = arena._next_unit_id
		arena._next_unit_id += 1
		arena._spawn_unit(uid,
				far_tree.global_position + Vector3(3.0, 0.0, 0.0),
				arena.SIDE_COLORS[0], 0, "soldier", {})
		arena._update_fog()
		if not far_tree.visible:
			_fail("tree still hidden with a friendly unit beside it")
		# Park the unit back at base: the cell decays to explored and the
		# tree hides again.
		arena.units[uid].global_position = base0 + Vector3(0.0, 0.0, 0.0)
		arena._update_fog()
		if far_tree.visible:
			_fail("tree still visible after the only observer left")
		var probe_node: Node3D = arena.units[uid]
		arena.units.erase(uid)
		probe_node.queue_free()
	# --- 2d) fog-hidden units project no HP bars (12-31 report 3) ---------
	var euid: int = arena._next_unit_id
	arena._next_unit_id += 1
	arena._spawn_unit(euid, base0 + Vector3(16.0, 0.0, 16.0),
			arena.SIDE_COLORS[1], 1, "soldier", {})
	await get_tree().process_frame
	await get_tree().process_frame
	if arena._bar_pool.has(euid):
		_fail("fog-hidden enemy unit projected an HP bar")
	var e_node: Node3D = arena.units[euid]
	arena.units.erase(euid)
	e_node.queue_free()

	# --- 3) crest marking = exact expected set (controlled hill) ---------
	# Noise off, one known hill: analytic geometry, no terrain luck.
	arena._terrain_amp = 0.0
	Terrain.set_features([{"a": Vector2(2.0, 2.0), "b": Vector2(2.0, 2.0),
			"r": 14.0, "h": 8.0}])
	var radius := 6.0
	var obs := Vector3(2.0, 0.0, 2.0)
	var out: Dictionary = {}
	arena._mark_vision(obs, radius, out)
	var expected := {}
	var bonus_marked := 0
	var obs_h: float = arena.terrain_height(obs)
	for cz in range(25):
		for cx in range(25):
			var c := Vector2(-100.0 + (cx + 0.5) * 8.0, -100.0 + (cz + 0.5) * 8.0)
			var dc := Vector2(c.x - obs.x, c.y - obs.z).length()
			var ch := Terrain.height_at(c.x, c.y, arena._terrain_seed,
					arena._terrain_amp, arena._terrain_bases)
			var eff := Terrain.vision_radius(radius, obs_h - ch)
			if dc > eff:
				continue
			if Terrain.sight_blocked(obs.x, obs.z, obs_h + Terrain.SIGHT_EYE_OBS,
					c.x, c.y, ch + Terrain.SIGHT_EYE_TGT,
					arena._terrain_seed, arena._terrain_amp, arena._terrain_bases):
				continue
			var cell: int = cz * 25 + cx
			expected[cell] = true
			if dc > radius:
				bonus_marked += 1
	for cell in expected.keys():
		if not out.has(cell):
			_fail("crest marking missed expected cell %d" % cell)
	for cell in out.keys():
		if not expected.has(cell):
			_fail("crest marking added unexpected cell %d" % cell)
	if bonus_marked == 0:
		_fail("no cell marked beyond the base radius — the height bonus never fired")

	# --- 4a) ridge blocks, crest sees over (controlled ridge) ------------
	Terrain.set_features([{"a": Vector2(-30.0, 0.0), "b": Vector2(30.0, 0.0),
			"r": 12.0, "h": 8.0}])
	if arena._sight_clear(Vector3(0.0, 0.0, -14.0), Vector3(0.0, 0.0, 14.0)):
		_fail("sight crosses the ridge crest unblocked")
	if not arena._sight_clear(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 14.0)):
		_fail("crest observer cannot see over the ridge to the far slope")
	if not arena._sight_clear(Vector3(55.0, 0.0, 0.0), Vector3(75.0, 0.0, 0.0)):
		_fail("flat open ground self-blocks")

	# --- 4b) unit hiding through _update_fog (controlled spike) ----------
	# A narrow spike between observer and target: the target's cell stays
	# marked (crest LOS to the cell center is clear) but no observer has LOS
	# to the unit itself → hidden; from a clear-LOS spot it becomes visible.
	Terrain.set_features([{"a": Vector2(0.0, 0.0), "b": Vector2(0.0, 0.0),
			"r": 2.0, "h": 6.0}])
	var probe: Node3D = null
	for id in arena.units:
		var uh: Node3D = arena.units[id]
		if uh.side == 0 and uh.hp > 0.0:
			probe = uh
			break
	var foe: Node3D = null
	for id in arena.units:
		var u1: Node3D = arena.units[id]
		if u1.side == 1 and u1.unit_type != "creep":
			foe = u1
			break
	if probe == null or foe == null:
		_fail("missing probe/foe unit for the hiding test")
		get_tree().quit(0 if _ok else 1)
		return
	var v: float = float(arena.UNIT_VISION.get(probe.unit_type, 6.0))
	# Isolate: move every side-0 unit and building to a far corner so only
	# the probe observer can see anything.
	for id in arena.units:
		var u0: Node3D = arena.units[id]
		if u0.side == 0:
			u0.global_position = Vector3(-95.0, 0.0, -95.0)
	for id in arena.buildings:
		var b0: Node3D = arena.buildings[id]
		if b0.side == 0:
			b0.global_position = Vector3(-95.0, 0.0, -95.0)
	arena.fog_enabled = true
	# Blocked position: probe at (0, -v/2), foe at (0, +v/2) — distance
	# exactly the probe's vision, the spike blocks the sight line.
	var pa := Vector3(0.0, 0.0, -v / 2.0)
	pa.y = arena.terrain_height(pa)
	probe.global_position = pa
	var pb := Vector3(0.0, 0.0, v / 2.0)
	pb.y = arena.terrain_height(pb)
	foe.global_position = pb
	arena._update_fog()
	if foe.visible:
		_fail("enemy behind the ridge is visible from the blocked position")
	# Clear-LOS position: beside the spike, within vision, LOS to the foe
	# passes outside the spike radius.
	var pc := Vector3(v / 2.0 + 1.0, 0.0, v / 2.0 - 0.4)
	pc.y = arena.terrain_height(pc)
	probe.global_position = pc
	arena._update_fog()
	if not foe.visible:
		_fail("enemy hidden despite a friendly observer with clear LOS in range")

	if _ok:
		print("ELEVATION VISIBILITY TEST PASS")
	get_tree().quit(0 if _ok else 1)