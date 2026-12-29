extends Node
## Headless test: Hero Arena squad escort AI (soldiers follow + defend the hero).

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("ESCORT TEST FAIL: ", msg)

func _of_type(arena, side: int, utype: String) -> Array:
	var out: Array = []
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == side and u.unit_type == utype:
			out.append(u)
	return out

func _ready() -> void:
	var arena = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	var heroes: Array = _of_type(arena, 0, "hero")
	var soldiers: Array = _of_type(arena, 0, "soldier")
	if heroes.is_empty():
		_fail("expected a side-0 hero in hero arena")
		_finish()
		return
	var hero: Node3D = heroes[0]

	# 1) Both squad soldiers are linked to the hero as their escort leader.
	if soldiers.size() < 2:
		_fail("expected 2 squad soldiers (got %d)" % soldiers.size())
	for i in soldiers.size():
		var sol_chk: Node3D = soldiers[i]
		if sol_chk.escort_leader != hero:
			_fail("squad soldier escort_leader should point at the hero")

	# 2) Escort follow: an idle soldier far from the hero closes the distance.
	if soldiers.is_empty():
		_finish()
		return
	var sol: Node3D = soldiers[0]
	sol.aggro_range = 0.0
	sol.combat_target = null
	sol.state = sol.State.IDLE
	hero.aggro_range = 0.0
	# Park the soldier well outside the follow radius, then let physics run.
	sol.global_position = hero.global_position + Vector3(20.0, 0, 0)
	var d0: float = sol.global_position.distance_to(hero.global_position)
	await get_tree().create_timer(1.2).timeout
	var d1: float = sol.global_position.distance_to(hero.global_position)
	if not (d1 < d0 - 0.5):
		_fail("escort soldier should close on the hero (%.2f -> %.2f)" % [d0, d1])

	_finish()

func _finish() -> void:
	print("ESCORT TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)