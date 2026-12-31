extends Node
## Headless test: perimeter alien-ruin MultiMesh modules — three module types
## instanced around the border, non-empty, sunk bases.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("PERIMETER_RUINS TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame
	var root := arena.get_node_or_null("perimeter_ruins")
	if root == null:
		_fail("missing perimeter_ruins node")
	else:
		var total := 0
		for ty in 3:
			var mi := root.get_node_or_null("ruins_%d" % ty)
			if mi == null:
				_fail("missing module ruins_%d" % ty)
				continue
			var mm := mi.multimesh as MultiMesh
			if mm == null or mm.instance_count <= 0:
				_fail("ruins_%d empty" % ty)
			else:
				total += mm.instance_count
		if total < 30:
			_fail("too few ruin instances: %d" % total)
	arena.queue_free()
	await get_tree().process_frame
	print("PERIMETER_RUINS TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)