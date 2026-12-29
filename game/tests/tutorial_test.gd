extends Node
## Headless test: P6 tutorial beats — steps advance on the guiding actions
## in both modes, and the HUD hint line shows the current step.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("TUTORIAL TEST FAIL: ", msg)

func _ready() -> void:
	# --- Classic: worker -> barracks -> soldier -> first kill ---
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "classic"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	if arena.tutorial_step != 0:
		_fail("tutorial should start at step 0")
	arena.economy[0].gold = 1000
	arena._train_unit(0, "worker")
	if arena.tutorial_step != 1:
		_fail("training a worker should advance to step 1 (got %d)" % arena.tutorial_step)
	arena._place_building(0, "barracks", arena._base_pos(0) + Vector3(8, 0, -10))
	if arena.tutorial_step != 2:
		_fail("building a barracks should advance to step 2 (got %d)" % arena.tutorial_step)
	arena.economy[0].gold = 1000
	arena._train_unit(0, "soldier")
	if arena.tutorial_step != 2:
		_fail("soldier training should not skip the attack step (got %d)" \
				% arena.tutorial_step)
	# First enemy kill advances the attack step.
	var eid: int = arena._next_unit_id
	arena._next_unit_id += 1
	arena._spawn_unit(eid, arena._base_pos(1) + Vector3(0, 0, 6),
			arena.SIDE_COLORS[1], 1, "soldier")
	var e: Node3D = arena.units[eid]
	e.take_damage(999999.0, "magic", 0)
	if arena.tutorial_step != 3:
		_fail("first enemy kill should advance to step 3 (got %d)" \
				% arena.tutorial_step)

	# --- Hero Arena: last hit -> buy -> cast ---
	var arena2: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena2.solo = true
	arena2.game_mode = "hero_arena"
	arena2.map_id = "twin_lanes"
	add_child(arena2)
	await get_tree().process_frame
	await get_tree().process_frame
	if arena2.tutorial_step != 0:
		_fail("arena tutorial should start at step 0")
	var cid: int = arena2._next_unit_id
	arena2._next_unit_id += 1
	arena2._spawn_unit(cid, arena2._base_pos(1) + Vector3(0, 0, 6),
			Color(0.45, 0.35, 0.25), 1, "creep", {"bounty": 40})
	var c: Node3D = arena2.units[cid]
	c.take_damage(999999.0, "magic", 0)
	if arena2.tutorial_step != 1:
		_fail("last hit should advance to step 1 (got %d)" % arena2.tutorial_step)
	arena2.economy[0].gold = 500
	arena2.buy_item(0, 0)
	if arena2.tutorial_step != 2:
		_fail("buying an item should advance to step 2 (got %d)" \
				% arena2.tutorial_step)
	var hero: Node3D = arena2._hero_for_side(0)
	if hero != null:
		arena2._apply_cast(hero.unit_id, "stasis_strike", -1,
				arena2._base_pos(1))
		if arena2.tutorial_step != 3:
			_fail("casting should advance to step 3 (got %d)" \
					% arena2.tutorial_step)

	# HUD hint line shows the current step.
	var hud := _find_hud(arena2)
	if hud != null and hud.hint_label != null:
		await get_tree().process_frame
		if not hud.hint_label.text.begins_with("▶"):
			_fail("hint line should show the tutorial step (got '%s')" \
					% hud.hint_label.text)

	print("TUTORIAL TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)

func _find_hud(arena: Node3D) -> Node:
	for c in arena.get_children():
		if c is CanvasLayer and c.get_script() != null \
				and c.get_script().resource_path == "res://scripts/hud.gd":
			return c
	return null