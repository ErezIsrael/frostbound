extends Node
## Headless test: the stuck breaker (12-31 report "worker is stuck"). A
## moving state can reach an equilibrium — _steer_around's tangential slide
## orbits a building wall head-on — and the unit then freezes solid. The
## breaker re-paths around statics on the nav grid after STUCK_BREAK_S of no
## movement; these probes put a worker in each equilibrium and require it to
## escape to its target.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("STUCK TEST FAIL: ", msg)

func _worker(arena, uid: int, at: Vector3) -> Node3D:
	arena._next_unit_id = uid
	arena._spawn_unit(uid, at, arena.SIDE_COLORS[0], 0, "worker", {})
	var u: Node3D = arena.units[uid]
	u.state = u.State.GO_RESOURCE
	u.resource = null
	u._target = Vector3(0.0, 0.0, -6.0)
	return u

func _run_until(arena, u: Node3D, goal: Vector3, rad: float,
		max_frames: int) -> bool:
	for i in max_frames:
		await get_tree().physics_frame
		if Vector2(u.global_position.x - goal.x,
				u.global_position.z - goal.z).length() < rad:
			return true
	return false

func _ready() -> void:
	var arena = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "classic"
	arena.map_id = "summer_meadow"
	arena.no_construction = true
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame
	arena._place_building(0, "townhall", Vector3(0, 0, 0))

	# 1) head-on orbit: worker north of the hall, target south behind it.
	var w1 := _worker(arena, 900, Vector3(0.0, 0.0, 6.0))
	if not await _run_until(arena, w1, Vector3(0.0, 0.0, -6.0), 1.5, 2400):
		_fail("orbiting worker never escaped to its target (pos=%s)"
				% str(w1.global_position))
	if not w1._stuck_path.is_empty():
		_fail("stuck path not cleared on arrival")

	# 2) pair at one point, same target behind the wall: pull/push equilibrium.
	var w2 := _worker(arena, 901, Vector3(-0.4, 0.0, 4.0))
	var w3 := _worker(arena, 902, Vector3(0.4, 0.0, 4.0))
	var ok2 := false
	for i in 2400:
		await get_tree().physics_frame
		var d2 := Vector2(w2.global_position.x, w2.global_position.z) \
				.distance_to(Vector2(0.0, -6.0))
		var d3 := Vector2(w3.global_position.x, w3.global_position.z) \
				.distance_to(Vector2(0.0, -6.0))
		if d2 < 2.5 and d3 < 2.5:
			ok2 = true
			break
	if not ok2:
		_fail("paired workers never escaped (d2=%s d3=%s)"
				% [str(w2.global_position), str(w3.global_position)])

	# 3) a fresh order resets the breaker.
	w1._stuck_t = 1.5
	w1._stuck_path = [Vector3(1.0, 0.0, 1.0)]
	w1.set_move_target(Vector3(20.0, 0.0, 20.0))
	if not w1._stuck_path.is_empty() or w1._stuck_t != 0.0:
		_fail("new order did not reset the stuck breaker")

	# 4) mechanism gate (gate e8d0d1e obs): force the window at an orbiting
	# position and require the breaker to INSTALL and FOLLOW a nav path —
	# the escape cases above can pass via plain steering, so this proves
	# the mechanism itself fires.
	var w4 := _worker(arena, 903, Vector3(0.0, 0.0, 6.0))
	w4._stuck_t = 2.0
	w4._stuck_last = w4.global_position   # tracking must ACCUMULATE, not reset
	await get_tree().physics_frame
	if w4._stuck_path.is_empty():
		_fail("forced stuck window did not install a nav path")
	var psize: int = w4._stuck_path.size()
	var p0 := w4.global_position
	var shrank := false
	for i in 90:
		await get_tree().physics_frame
		if w4._stuck_path.size() < psize or p0.distance_squared_to(
				w4.global_position) > 4.0:
			shrank = true
			break
	if not shrank:
		_fail("breaker installed a path but never followed it")
	if not await _run_until(arena, w4, Vector3(0.0, 0.0, -6.0), 1.5, 2400):
		_fail("breaker-followed worker never reached its target")

	print("STUCK TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)