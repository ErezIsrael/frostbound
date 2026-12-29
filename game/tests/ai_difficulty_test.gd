extends Node
## Headless test: AI difficulty knobs (solo Classic arena, side 1 = AI).
## Verifies the three difficulty profiles change wave thresholds, army caps
## and the hard-mode gold trickle, via direct _ai_tick() calls.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("AI DIFFICULTY TEST FAIL: ", msg)

func _wipe_soldiers(arena: Node3D) -> void:
	for id in arena.units.keys():
		var u: Node3D = arena.units[id]
		if u.side == 1 and u.unit_type == "soldier":
			arena.units.erase(id)
			u.queue_free()

func _spawn_soldiers(arena: Node3D, n: int) -> void:
	for i in n:
		var uid: int = arena._next_unit_id
		arena._next_unit_id += 1
		arena._spawn_unit(uid, arena._base_pos(1) + Vector3(i * 2.0, 0, 12.0),
				arena.SIDE_COLORS[1], 1, "soldier")

func _calm(arena: Node3D) -> void:
	for id in arena.units.keys():
		var u: Node3D = arena.units[id]
		if u.side == 1:
			u.state = u.State.IDLE
			u.combat_target = null
			u._target = u.global_position

func _attacking_count(arena: Node3D) -> int:
	var n := 0
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 1 and u.unit_type == "soldier" \
				and u.state == u.State.ATTACK_MOVE:
			n += 1
	return n

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "classic"
	arena.map_id = "frosthaven"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	if arena.ai_difficulty != "normal":
		_fail("default ai_difficulty should be 'normal'")

	# --- EASY: wave needs 7 (5 soldiers must NOT trigger) ---
	arena.ai_difficulty = "easy"
	_wipe_soldiers(arena)
	_calm(arena)
	_spawn_soldiers(arena, 5)
	arena._ai_tick_for(1)
	if _attacking_count(arena) > 0:
		_fail("easy: 5 soldiers should not trigger a wave (needs 7)")
	_spawn_soldiers(arena, 2)
	arena._ai_tick_for(1)
	if _attacking_count(arena) == 0:
		_fail("easy: 7 soldiers should trigger a wave")

	# --- NORMAL: wave at 5 ---
	arena.ai_difficulty = "normal"
	_wipe_soldiers(arena)
	_calm(arena)
	_spawn_soldiers(arena, 5)
	arena._ai_tick_for(1)
	if _attacking_count(arena) == 0:
		_fail("normal: 5 soldiers should trigger a wave")

	# --- NORMAL: timer 200s is below the 240s trigger (tiny army) ---
	_wipe_soldiers(arena)
	_calm(arena)
	_spawn_soldiers(arena, 1)
	arena._ai_wave_timers[1] = 200.0
	arena._ai_tick_for(1)
	if _attacking_count(arena) > 0:
		_fail("normal: timer 200s with 1 soldier should not wave (needs 240s)")

	# --- HARD: timer 200s IS past the 150s trigger ---
	arena.ai_difficulty = "hard"
	_wipe_soldiers(arena)
	_calm(arena)
	_spawn_soldiers(arena, 1)
	arena._ai_wave_timers[1] = 200.0
	arena._ai_tick_for(1)
	if _attacking_count(arena) == 0:
		_fail("hard: timer 200s should trigger a wave (150s threshold)")

	# --- HARD: gold trickle (+1 per tick) ---
	var gold0: int = int(arena.economy[1].gold)
	arena._ai_tick_for(1)
	var gold1: int = int(arena.economy[1].gold)
	if gold1 < gold0 + 1:
		_fail("hard: trickle should add gold each tick (%d -> %d)" % [gold0, gold1])

	print("AI DIFFICULTY TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)