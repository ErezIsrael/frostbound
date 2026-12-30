extends Node
## Headless test: win/lose condition — razing a Town Hall ends the game and
## shows the end screen. Solo: enemy hall down = victory, own hall down = defeat.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("WIN TEST FAIL: ", msg)

func _townhalls(arena) -> Dictionary:
	var th := {}
	for bid in arena.buildings:
		var b: Node3D = arena.buildings[bid]
		if b.kind == "townhall":
			th[b.side] = bid
	return th

func _new_arena() -> Node3D:
	var arena = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	return arena

func _ready() -> void:
	# Victory: raze the enemy (side 1) town hall.
	var a1 := _new_arena()
	await get_tree().process_frame
	await get_tree().process_frame
	var th1 := _townhalls(a1)
	if th1.size() < 2:
		_fail("expected 2 town halls, got %d" % th1.size())
		_finish()
		return
	a1.on_building_died(int(th1[1]))
	if not a1.game_over:
		_fail("razing the enemy town hall should end the game (victory)")
	if a1._end_overlay == null:
		_fail("victory end screen should appear")
	a1.queue_free()
	await get_tree().process_frame

	# Defeat: raze your own (side 0) town hall.
	var a2 := _new_arena()
	await get_tree().process_frame
	await get_tree().process_frame
	var th2 := _townhalls(a2)
	a2.on_building_died(int(th2[0]))
	if not a2.game_over:
		_fail("razing your own town hall should end the game (defeat)")
	if a2._end_overlay == null:
		_fail("defeat end screen should appear")
	a2.queue_free()
	await get_tree().process_frame

	# Regression + full chain: a unit-style 3-arg take_damage damages a
	# building; a lethal hit on the enemy hall triggers victory.
	var a3 := _new_arena()
	await get_tree().process_frame
	await get_tree().process_frame
	var th3 := _townhalls(a3)
	var hall3: Node3D = a3.buildings[th3[0]]
	var hp0: float = hall3.hp
	hall3.take_damage(50.0, "normal", 1)
	if hall3.hp >= hp0:
		_fail("building.take_damage(dmg, type, side) should damage the building")
	var enemy3: Node3D = a3.buildings[th3[1]]
	enemy3.take_damage(99999.0, "normal", 0)
	if not a3.game_over:
		_fail("destroying the enemy town hall should trigger victory")
	a3.queue_free()
	await get_tree().process_frame

	# End-to-end: a soldier in range of a weakened enemy hall destroys it
	# through the normal combat loop -> victory.
	var a4 := _new_arena()
	await get_tree().process_frame
	await get_tree().process_frame
	var th4 := _townhalls(a4)
	var enemy4: Node3D = a4.buildings[th4[1]]
	enemy4.hp = 5.0
	var atk_id: int = a4._next_unit_id
	a4._next_unit_id += 1
	a4._spawn_unit(atk_id, enemy4.global_position + Vector3(1.5, 0, 0), Color(0.2, 0.4, 0.9), 0, "soldier")
	var attacker: Node3D = a4.units[atk_id]
	attacker.set_attack_target(enemy4)
	await get_tree().create_timer(1.0).timeout
	if not a4.game_over:
		_fail("a soldier attacking the enemy hall should destroy it -> victory")

	_finish()

func _finish() -> void:
	print("WIN TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)