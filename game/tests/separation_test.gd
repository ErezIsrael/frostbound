extends Node
## Headless test: soft separation — stacked units spread apart instead of
## occupying the same point, but melee engagement still happens (separation
## radius stays under attack range).

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("SEPARATION TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	# Spawn 6 extra soldiers all on one point.
	var base: Vector3 = arena._base_pos(0) + Vector3(0, 0, 14)
	var spawned: Array = []
	for i in 6:
		var uid: int = arena._next_unit_id
		arena._next_unit_id += 1
		arena._spawn_unit(uid, base, arena.SIDE_COLORS[0], 0, "soldier")
		spawned.append(arena.units[uid])

	await get_tree().create_timer(1.2).timeout

	var min_d := 1e9
	for i in spawned.size():
		for j in range(i + 1, spawned.size()):
			var a: Node3D = spawned[i]
			var b: Node3D = spawned[j]
			if a == null or b == null or not is_instance_valid(a) \
					or not is_instance_valid(b):
				continue
			var d: float = a.global_position.distance_to(b.global_position)
			min_d = minf(min_d, d)
	if min_d < 0.6:
		_fail("stacked units should spread apart (min dist %.2f)" % min_d)

	# Combat still engages: two enemies 1.5 m apart fight (range 1.9 > 1.1).
	var e1: int = arena._next_unit_id
	arena._next_unit_id += 1
	arena._spawn_unit(e1, base + Vector3(0, 0, 30), arena.SIDE_COLORS[1], 1, "soldier")
	var e2: int = arena._next_unit_id
	arena._next_unit_id += 1
	arena._spawn_unit(e2, base + Vector3(1.5, 0, 30), arena.SIDE_COLORS[0], 0, "soldier")
	var u1: Node3D = arena.units[e1]
	u1.combat_target = arena.units[e2]
	u1.state = u1.State.ATTACK
	await get_tree().create_timer(0.8).timeout
	if u1.hp >= u1.max_hp and arena.units.has(e2):
		var e2n: Node3D = arena.units[e2]
		if e2n != null and e2n.hp >= e2n.max_hp:
			_fail("melee at 1.5 m should still land hits (separation too strong?)")

	print("SEPARATION TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)