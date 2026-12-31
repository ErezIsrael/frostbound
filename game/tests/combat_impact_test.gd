extends Node
## Headless test: combat impact pass (backlog 12-27 evening #1) —
## hit-stop freeze on clash partners, directional shake bias, damage-number
## spread + stacking, hit-stop duration cap.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("COMBAT IMPACT TEST FAIL: ", msg)

func _ready() -> void:
	# --- 1) Hit-stop freezes BOTH clash partners, holds, then releases ---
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
	var froze := false
	for i in 240:
		await get_tree().physics_frame
		if arena.unit_frozen(ua) or arena.unit_frozen(ub):
			froze = true
			break
	if not froze:
		_fail("no hit-stop freeze after the first melee clash")
	else:
		if not (arena.unit_frozen(ua) and arena.unit_frozen(ub)):
			_fail("hit-stop should freeze BOTH clash partners")
		var held := ua.global_position
		for i in 3:
			await get_tree().physics_frame
		if is_instance_valid(ua) and ua.global_position.distance_to(held) > 0.01:
			_fail("a frozen unit should not move")
		# Release: poll for an unfrozen frame (a NEW swing may re-freeze for
		# another 0.06 s — that is correct behavior, not a stuck freeze).
		var released := false
		for i in 36:
			await get_tree().physics_frame
			if is_instance_valid(ua) and is_instance_valid(ub) \
					and not arena.unit_frozen(ua) and not arena.unit_frozen(ub):
				released = true
				break
		if not released:
			_fail("hit-stop should release within ~0.6 s")
	# --- 2) Hit-stop duration is capped (past ~10 frames reads as stutter) ---
	if is_instance_valid(ua):
		arena.request_hitstop([ua], 1.0)
		var mx := 0.0
		for k in arena._hitstop.keys():
			mx = maxf(mx, float(arena._hitstop[k]))
		if mx > arena.HITSTOP_HEAVY + 0.001:
			_fail("hit-stop should clamp at HITSTOP_HEAVY, got %.3f" % mx)
		arena._hitstop.clear()
	arena.queue_free()
	await get_tree().process_frame

	# --- 3) Directional shake biases along the given direction ---
	Fx._shake = 0.0
	Fx._shake_dir = Vector3.ZERO
	Fx.add_shake(0.8, Vector3.RIGHT)
	var dot_sum := 0.0
	var n := 60
	for i in n:
		dot_sum += Fx.camera_offset().dot(Vector3.RIGHT)
	if dot_sum / n <= 0.05:
		_fail("directional shake should bias along the given direction (avg %.3f)"
				% (dot_sum / n))
	Fx._shake = 0.0
	Fx._shake_dir = Vector3.ZERO

	# --- 4) Damage numbers spread apart instead of overlapping ---
	var host := Node3D.new()
	add_child(host)
	Fx.damage_number(host, Vector3.ZERO, "10")
	Fx.damage_number(host, Vector3.ZERO, "12")
	await get_tree().process_frame
	var kids := host.get_children()
	if kids.size() != 2:
		_fail("spread test should have 2 labels, got %d" % kids.size())
	else:
		var d: float = (kids[0] as Label3D).global_position.distance_to(
				(kids[1] as Label3D).global_position)
		if d < 0.3:
			_fail("same-point numbers should spread apart (d=%.2f)" % d)

	# --- 5) Rapid same-key hits merge into one accumulating number ---
	Fx._dmg_stacks.clear()
	Fx.damage_number(host, Vector3(5, 0, 0), "40", Color.WHITE, 24,
			Vector3.ZERO, "u1|hp", 40.0)
	Fx.damage_number(host, Vector3(5, 0, 0), "25", Color.WHITE, 24,
			Vector3.ZERO, "u1|hp", 25.0)
	await get_tree().process_frame
	var st: Dictionary = Fx._dmg_stacks.get("u1|hp", {})
	if st.is_empty():
		_fail("stacked number should register a stack entry")
	else:
		if absf(float(st["total"]) - 65.0) > 0.01:
			_fail("stack total should be 65, got %s" % str(st["total"]))
		var sn: Label3D = st["node"]
		if sn.text != "65":
			_fail("stacked label should read 65, got '%s'" % sn.text)
	# An expired key starts a fresh number.
	Fx._dmg_stacks.clear()
	Fx.damage_number(host, Vector3(9, 0, 0), "30", Color.WHITE, 24,
			Vector3.ZERO, "u2|hp", 30.0)
	Fx._dmg_stacks["u2|hp"]["t"] = 0.0
	Fx.damage_number(host, Vector3(9, 0, 0), "30", Color.WHITE, 24,
			Vector3.ZERO, "u2|hp", 30.0)
	var st2: Dictionary = Fx._dmg_stacks.get("u2|hp", {})
	if absf(float(st2["total"]) - 30.0) > 0.01:
		_fail("expired stack should start fresh at 30, got %s" % str(st2["total"]))
	for c in host.get_children():
		c.queue_free()
	host.queue_free()

	print("COMBAT IMPACT TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)
