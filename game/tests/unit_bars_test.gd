extends Node
## Headless test: P10 overhead unit bars — heroes/soldiers/workers always
## carry a projected name+level+HP bar; creeps appear once damaged or
## selected; bars cull beyond BAR_DIST and clean up on death.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("UNIT_BARS TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	var layer := arena.get_node_or_null("unit_bars_layer")
	if layer == null:
		_fail("arena missing unit_bars_layer")
		print("UNIT_BARS TEST ", "PASS" if _ok else "FAIL")
		get_tree().quit(0 if _ok else 1)
		return

	var vis := 0
	for uid in arena._bar_pool:
		if arena._bar_pool[uid].visible:
			vis += 1
	if vis < 2:
		_fail("hero + squad bars should be visible at base, got %d" % vis)

	# Crowd declutter: unselected non-hero units keep the HP bar but hide the
	# name, so a clash never prints ten overlapping labels (<=3 shown).
	var names := 0
	for uid in arena._bar_pool:
		var c0: Control = arena._bar_pool[uid]
		var l0: Label = c0.get_child(0)
		if c0.visible and l0.visible:
			names += 1
	if names > 3:
		_fail("crowd declutter: too many visible name labels, got %d" % names)

	var hero_uid := -1
	for uid in arena.units:
		if arena.units[uid].unit_type == "hero":
			hero_uid = uid
	if hero_uid >= 0:
		var lbl: Label = arena._bar_pool[hero_uid].get_child(0)
		if not (lbl.text.begins_with("Orr Arbiter Lv.")
				or lbl.text.begins_with("Vess Skirmisher Lv.")
				or lbl.text.begins_with("Ninth Weaver Lv.")
				or lbl.text.begins_with("Veil Hunter Lv.")
				or lbl.text.begins_with("Hero Lv.")):
			_fail("hero bar name should carry kit+level, got %s" % lbl.text)
	else:
		_fail("no hero in hero_arena start")

	# Creep visibility rule: full hp hidden, damaged visible, far hidden,
	# dead cleaned.
	var cid := 9000
	arena._spawn_unit(cid, arena._base_pos(0) + Vector3(6, 0, 6),
			Color(0.9, 0.3, 0.2), 1, "creep", {})
	await get_tree().process_frame
	await get_tree().process_frame
	var cu: Node3D = arena.units.get(cid)
	if cu == null:
		_fail("test creep spawn failed")
	else:
		var c: Control = arena._bar_pool.get(cid)
		if c != null and c.visible:
			_fail("full-hp creep bar should stay hidden")
		cu.take_damage(10.0, "normal", 0)
		await get_tree().process_frame
		await get_tree().process_frame
		c = arena._bar_pool.get(cid)
		if c == null or not c.visible:
			_fail("damaged creep bar should appear")
		cu.global_position = arena.camera.global_position + Vector3(200, 0, 0)
		await get_tree().process_frame
		await get_tree().process_frame
		c = arena._bar_pool.get(cid)
		if c != null and c.visible:
			_fail("creep bar beyond BAR_DIST should hide")
		cu.take_damage(99999.0, "normal", 0)
		await get_tree().process_frame
		await get_tree().process_frame
		await get_tree().process_frame
		if arena._bar_pool.has(cid):
			_fail("dead creep bar should leave the pool")

	# Classic mode: workers carry bars too.
	var arena2: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena2.solo = true
	arena2.game_mode = "classic"
	arena2.map_id = "summer_meadow"
	add_child(arena2)
	await get_tree().process_frame
	await get_tree().process_frame
	var wvis := 0
	for uid in arena2._bar_pool:
		var u: Node3D = arena2.units.get(uid)
		if u != null and u.unit_type == "worker" \
				and arena2._bar_pool[uid].visible:
			wvis += 1
	if wvis < 2:
		_fail("classic worker bars should be visible, got %d" % wvis)

	print("UNIT_BARS TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)