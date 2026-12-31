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

	# Road-ride lift (user 12-30: "soldiers under a path"): a lane-ribbon
	# midpoint away from the plaza trim rides ground + lift; open grass does not.
	var segs3: Array = arena._lane_segments()
	if segs3.size() > 0:
		var mid := (Vector2(segs3[0][0].x, segs3[0][0].y) \
				+ Vector2(segs3[0][1].x, segs3[0][1].y)) / 2.0
		var far_base := true
		for bi in arena._active_base_slots():
			var bpv: Vector3 = arena._map_data()["base_positions"][bi]
			if mid.distance_to(Vector2(bpv.x, bpv.z)) < 13.0:
				far_base = false
		if far_base and arena.road_lift_at(mid) < 0.3:
			_fail("road midpoint should ride the lifted ribbon (%.2f)" \
					% arena.road_lift_at(mid))
	if arena.road_lift_at(Vector2(0, -90)) != 0.0:
		_fail("grass far from roads should ride at ground level")
	# River ford ride (same report): a point on the river centerline rides the
	# water surface, not under it.
	var ford := Vector2.ZERO
	var on_river := false
	for t in range(0, 61, 2):
		var p := Vector2(t * 0.7, -t * 0.7)
		if arena._river_dist(p) < 0.5:
			ford = p
			on_river = true
			break
	if on_river and arena.road_lift_at(ford) < 0.35:
		_fail("river centerline should ride the water surface (%.2f)" \
				% arena.road_lift_at(ford))

	print("PATHFINDING TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)