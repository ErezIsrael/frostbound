extends Node
## Headless test: ME placement validation. Buildings may not sit ON the river
## or inside a tree canopy; open ground away from both stays buildable.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("PLACEMENT TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "classic"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().create_timer(1.5).timeout
	arena.my_side = 0
	arena.placement_kind = "farm"
	if arena.economy.has(0):
		arena.economy[0].gold = 100000.0

	# 1) a tree canopy blocks placement
	var tree: Node3D = null
	for id in arena.resources:
		var r: Node3D = arena.resources[id]
		if r.get("resource_type") == "lumber":
			tree = r
			break
	if tree == null:
		_fail("no lumber tree spawned")
	else:
		var tp: Vector3 = tree.global_position
		tp.y = 0.0
		if arena._placement_valid(tp, 0):
			_fail("placement on a tree was allowed")

	# 2) the river blocks placement (a centreline point has _river_dist == 0)
	var rl: Dictionary = arena._river_line()
	var n: Vector2 = rl["n"]
	var perp := Vector2(n.y, -n.x) * 30.0
	var on_river := Vector3(perp.x, 0.0, perp.y)
	if arena._river_dist(Vector2(on_river.x, on_river.z)) > 0.5:
		_fail("river test point is not on the centreline")
	if arena._placement_valid(on_river, 0):
		_fail("placement on the river was allowed")

	# 3) open ground is still buildable (the checks are not over-restrictive)
	var found_open := false
	for gx in range(-70, 71, 7):
		for gz in range(-70, 71, 7):
			var p := Vector3(float(gx), 0.0, float(gz))
			if arena._placement_valid(p, 0):
				found_open = true
				break
		if found_open:
			break
	if not found_open:
		_fail("no valid open-ground spot (placement over-restricted)")

	if _ok:
		print("PLACEMENT TEST PASS")
	get_tree().quit(0 if _ok else 1)