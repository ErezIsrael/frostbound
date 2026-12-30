extends Node
## Headless test: soft camera follow (C) — with follow on and a selection,
## the camera target drifts toward the selection centroid at a capped
## speed; with follow off it never moves; empty selection = no drift.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("CAMERA FOLLOW TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	# Centroid of side-0 soldiers + hero.
	var c := Vector3.ZERO
	var n := 0
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0:
			c += u.global_position
			n += 1
	c /= float(n)
	c.y = 0
	var ids: Array[int] = []
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0:
			ids.append(int(id))

	# Follow OFF: park the camera far away, nothing should drift.
	arena.follow_selected = false
	arena.cam_target = c + Vector3(60, 0, 60)
	var before: Vector3 = arena.cam_target
	await get_tree().create_timer(0.6).timeout
	if arena.cam_target.distance_to(before) > 0.01:
		_fail("follow off must not drift the camera")

	# Follow ON: drift toward the centroid, capped speed.
	arena.follow_selected = true
	arena._set_selection(ids)
	arena.cam_target = c + Vector3(60, 0, 60)
	await get_tree().create_timer(1.0).timeout
	var d: float = arena.cam_target.distance_to(c)
	if d > 80.0:
		_fail("follow should close on the selection (left at %.1f m)" % d)
	if d < 60.0:
		_fail("follow should not snap instantly (arrived in 1 s)")

	# Empty selection: no drift even with follow on.
	arena._clear_selection()
	var t0: Vector3 = arena.cam_target
	await get_tree().create_timer(0.5).timeout
	if arena.cam_target.distance_to(t0) > 0.01:
		_fail("empty selection must not drift")

	# Deadzone: a selection inside the deadzone must not move the camera.
	arena._set_selection(ids)
	arena.cam_target = c + Vector3(3.0, 0, 0)
	arena.follow_selected = true
	var t1: Vector3 = arena.cam_target
	await get_tree().create_timer(0.5).timeout
	if arena.cam_target.distance_to(t1) > 0.01:
		_fail("deadzone: camera moved on sub-deadzone selection offset")

	print("CAMERA FOLLOW TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)