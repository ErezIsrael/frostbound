extends Node
## Headless test: P7 ground narration — lane-path ribbons and plaza discs
## follow the heightfield, are deterministic, wear their edges darker, keep
## props off the roads, and the theme tiles exist at full resolution.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("GROUND_PATHS TEST FAIL: ", msg)

func _ready() -> void:
	var Terrain: Script = load("res://scripts/terrain.gd")
	var tint := Color(0.82, 0.74, 0.60)

	# --- Ribbon geometry + determinism -------------------------------------
	var m1: ArrayMesh = Terrain.path_ribbon_mesh(Vector2(-40, 0), Vector2(40, 0),
			2.3, 1234, 1.6, [], tint)
	var m2: ArrayMesh = Terrain.path_ribbon_mesh(Vector2(-40, 0), Vector2(40, 0),
			2.3, 1234, 1.6, [], tint)
	var a1: Array = m1.surface_get_arrays(0)
	var a2: Array = m2.surface_get_arrays(0)
	var v1: PackedVector3Array = a1[Mesh.ARRAY_VERTEX]
	var v2: PackedVector3Array = a2[Mesh.ARRAY_VERTEX]
	var uvs1: PackedVector2Array = a1[Mesh.ARRAY_TEX_UV]
	var cols1: PackedColorArray = a1[Mesh.ARRAY_COLOR]
	if v1.size() != 3 * 49:
		_fail("ribbon should have 3 cols x 49 rows, got %d" % v1.size())
	var diff := false
	for i in v1.size():
		if v1[i] != v2[i]:
			diff = true
	if diff:
		_fail("ribbon mesh not deterministic")
	# Heightfield follow: first vertex y == terrain height + offset.
	var hy: float = Terrain.height_at(v1[1].x, v1[1].z, 1234, 1.6, [])
	if absf(v1[1].y - (hy + 0.22)) > 0.001:
		_fail("ribbon does not follow the heightfield")
	# UVs tile along the length (center column u grows monotonically).
	var prev_u := -1.0
	for r in 49:
		var u: float = uvs1[r * 3 + 1].x
		if u < prev_u - 0.0001:
			_fail("ribbon u not monotonic along length")
		prev_u = u
	# Edge wear: edge columns darker than the center tint (float32 round-trip
	# through PackedColorArray means exact Color equality is not usable).
	if absf(cols1[0].r - tint.r * 0.78) > 0.005 or absf(cols1[1].r - tint.r) > 0.005:
		_fail("ribbon edge wear missing")
	# Wobble: edge offsets measured perpendicular to the run vary along it.
	var run := (Vector2(40, 0) - Vector2(-40, 0)).normalized()
	var perp := Vector2(-run.y, run.x)
	var min_d := 1e9
	var max_d := -1e9
	for r in 49:
		var off: Vector3 = v1[r * 3] - v1[r * 3 + 1]
		var d: float = Vector2(off.x, off.z).dot(perp)
		min_d = minf(min_d, d)
		max_d = maxf(max_d, d)
	if max_d - min_d < 0.2:
		_fail("ribbon edges not wobbled (spread %.3f)" % (max_d - min_d))

	# --- Plaza disc ----------------------------------------------------------
	var pm: ArrayMesh = Terrain.plaza_disc_mesh(Vector2(40, 0), 10.0, 1234, 1.6,
			[], tint)
	var pa: Array = pm.surface_get_arrays(0)
	var pv: PackedVector3Array = pa[Mesh.ARRAY_VERTEX]
	if pv.size() != 25:
		_fail("plaza disc should have 1 center + 24 ring verts, got %d" % pv.size())
	var rmin := 1e9
	var rmax := -1e9
	for i in range(1, 25):
		var r: float = Vector2(pv[i].x, pv[i].z).distance_to(Vector2(40, 0))
		rmin = minf(rmin, r)
		rmax = maxf(rmax, r)
	if rmax - rmin < 0.3:
		_fail("plaza radius not wobbled (spread %.3f)" % (rmax - rmin))

	# --- Tiles exist at full res --------------------------------------------
	for t in ["res://art/tiles/path_tile.png", "res://art/tiles/plaza_tile.png"]:
		if not ResourceLoader.exists(t):
			_fail("missing tile " + t)
			continue
		var tex: Texture2D = load(t)
		if tex.get_width() != 1024:
			_fail("%s should be 1024px, got %d" % [t, tex.get_width()])

	# --- Arena integration: roads exist, props stay off them -----------------
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame
	var root := arena.get_node_or_null("ground_paths")
	if root == null:
		_fail("arena missing ground_paths node")
	else:
		# 7 lane segments (mid + 2 arcs) + 1 wild-site patch + ACTIVE base
		# plazas + insignia (orphan slots dropped — advisor round 5).
		var exp_n: int = 8 + arena._active_base_slots().size() * 2
		if root.get_child_count() != exp_n:
			_fail("ground_paths should hold %d decal meshes, got %d"
					% [exp_n, root.get_child_count()])
	var segs: Array = arena._lane_segments()
	if segs.size() != 7:
		_fail("summer_meadow should have 7 lane segments, got %d" % segs.size())
	var on_road := 0
	for c in arena.get_children():
		var s: Script = c.get_script()
		if s == null:
			continue
		var p: String = s.resource_path
		if p != "res://scripts/tree.gd" and p != "res://scripts/deco.gd":
			continue
		var pos: Vector3 = (c as Node3D).global_position
		var pv2 := Vector2(pos.x, pos.z)
		for seg in segs:
			if Terrain.dist_to_seg(pv2, seg[0], seg[1]) < 3.3:
				on_road += 1
	if on_road > 0:
		_fail("%d props sit on the lane roads" % on_road)

	# --- Classic mode: fixed TREE_OFFSETS spawn must stay off the roads ------
	var arena_c: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena_c.solo = true
	arena_c.game_mode = "classic"
	arena_c.map_id = "summer_meadow"
	add_child(arena_c)
	await get_tree().process_frame
	await get_tree().process_frame
	var on_road_c := 0
	for c in arena_c.get_children():
		var s: Script = c.get_script()
		if s == null or s.resource_path != "res://scripts/tree.gd":
			continue
		var pos: Vector3 = (c as Node3D).global_position
		var pv3 := Vector2(pos.x, pos.z)
		for seg in arena_c._lane_segments():
			if Terrain.dist_to_seg(pv3, seg[0], seg[1]) < 3.3:
				on_road_c += 1
	if on_road_c > 0:
		_fail("classic mode: %d trees sit on the lane roads" % on_road_c)

	print("GROUND_PATHS TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)