extends Node
## Headless smoke test: AI-vs-AI balance mode — both sides run the AI tick;
## side 0 must actually build/train (proves the parameterized tick drives
## the player side too, not just side 1).

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("AI V AI TEST FAIL: ", msg)

func _count(arena: Node3D, side: int, utype: String) -> int:
	var n := 0
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == side and u.unit_type == utype:
			n += 1
	return n

func _buildings(arena: Node3D, side: int) -> int:
	var n := 0
	for id in arena.buildings:
		var b: Node3D = arena.buildings[id]
		if b.side == side:
			n += 1
	return n

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "classic"
	arena.map_id = "frosthaven"
	arena.ai_sides = [0, 1]
	add_child(arena)
	await get_tree().create_timer(12.0).timeout

	# Side-0 AI: base building + workers exist at t=0; after ~4 ticks it
	# should have added a structure and/or trained troops.
	var b0 := _buildings(arena, 0)
	var s0 := _count(arena, 0, "soldier")
	var w0 := _count(arena, 0, "worker")
	print("ai_v_ai: side0 buildings=%d soldiers=%d workers=%d" % [b0, s0, w0])
	if b0 <= 1 and s0 <= 2 and w0 <= 3:
		_fail("side-0 AI did nothing (buildings=%d soldiers=%d workers=%d)" \
				% [b0, s0, w0])
	# Side 1 unchanged behavior.
	if _buildings(arena, 1) <= 1:
		_fail("side-1 AI regressed")

	print("AI V AI TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)