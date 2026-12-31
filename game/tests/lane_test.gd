extends Node
## Headless test: Hero Arena lane creeps + last-hit economy + respawn kit.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("LANE TEST FAIL: ", msg)

func _count_creeps(arena, side: int) -> int:
	var n := 0
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == side and u.unit_type == "creep":
			n += 1
	return n

func _first(arena, side: int, utype: String) -> Node3D:
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == side and u.unit_type == utype:
			return u
	return null

func _ready() -> void:
	var arena = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	# 1) The first lane wave spawned (3 creeps per side).
	if _count_creeps(arena, 0) < 3 or _count_creeps(arena, 1) < 3:
		_fail("lane wave should spawn 3 creeps per side (got %d/%d)" \
				% [_count_creeps(arena, 0), _count_creeps(arena, 1)])

	# 2) Last-hit gold: killing a side-1 creep with credit to side 0 pays +40.
	var enemy_creep := _first(arena, 1, "creep")
	if enemy_creep == null:
		_fail("no side-1 lane creep to test last hit")
		_finish()
		return
	var gold_before: int = arena.economy[0].gold
	enemy_creep.take_damage(99999.0, "normal", 0)
	if arena.economy[0].gold != gold_before + 40:
		_fail("last hit should pay +40 gold (got %d, expected %d)" \
				% [arena.economy[0].gold, gold_before + 40])

	# 3) Lane creeps march toward the enemy; passive gold trickles in.
	var scout := _first(arena, 0, "creep")
	var start_x: float = scout.global_position.x if scout != null else 0.0
	var gold_t0: int = arena.economy[0].gold
	await get_tree().create_timer(2.0).timeout
	if scout != null and is_instance_valid(scout) and scout.global_position.x <= start_x:
		_fail("side-0 lane creep should march toward the enemy (x %s -> %s)" \
				% [start_x, scout.global_position.x])
	if arena.economy[0].gold <= gold_t0:
		_fail("passive gold trickle should increase gold (%d -> %d)" \
				% [gold_t0, arena.economy[0].gold])

	# 4) Hero respawn keeps the kit (the altar is the respawn anchor).
	arena._spawn_building(0, "altar", arena._base_pos(0) + Vector3(0, 0, -8))
	var hero := _first(arena, 0, "hero")
	var kit_expected: String = arena._hero_kit_by_side.get(0, "")
	if hero == null or kit_expected == "":
		_fail("no player hero / kit to test respawn")
		_finish()
		return
	hero.take_damage(99999.0, "normal", 1)
	arena._hero_respawns[0] = 0.1
	await get_tree().create_timer(0.4).timeout
	var new_hero := _first(arena, 0, "hero")
	if new_hero == null:
		_fail("hero should respawn at the altar")
	elif str(new_hero.hero_kit) != kit_expected:
		_fail("respawned hero should keep kit '%s', got '%s'" % [kit_expected, new_hero.hero_kit])

	_finish()

func _finish() -> void:
	print("LANE TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)