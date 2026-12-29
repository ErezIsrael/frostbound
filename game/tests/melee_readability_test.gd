extends Node
## Headless test: melee readability pass (backlog 12-27 evening #2) —
## wind-up telegraph delay before the blow lands + impact knockback spacing.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("MELEE READABILITY TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame
	var uid_a: int = arena._next_unit_id
	arena._next_unit_id += 1
	var uid_b: int = arena._next_unit_id
	arena._next_unit_id += 1
	arena._spawn_unit(uid_a, Vector3(-1, 0, 0), arena.SIDE_COLORS[0], 0, "soldier")
	arena._spawn_unit(uid_b, Vector3(1, 0, 0), arena.SIDE_COLORS[1], 1, "soldier")
	var ua: Node3D = arena.units[uid_a]
	var ub: Node3D = arena.units[uid_b]
	ua.combat_target = ub
	ub.combat_target = ua
	ua.state = ua.State.ATTACK
	ub.state = ub.State.ATTACK

	# --- 1) The blow lands ~0.2 s AFTER the swing commits (wind-up tell) ---
	var committed := false
	var victim_hp0 := 0.0
	var frames_since := -1
	var pos_before := Vector3.ZERO
	var hit_dir := Vector3.ZERO
	for i in 360:
		await get_tree().physics_frame
		if not committed:
			if ua._windup > 0.0:
				committed = true
				victim_hp0 = ub.hp
				pos_before = ub.global_position
				hit_dir = ub.global_position - ua.global_position
				hit_dir.y = 0.0
				if hit_dir.length() > 0.001:
					hit_dir = hit_dir.normalized()
		else:
			frames_since += 1
			if ub.hp < victim_hp0:
				break
	if not committed:
		_fail("no wind-up telegraph observed before the first blow")
	elif frames_since < 8:
		_fail("blow should land ~0.2 s after wind-up starts (%d frames)" % frames_since)
	else:
		# --- 2) Impact knockback: the victim is shoved along the swing ---
		var disp := ub.global_position - pos_before
		var along := disp.dot(hit_dir)
		if along < 0.15:
			_fail("impact knockback should push the victim ~0.3 m along the swing (along=%.2f)" % along)
	# --- 3) Combat continues: a second swing commits after the cooldown ---
	var second := false
	for i in 240:
		await get_tree().physics_frame
		if is_instance_valid(ua) and ua._windup > 0.0:
			second = true
			break
	if not second:
		_fail("combat should continue after the first blown clash")
	# --- 4) Death-fizzle: a kill mid-wind-up cancels the pending blow ---
	if is_instance_valid(ub):
		ub.hp = 0.0
		var fizzled := false
		for i in 10:
			await get_tree().physics_frame
			if is_instance_valid(ua) and ua._windup == 0.0:
				fizzled = true
				break
		if not fizzled:
			_fail("a kill mid-wind-up should reset the pending swing (stale tell)")
		elif is_instance_valid(ua) and ua.state != ua.State.IDLE:
			_fail("attacker should drop to IDLE when its target dies")
	arena.queue_free()
	print("MELEE READABILITY TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)
