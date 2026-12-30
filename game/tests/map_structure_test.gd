extends Node
## Headless test: map structure M1+M2 (DESIGN-map-structure.md) —
## waypoint lane skeleton, procedural jungle camps, river + bridges.

const Terrain := preload("res://scripts/terrain.gd")

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("MAP STRUCTURE TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	# --- 1) Lane skeleton: two factions -> mid + two arcing side lanes ---
	var paths: Array = arena._lane_paths()
	if paths.size() != 3:
		_fail("two-faction layout should have 3 lanes (mid + 2 arcs), got %d" % paths.size())
	else:
		var mid: Array = paths[0]
		if mid.size() != 2:
			_fail("mid lane should be a straight chord (2 waypoints), got %d" % mid.size())
		for li in [1, 2]:
			var arc: Array = paths[li]
			if arc.size() < 3:
				_fail("arc lane %d should have waypoints, got %d" % [li, arc.size()])
			else:
				var w: Vector3 = arc[1]
				if abs(w.z) < 20.0:
					_fail("arc lane %d should bow away from the mid axis (z=%.1f)" % [li, w.z])

	# --- 2) Creep wave marches the lanes (not one straight line) ---
	var side0: Array = []
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0 and u.unit_type == "creep":
			side0.append(u)
	if side0.size() != 3:
		_fail("expected 3 side-0 lane creeps, got %d" % side0.size())
	else:
		for u in side0:
			if u.march_path.is_empty():
				_fail("lane creep should carry a waypoint path")
		var p0: Vector3 = side0[0].global_position
		var p1: Vector3 = side0[1].global_position
		var p2: Vector3 = side0[2].global_position
		await get_tree().create_timer(1.5).timeout
		if not (is_instance_valid(side0[0]) and side0[0].global_position.x > p0.x + 2.0):
			_fail("mid-lane creep should march toward the enemy (+x)")
		if not (is_instance_valid(side0[1]) and side0[1].global_position.z > p1.z + 2.0):
			_fail("arc creep j=1 should march toward its bow (+z), z %.1f -> %.1f"
					% [p1.z, side0[1].global_position.z if is_instance_valid(side0[1]) else 0.0])
		if not (is_instance_valid(side0[2]) and side0[2].global_position.z < p2.z - 2.0):
			_fail("arc creep j=2 should march toward its bow (-z)")

	# --- 3) Camps: 7 spots (3 large), jungle clearance rules ---
	var spots: Array = arena._camp_spots()
	if spots.size() != 7:
		_fail("expected 7 camp spots, got %d" % spots.size())
	var large_n := 0
	for s in spots:
		if s.tier == "large":
			large_n += 1
	if large_n != 3:
		_fail("expected 3 large camps, got %d" % large_n)
	var m: Dictionary = arena._map_data()
	var bases: Array = m.get("base_positions", [])
	var wild: Vector3 = m.get("wild_pos", Vector3(0, 0, 55))
	var segs: Array = arena._all_lane_candidates()
	for i in spots.size():
		var pi: Vector2 = Vector2(spots[i].pos.x, spots[i].pos.z)
		for b in bases:
			if Vector2(pi.x - b.x, pi.y - b.z).length() < 14.0:
				_fail("camp %d inside base clearance" % i)
		if Vector2(pi.x - wild.x, pi.y - wild.z).length() < 10.0:
			_fail("camp %d inside wild-site clearance" % i)
		if arena._river_dist(pi) < 9.0:
			_fail("camp %d inside the river band" % i)
		for seg in segs:
			if Terrain.dist_to_seg(pi, seg[0], seg[1]) < 6.0:
				_fail("camp %d on a candidate road" % i)
				break
		for k in range(i + 1, spots.size()):
			var pk: Vector2 = Vector2(spots[k].pos.x, spots[k].pos.z)
			if Vector2(pi.x - pk.x, pi.y - pk.y).length() < 13.0:
				_fail("camps %d/%d overlap" % [i, k])

	# --- 4) River: through the center, wild site ON it, bases clear ---
	if arena.get_node_or_null("river") == null:
		_fail("river node missing")
	for b in bases:
		if arena._river_dist(Vector2(b.x, b.z)) < 12.0:
			_fail("base %s inside the river band" % str(b))
	if arena._river_dist(Vector2(wild.x, wild.z)) > 1.0:
		_fail("wild site should sit ON the river diagonal")

	# --- 5) Bridge slabs REMOVED (advisor round 5: flat spans read as
	# floating brown beams at wide zoom); roads ford the scoped river ---
	var wear: Node = arena.get_node_or_null("ground_wear")
	var bridges := 0
	if wear != null:
		for c in wear.get_children():
			if str(c.name).begins_with("bridge"):
				bridges += 1
	if bridges != 0:
		_fail("bridge slabs should be removed pending an arched crossing, got %d" % bridges)

	# --- 6) Roads rebuilt for the active layout (ribbons exist) ---
	var gp: Node = arena.get_node_or_null("ground_paths")
	if gp == null or gp.get_child_count() < 3:
		_fail("ground_paths should hold lane ribbons + plazas")
	# --- 6b) R6 base insignia: an opaque roundel at each base plaza ---
	var insignia_n := 0
	if gp != null:
		for c in gp.get_children():
			if str(c.name).begins_with("insignia_"):
				insignia_n += 1
	var n_base_slots: int = arena._active_base_slots().size()
	if insignia_n != n_base_slots:
		_fail("expected %d base insignia (one per ACTIVE base), got %d"
				% [n_base_slots, insignia_n])
	# --- 6c) R6 insignia is terrain-following (vertex y tracks height_at +
	# lift), not a flat decal that buries under the plaza on slopes. ---
	if gp != null:
		var tseed: int = arena._terrain_seed
		var tamp: float = arena._terrain_amp
		var tbases: Array = arena._terrain_bases
		var verified := false
		for c in gp.get_children():
			if not str(c.name).begins_with("insignia_"):
				continue
			var arr: Array = (c as MeshInstance3D).mesh.surface_get_arrays(0)
			var vts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for vi in vts.size():
				var v: Vector3 = vts[vi]
				var exp_y := Terrain.height_at(v.x, v.z, tseed, tamp,
						tbases) + 0.26
				if absf(v.y - exp_y) > 0.06:
					_fail("insignia not terrain-following (y %.2f vs %.2f)"
							% [v.y, exp_y])
					break
			verified = true
			break
		if not verified:
			_fail("no insignia found to verify terrain-following")

	# --- 7) Ring closure: 3 active sides -> the last chord wraps to base 0 ---
	arena.spawned_sides[2] = true
	arena._lane_paths_cache.clear()
	var p3: Array = arena._lane_paths()
	if p3.size() != 3:
		_fail("3 sides should have 3 ring chords, got %d" % p3.size())
	else:
		var last_path: Array = p3[2]
		var last_end: Vector3 = last_path[last_path.size() - 1]
		var b0: Vector3 = arena._base_pos(0)
		if last_end.distance_to(b0) > 0.5:
			_fail("ring chord 2 should close on base 0, got %s" % str(last_end))
	arena.spawned_sides.erase(2)
	arena._lane_paths_cache.clear()

	print("MAP STRUCTURE TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)
