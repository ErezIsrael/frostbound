extends Node
## Headless test: P8 edge framing — the border hedge ring is REMOVED by
## design (user playtest 12-30: thin dashed fence; the ruin MultiMesh +
## border rocks + horizon monoliths carry the edge), gates at lane exits,
## plaza statues, deterministic and present on both themes.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("EDGE_FRAMING TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	var root := arena.get_node_or_null("edge_framing")
	if root == null:
		_fail("arena missing edge_framing node")
		print("EDGE_FRAMING TEST ", "PASS" if _ok else "FAIL")
		get_tree().quit(0 if _ok else 1)
		return

	var border := 0
	var posts := 0
	var lanes := 0
	var gates := 0
	var statues := 0
	var bad_ring := 0
	var bad_lane := 0
	var segs: Array = arena._lane_segments()
	var bases: Array = arena._map_data().get("base_positions", [])
	for c in root.get_children():
		var nm: String = c.name
		var pos: Vector3 = (c as Node3D).global_position
		var p2 := Vector2(pos.x, pos.z)
		if nm.begins_with("border_seg"):
			border += 1
			if pos.length() < 86.0 or pos.length() > 94.0:
				bad_ring += 1
			for b in bases:
				if p2.distance_to(Vector2(b.x, b.z)) < 11.9:
					bad_ring += 1
		elif nm.begins_with("border_post"):
			posts += 1
			for b in bases:
				if p2.distance_to(Vector2(b.x, b.z)) < 11.9:
					bad_ring += 1
		elif nm.begins_with("lane"):
			lanes += 1
			for seg in segs:
				if Terrain_dist(p2, seg[0], seg[1]) < 4.3:
					bad_lane += 1
			for b in bases:
				if p2.distance_to(Vector2(b.x, b.z)) < 11.5:
					bad_lane += 1
		elif nm.begins_with("gate"):
			gates += 1
		elif nm.begins_with("statue"):
			statues += 1

	if border != 0:
		_fail("border hedge ring removed by design (user 12-30), got %d segments" % border)
	if bad_ring > 0:
		_fail("%d border segments outside the 86-94 m ring or on a base" % bad_ring)
	if posts != 0:
		_fail("border hedge ring removed by design (user 12-30), got %d posts" % posts)
	if lanes != 0:
		_fail("lane hedge cubes should be removed by design, got %d" % lanes)
	if bad_lane > 0:
		_fail("%d lane strips infringe road/base clearance" % bad_lane)
	if gates != 18:
		_fail("6 gates x 3 boxes = 18 gate meshes, got %d" % gates)
	if statues != 6:
		_fail("2 statues x 3 boxes = 6 statue meshes, got %d" % statues)

	# Determinism: a second arena on the same map frames identically.
	var arena2: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena2.solo = true
	arena2.game_mode = "hero_arena"
	arena2.map_id = "summer_meadow"
	add_child(arena2)
	await get_tree().process_frame
	await get_tree().process_frame
	var root2 := arena2.get_node_or_null("edge_framing")
	if root2 == null or root2.get_child_count() != root.get_child_count():
		_fail("framing not deterministic")

	# Both themes build the framing.
	var arena3: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena3.solo = true
	arena3.game_mode = "hero_arena"
	arena3.map_id = "frosthaven"
	add_child(arena3)
	await get_tree().process_frame
	await get_tree().process_frame
	if arena3.get_node_or_null("edge_framing") == null:
		_fail("winter map missing edge_framing")

	print("EDGE_FRAMING TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)

func Terrain_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var T: Script = load("res://scripts/terrain.gd")
	return T.dist_to_seg(p, a, b)