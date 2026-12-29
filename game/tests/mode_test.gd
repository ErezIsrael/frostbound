extends Node
## Headless test: two-mode config + Hero Arena setup.
## Classic-mode behavior is guarded separately by solo_test.tscn.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("MODE TEST FAIL: ", msg)

func _count(arena, side: int, utype: String) -> int:
	var n := 0
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == side and u.unit_type == utype:
			n += 1
	return n

func _ready() -> void:
	var GC = load("res://scripts/game_config.gd")

	# 1) Config integrity: every mode references maps that exist.
	for mode_id in GC.MODES:
		for map_id in GC.MODES[mode_id].maps:
			if not GC.MAPS.has(map_id):
				_fail("mode '%s' references missing map '%s'" % [mode_id, map_id])
		if GC.first_map_for_mode(mode_id) == "":
			_fail("mode '%s' has no valid map" % mode_id)

	# 2) Hero Arena: hero + squad at base, no workers, compact bases.
	var arena = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	var b0: Vector3 = arena._base_pos(0)
	var b1: Vector3 = arena._base_pos(1)
	if abs(b0.x + 30.0) > 0.01 or abs(b1.x - 30.0) > 0.01:
		_fail("twin_lanes bases wrong: %s / %s" % [b0, b1])

	if _count(arena, 0, "hero") != 1:
		_fail("hero_arena side 0 should have 1 hero, got %d" % _count(arena, 0, "hero"))
	if _count(arena, 0, "worker") != 0:
		_fail("hero_arena side 0 should have 0 workers, got %d" % _count(arena, 0, "worker"))
	if _count(arena, 0, "soldier") != 2:
		_fail("hero_arena side 0 should have 2 soldiers, got %d" % _count(arena, 0, "soldier"))
	if _count(arena, 1, "hero") != 1:
		_fail("hero_arena side 1 (AI) should have 1 hero, got %d" % _count(arena, 1, "hero"))

	# 3) Run long enough for one AI tick (~2.5s) to catch hero_arena AI crashes.
	await get_tree().create_timer(3.0).timeout

	print("MODE TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)