extends Node
## Headless test: attack-move sieges buildings (12-31 report: "enemy
## soldiers don't ever attack buildings" — AI waves marched to the player
## base and never razed it). Stance semantics: ATTACK_MOVE acquires
## structures inside aggro range; IDLE (defend) stays unit-only.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("SIEGE TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "classic"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame
	# Isolate: move every enemy unit far away so only buildings remain.
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 1:
			u.global_position = Vector3(-95.0, 0.0, -95.0)
	var hall: Node3D = null
	for id in arena.buildings:
		var b: Node3D = arena.buildings[id]
		if b.side == 1 and b.kind == "townhall":
			hall = b
	if hall == null:
		_fail("no enemy town hall")
		get_tree().quit(0 if _ok else 1)
		return
	var uid: int = arena._next_unit_id
	arena._next_unit_id += 1
	arena._spawn_unit(uid, hall.global_position + Vector3(5.0, 0.0, 0.0),
			arena.SIDE_COLORS[0], 0, "soldier", {})
	var s: Node3D = arena.units[uid]
	# IDLE stance: no building acquisition (defend stays unit-only).
	arena._acquire_targets()
	if s.combat_target == hall:
		_fail("idle soldier acquired a building (defend stance must not)")
	# ATTACK_MOVE stance: the hall in range is acquired.
	s.set_attack_move(hall.global_position + Vector3(2.0, 0.0, 0.0))
	arena._acquire_targets()
	if s.combat_target != hall:
		_fail("attack-move soldier did not acquire the hall in range (target=%s)"
				% str(s.combat_target))
	# Far outside aggro: no acquisition even in attack-move.
	s.combat_target = null
	s.global_position = hall.global_position + Vector3(30.0, 0.0, 0.0)
	s.set_attack_move(Vector3(60.0, 0.0, 60.0))
	arena._acquire_targets()
	if s.combat_target == hall:
		_fail("soldier acquired a building 30 m away (outside aggro)")
	print("SIEGE TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)