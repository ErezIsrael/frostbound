extends Node
## Headless test: mouse edge-pan drifts the camera target; centre cursor
## does nothing; headless (no mouse motion ever) never auto-pans.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("EDGE PAN TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	if arena._mouse_seen:
		_fail("headless runs must not see mouse motion")

	var vp := Vector2(1920, 1080)
	var d := 1.0

	# Left edge drifts -x.
	arena.cam_target = Vector3.ZERO
	arena._edge_pan(Vector2(5, 500), vp, d)
	if arena.cam_target.x >= 0.0:
		_fail("left edge should pan -x (got %.2f)" % arena.cam_target.x)

	# Right edge drifts +x.
	arena.cam_target = Vector3.ZERO
	arena._edge_pan(Vector2(vp.x - 5, 500), vp, d)
	if arena.cam_target.x <= 0.0:
		_fail("right edge should pan +x")

	# Top edge drifts -z, bottom edge +z.
	arena.cam_target = Vector3.ZERO
	arena._edge_pan(Vector2(900, 5), vp, d)
	if arena.cam_target.z >= 0.0:
		_fail("top edge should pan -z")
	arena.cam_target = Vector3.ZERO
	arena._edge_pan(Vector2(900, vp.y - 5), vp, d)
	if arena.cam_target.z <= 0.0:
		_fail("bottom edge should pan +z")

	# Centre cursor: no drift.
	arena.cam_target = Vector3(10, 0, 10)
	arena._edge_pan(Vector2(960, 540), vp, d)
	if arena.cam_target != Vector3(10, 0, 10):
		_fail("centre cursor should not drift")

	# One second of edge-pan moves roughly cam_pan_speed * 1.
	arena.cam_target = Vector3.ZERO
	arena._edge_pan(Vector2(5, 500), vp, 1.0)
	if absf(arena.cam_target.x + arena.cam_pan_speed) > 0.01:
		_fail("edge pan rate wrong: %.2f" % arena.cam_target.x)

	print("EDGE PAN TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)