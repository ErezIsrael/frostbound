extends Node
## Headless test: A* navigation — a move order aimed straight through a
## building routes AROUND it (waypoints stay out of the footprint) instead of
## beelining; a clear corridor yields a near-straight path.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("PATHFINDING TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "classic"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	var hall: Node3D = null
	for id in arena.buildings:
		var b: Node3D = arena.buildings[id]
		if b != null and b.kind == "townhall":
			hall = b
			break
	if hall == null:
		_fail("no town hall to route around")
		print("PATHFINDING TEST ", "PASS" if _ok else "FAIL")
		get_tree().quit(0 if _ok else 1)
		return

	var hp := Vector2(hall.global_position.x, hall.global_position.z)
	var fp: Vector2 = Vector2(hall.nav_footprint().x, hall.nav_footprint().z) * 0.5 + Vector2(1.0, 1.0)
	# Aim straight through the hall.
	var path: Array = arena.nav_path(hall.global_position + Vector3(12, 0, 0),
			hall.global_position + Vector3(-12, 0, 0))
	if path.is_empty():
		_fail("nav_path should route around the hall, not give up")
	else:
		var inside := 0
		for w in path:
			var wp := Vector2(w.x, w.z)
			if abs(wp.x - hp.x) < fp.x and abs(wp.y - hp.y) < fp.y:
				inside += 1
		if inside > 0:
			_fail("path crosses the hall footprint (%d waypoints inside)" % inside)
		# Routing around should be longer than the 24 m straight line.
		var len := 0.0
		var prev := hall.global_position + Vector3(12, 0, 0)
		for w in path:
			len += Vector2(w.x - prev.x, w.z - prev.z).length()
			prev = w
		if len < 24.0:
			_fail("around-path shorter than straight line (%.1f)" % len)

	# Clear corridor (open ground away from bases/forest): near-straight.
	var straight: Array = arena.nav_path(Vector3(0, 0, 84), Vector3(12, 0, 84))
	if straight.is_empty():
		_fail("clear corridor should still path")
	else:
		# waypoints should not zigzag vertically much
		var dev := 0.0
		for w in straight:
			dev = maxf(dev, abs(w.z - 84.0))
		if dev > 6.0:
			_fail("clear corridor path deviates too far (%.1f)" % dev)

	print("PATHFINDING TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)