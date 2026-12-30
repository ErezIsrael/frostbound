extends Node
## Headless test: chunk 5 pack the plazas — deterministic rim prop clusters
## per base (crates, tent, training dummy, banner poles), clear of both lane
## corridors and inside the plaza disc, on every map.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("PLAZA_PACKING TEST FAIL: ", msg)

func _check_map(map_id: String) -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = map_id
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame
	var root := arena.get_node_or_null("plaza_props")
	if root == null:
		_fail("%s: missing plaza_props root" % map_id)
		return
	var n := 0
	for c in root.get_children():
		if String(c.name).begins_with("plaza_prop_"):
			n += 1
	# Only ACTIVE base slots get rim clusters (orphan plates at unused LAN
	# slots read as stray geometry — advisor round 5).
	var bases: int = arena._active_base_slots().size()
	if n < bases * 6:
		_fail("%s: expected >=%d rim props, got %d" % [map_id, bases * 6, n])
	var crates := 0
	var tents := 0
	for c in root.get_children():
		var s: Script = c.get_script()
		if s != null and s.resource_path == "res://scripts/deco.gd":
			if c.deco_key == "crate":
				crates += 1
			elif c.deco_key == "tent":
				tents += 1
	if crates < bases * 2 or tents < bases:
		_fail("%s: crate/tent cluster incomplete (%d/%d)" % [map_id, crates, tents])
	# Gate fix (8b68de5 cycle 1): every rim prop must clear both lane
	# corridors (4.2 m) and stay inside the plaza disc (8.0 m from base).
	var segs: Array = arena._lane_segments()
	var T: Script = load("res://scripts/terrain.gd")
	var bpos: Array = arena._map_data().get("base_positions", [])
	for bi in bases:
		var bp: Vector3 = bpos[bi]
		for c in root.get_children():
			if not String(c.name).begins_with("plaza_prop_%d_" % bi):
				continue
			var pos: Vector3 = c.global_position
			var pv := Vector2(pos.x, pos.z)
			for seg in segs:
				if T.dist_to_seg(pv, seg[0], seg[1]) < 4.2:
					_fail("%s: %s sits on a lane corridor" % [map_id, c.name])
			if pv.distance_to(Vector2(bp.x, bp.z)) > 8.0:
				_fail("%s: %s outside the plaza disc" % [map_id, c.name])

func _ready() -> void:
	for map_id in ["summer_meadow", "frosthaven", "twin_lanes"]:
		await _check_map(map_id)
	# Determinism: same map builds the same clusters.
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame
	var root := arena.get_node_or_null("plaza_props")
	var n1 := root.get_child_count()
	var arena2: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena2.solo = true
	arena2.game_mode = "hero_arena"
	arena2.map_id = "summer_meadow"
	add_child(arena2)
	await get_tree().process_frame
	await get_tree().process_frame
	if arena2.get_node_or_null("plaza_props").get_child_count() != n1:
		_fail("plaza packing not deterministic")

	print("PLAZA_PACKING TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)