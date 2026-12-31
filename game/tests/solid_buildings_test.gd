extends Node
## Headless test: solid buildings (user 12-29) — soldier/heroes/workers never
## enter a footprint, slide around it, and workers deposit at the wall with
## a beat instead of walking through the hall.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("SOLID_BUILDINGS TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "classic"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame
	arena._place_building(0, "townhall", Vector3(0, 0, 0))
	var hall: Node3D = null
	for bid in arena.buildings:
		var b: Node3D = arena.buildings[bid]
		if b.kind == "townhall" \
				and Vector2(b.global_position.x, b.global_position.z).length() < 1.0:
			hall = b
	if hall == null:
		_fail("test town hall not placed at the origin")
		print("SOLID_BUILDINGS TEST ", "PASS" if _ok else "FAIL")
		get_tree().quit(0 if _ok else 1)
		return
	var fp: Vector3 = hall.nav_footprint()
	var rad: float = maxf(fp.x, fp.z) * 0.5

	# --- 1) soldier ordered straight through the hall slides around it ---
	var uid: int = arena._next_unit_id
	arena._next_unit_id += 1
	arena._spawn_unit(uid, Vector3(0, 0, 12),
			arena.SIDE_COLORS[0], 0, "soldier", {})
	var s: Node3D = arena.units[uid]
	s.set_move_target(Vector3(0, 0, -12))
	var min_d := 1e9
	var frames := 0
	while frames < 1500 and s.global_position.z > -rad - 1.0:
		await get_tree().process_frame
		frames += 1
		var d: float = Vector2(s.global_position.x, s.global_position.z) \
				.distance_to(Vector2(hall.global_position.x, hall.global_position.z))
		min_d = minf(min_d, d)
		if d < rad + 0.3:
			_fail("soldier inside the footprint (d=%.2f, wall=%.2f)" % [d, rad])
	if s.global_position.z > -rad - 0.5:
		_fail("soldier stalled at the wall instead of sliding around (z=%.1f, min_d=%.2f)"
				% [s.global_position.z, min_d])

	# --- 2) hero slides around too ---
	var uid2: int = arena._next_unit_id
	arena._next_unit_id += 1
	arena._spawn_unit(uid2, Vector3(6, 0, 10),
			arena.SIDE_COLORS[0], 0, "hero", {"kit": "orr"})
	var h: Node3D = arena.units[uid2]
	h.set_move_target(Vector3(-6, 0, -10))
	for i in 600:
		await get_tree().process_frame
		var d2: float = Vector2(h.global_position.x, h.global_position.z) \
				.distance_to(Vector2(hall.global_position.x, hall.global_position.z))
		if d2 < rad + 0.3:
			_fail("hero inside the footprint (d=%.2f)" % d2)
			break

	# --- 3) worker deposits at the wall with a beat, not through it ---
	var gold_before: int = arena.economy[0].gold
	var uid3: int = arena._next_unit_id
	arena._next_unit_id += 1
	arena._spawn_unit(uid3, Vector3(0, 0, 9),
			arena.SIDE_COLORS[0], 0, "worker", {})
	var w: Node3D = arena.units[uid3]
	w.carrying = 10
	w.carry_type = "gold"
	w.dropoff = hall
	w.state = w.State.GO_DROPOFF
	var saw_deposit := false
	for i in 900:
		await get_tree().process_frame
		if w.state == w.State.DEPOSITING:
			saw_deposit = true
		if arena.economy[0].gold > gold_before:
			break
	if not saw_deposit:
		_fail("worker never entered the deposit beat")
	if arena.economy[0].gold <= gold_before:
		_fail("deposit never paid out (gold %d -> %d)"
				% [gold_before, arena.economy[0].gold])
	var dw: float = Vector2(w.global_position.x, w.global_position.z) \
			.distance_to(Vector2(hall.global_position.x, hall.global_position.z))
	if dw < rad + 0.3:
		_fail("worker ended up inside the hall (d=%.2f)" % dw)

	_barracks_lock()
	print("SOLID_BUILDINGS TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)

func _barracks_lock() -> void:
	# 12-31 report fix lock: the barracks GLB is a sprawling compound
	# (~10 m across) — the footprint must stay wide or soldiers stand
	# visually inside the walls (push radius = max(fp)*0.5 + margin).
	var bscript: Script = load("res://scripts/building.gd")
	var sizes: Dictionary = bscript.SIZES
	var fp: Vector3 = sizes["barracks"]
	if maxf(fp.x, fp.z) < 9.0:
		_fail("barracks footprint shrank back (max fp %.1f < 9)" % maxf(fp.x, fp.z))