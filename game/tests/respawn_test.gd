extends Node
## Headless test: hero respawn rules — Dota mode respawns at the base
## (fountain) since buildings are banned there; Classic keeps the traditional
## altar requirement (no altar = keeps retrying, never respawns).

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("RESPAWN TEST FAIL: ", msg)

func _ready() -> void:
	# --- Dota mode: base respawn + squad re-link ---
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	var hero: Node3D = null
	var squad: Array = []
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0 and u.unit_type == "hero":
			hero = u
		elif u.side == 0 and u.unit_type == "soldier":
			squad.append(u)
	if hero == null:
		_fail("no hero in hero arena")
		return
	hero.take_damage(999999.0, "magic", 1)
	if not arena._hero_respawns.has(0):
		_fail("hero death should schedule a respawn")
	arena._hero_respawns[0] = 0.1
	arena._tick_hero_respawns(0.2)
	var reborn: Node3D = null
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0 and u.unit_type == "hero":
			reborn = u
	if reborn == null:
		_fail("hero should respawn at the base in Dota mode")
	elif reborn.global_position.distance_to(arena._base_pos(0)) > 20.0:
		_fail("respawn should happen near the base fountain")
	else:
		var linked := 0
		for s in squad:
			if is_instance_valid(s) and s.escort_leader == reborn:
				linked += 1
		if linked == 0:
			_fail("squad should re-link to the respawned hero")

	# --- Classic: no altar = no respawn (traditional rule preserved) ---
	var arena2: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena2.solo = true
	arena2.game_mode = "classic"
	arena2.map_id = "frosthaven"
	add_child(arena2)
	await get_tree().process_frame
	await get_tree().process_frame
	var uid: int = arena2._next_unit_id
	arena2._next_unit_id += 1
	arena2._spawn_unit(uid, arena2._base_pos(1) + Vector3(0, 0, 6),
			arena2.SIDE_COLORS[1], 1, "hero")
	var h2: Node3D = arena2.units[uid]
	h2.take_damage(999999.0, "magic", 0)
	arena2._hero_respawns[1] = 0.1
	arena2._tick_hero_respawns(0.2)
	var again := 0
	for id in arena2.units:
		var u: Node3D = arena2.units[id]
		if u.side == 1 and u.unit_type == "hero":
			again += 1
	if again != 0:
		_fail("classic hero without an altar must not respawn (got %d)" % again)
	if not arena2._hero_respawns.has(1):
		_fail("classic hero without altar should keep retrying")

	print("RESPAWN TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)