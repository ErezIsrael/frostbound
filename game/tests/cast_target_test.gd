extends Node
## Headless test: point-spell targeting mode + ability hotkeys + death count.
## User playtest 12-26: clicking a magic button fired point spells at the
## button's screen position; now they arm a pending cast resolved by the
## next ground click. Hotkeys Q/W/E/R cast; ESC/right-click cancels.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("CAST TARGET TEST FAIL: ", msg)

func _key(kc: int) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = kc
	ev.pressed = true
	return ev

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	await get_tree().create_timer(1.5).timeout
	var hero: Node3D = null
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0 and u.unit_type == "hero":
			hero = u
	if hero == null:
		_fail("no side-0 hero")
		print("CAST TARGET TEST ", "PASS" if _ok else "FAIL")
		get_tree().quit(0 if _ok else 1)
		return
	var ids: Array = hero.kit_ability_ids()
	if ids.size() < 4:
		_fail("frost kit should have 4 ability ids, got %d" % ids.size())

	# 4 hotkey arms the point spell (ultimate, index 3) instead of firing it.
	arena._unhandled_input(_key(KEY_4))
	if arena._pending_point_cast.is_empty():
		_fail("R should arm the point spell")
	elif str(arena._pending_point_cast.get("spell", "")) != str(ids[3]):
		_fail("R armed the wrong spell: %s" % arena._pending_point_cast.get("spell"))
	# ESC cancels the pending cast.
	arena._unhandled_input(_key(KEY_ESCAPE))
	if not arena._pending_point_cast.is_empty():
		_fail("ESC should cancel a pending cast")
	# Arm again, then resolve with a ground click.
	arena._unhandled_input(_key(KEY_4))
	arena._resolve_pending_cast(hero.global_position + Vector3(5, 0, 0))
	if not arena._pending_point_cast.is_empty():
		_fail("resolve should clear the pending cast")
	if float(hero.ability_cds.get(str(ids[3]), 0.0)) <= 0.0:
		_fail("resolved cast should put the ultimate on cooldown")
	# Enemy-target spell (1) never arms a pending cast.
	arena._unhandled_input(_key(KEY_1))
	if not arena._pending_point_cast.is_empty():
		_fail("enemy-target spell should not arm a pending cast")
	# Death counter.
	hero.take_damage(99999.0, "siege", 1)
	await get_tree().create_timer(0.3).timeout
	if int(arena._hero_deaths.get(0, 0)) != 1:
		_fail("hero death should count, got %s" % arena._hero_deaths.get(0, null))

	# Classic hero: hotkeys 1/2 cast Holy Nova / Lay on Hands without a
	# selection (user 12-26: "the magic didn't have a shortcut" in normal game).
	var arena2: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena2.solo = true
	arena2.game_mode = "classic"
	arena2.map_id = "summer_meadow"
	add_child(arena2)
	await get_tree().create_timer(1.0).timeout
	var chero: Node3D = null
	for id in arena2.units:
		var u2: Node3D = arena2.units[id]
		if u2.side == 0 and u2.unit_type == "hero":
			chero = u2
	if chero == null:
		# Classic starts without a hero (trained at the Altar); spawn one.
		arena2._next_unit_id += 1
		arena2._spawn_unit(arena2._next_unit_id,
				arena2._base_pos(0) + Vector3(3, 0, 0), Color(0.2, 0.4, 0.9), 0, "hero")
		await get_tree().process_frame
		for id in arena2.units:
			var u3: Node3D = arena2.units[id]
			if u3.side == 0 and u3.unit_type == "hero":
				chero = u3
	if chero == null:
		_fail("classic: no side-0 hero")
	else:
		chero.level = 4
		arena2._unhandled_input(_key(KEY_1))
		if float(chero.nova_cooldown) <= 0.0:
			_fail("classic: hotkey 1 should cast Holy Nova")
		arena2._unhandled_input(_key(KEY_2))
		if float(chero.heal_cooldown) <= 0.0:
			_fail("classic: hotkey 2 should cast Lay on Hands")
	arena2.queue_free()

	print("CAST TARGET TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)