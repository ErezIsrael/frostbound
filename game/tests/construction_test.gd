extends Node
## Headless test: building construction (user 12-28 — structures must be
## BUILT, not pop in). A placed building starts fragile + sunken + scaffolded
## + inert, finishes over the build timer (workers near the site accelerate
## it), and only then becomes functional.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("CONSTRUCTION TEST FAIL: ", msg)

func _count(arena: Node3D, u_side: int, utype: String) -> int:
	var n := 0
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == u_side and u.unit_type == utype:
			n += 1
	return n

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "classic"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	arena.economy[0].gold = 3000
	var bp: Vector3 = arena._base_pos(0)
	arena._place_building(0, "barracks", bp + Vector3(16, 0, 12))
	var barracks: Node3D = null
	for id in arena.buildings:
		var b: Node3D = arena.buildings[id]
		if b.side == 0 and b.kind == "barracks":
			barracks = b
			break
	if barracks == null:
		_fail("barracks not placed")
		return

	# 1) under construction: fragile, sunken, scaffolded.
	if not barracks.under_construction:
		_fail("placed building should start under construction")
	if barracks.hp >= barracks.max_hp:
		_fail("under-construction building should be fragile")
	if barracks.scale.x >= 0.99:
		_fail("under-construction building should be sunken (scale < 1)")
	if barracks._scaffold == null:
		_fail("under-construction building should have a scaffold")

	# 2) a worker parked at the site accelerates the build.
	var worker: Node3D = null
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.unit_type == "worker" and u.side == 0:
			worker = u
			break
	if worker != null:
		worker.global_position = barracks.global_position + Vector3(2, 0, 2)
		arena._tick_construction(0.016)
		if barracks.build_bonus <= 0.0:
			_fail("a worker at the site should accelerate the build")

	# 3) inert while raising: no training from it yet.
	var before := _count(arena, 0, "soldier")
	arena.economy[0].gold = 3000
	arena._train_unit(0, "soldier")
	if _count(arena, 0, "soldier") != before:
		_fail("should not train from a building still under construction")

	# 4) run the timer out -> finished + full + functional.
	for i in 300:
		arena._tick_construction(0.1)
		if not barracks.under_construction:
			break
	if barracks.under_construction:
		_fail("building should finish constructing")
	if absf(barracks.hp - barracks.max_hp) > 0.01:
		_fail("finished building should be at full hp")
	if absf(barracks.scale.x - 1.0) > 0.01:
		_fail("finished building should be full size")
	if barracks._scaffold != null and is_instance_valid(barracks._scaffold):
		_fail("scaffold should be gone after finishing")
	arena.economy[0].gold = 3000
	arena._train_unit(0, "soldier")
	if _count(arena, 0, "soldier") <= before:
		_fail("should train from a finished barracks")

	if _ok:
		print("CONSTRUCTION TEST PASS")
	get_tree().quit(0 if _ok else 1)