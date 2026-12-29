extends Node
## Headless test: Trial Report end screen (backlog 12-27 evening #4) —
## per-side damage/last-hit/hero-kill/value tracking, LAN report packing,
## and the end-screen table.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("TRIAL REPORT TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	# --- 1) Damage stats: note_damage + the take_damage wiring ---
	arena.note_damage(0, 1, 50.0)
	var st0: Dictionary = arena.trial_stats.get(0, {})
	var st1: Dictionary = arena.trial_stats.get(1, {})
	if float(st0.get("dmg", 0.0)) != 50.0 or float(st1.get("taken", 0.0)) != 50.0:
		_fail("note_damage should credit dmg to the attacker / taken to the victim")
	# Real take_damage wiring (armor reduces the final number — tolerance).
	var uid_a: int = arena._next_unit_id
	arena._next_unit_id += 1
	var uid_b: int = arena._next_unit_id
	arena._next_unit_id += 1
	arena._spawn_unit(uid_a, Vector3(-1, 0, 0), arena.SIDE_COLORS[0], 0, "soldier")
	arena._spawn_unit(uid_b, Vector3(1, 0, 0), arena.SIDE_COLORS[1], 1, "soldier")
	var ub: Node3D = arena.units[uid_b]
	ub.take_damage(40.0, "melee", 0)
	if float(arena.trial_stats.get(0, {}).get("dmg", 0.0)) <= 50.0:
		_fail("take_damage should credit the attacker's Trial Report damage")
	if float(arena.trial_stats.get(1, {}).get("taken", 0.0)) <= 50.0:
		_fail("take_damage should credit the victim's Trial Report damage taken")

	# --- 2) Last hit: a creep killed by side 0 counts + pays value ---
	var uid_c: int = arena._next_unit_id
	arena._next_unit_id += 1
	arena._spawn_unit(uid_c, Vector3(0, 0, 8), arena.SIDE_COLORS[1], 1, "creep",
			{"bounty": 40.0, "xp": 30.0})
	var creep: Node3D = arena.units[uid_c]
	creep.take_damage(9999.0, "melee", 0)
	await get_tree().process_frame
	var st0b: Dictionary = arena.trial_stats.get(0, {})
	if int(st0b.get("last_hits", 0)) != 1 or float(st0b.get("value", 0.0)) < 40.0:
		_fail("creep last-hit should count + pay value (lh=%s value=%s)"
				% [str(st0b.get("last_hits", -1)), str(st0b.get("value", -1))])

	# --- 3) Hero kill counts ---
	var uid_h: int = arena._next_unit_id
	arena._next_unit_id += 1
	arena._spawn_unit(uid_h, Vector3(0, 0, 12), arena.SIDE_COLORS[1], 1, "hero",
			{"kit": "ninth", "bounty": 200.0})
	var foe_hero: Node3D = arena.units[uid_h]
	foe_hero.take_damage(99999.0, "melee", 0)
	await get_tree().process_frame
	if int(arena.trial_stats.get(0, {}).get("hero_kills", 0)) != 1:
		_fail("hero kill should count in the Trial Report")

	# --- 4) Report packing round-trips (LAN delivery) + end-screen table ---
	var packed: Array = arena._pack_trial_report()
	arena.trial_stats.clear()
	arena.net_match_over(0, packed)   # client-side path: unpack + end screen
	if int(arena.trial_stats.get(0, {}).get("hero_kills", 0)) != 1:
		_fail("net_match_over should unpack the Trial Report")
	if arena._end_overlay == null:
		_fail("net_match_over should show the end screen")
	var found := false
	var stack: Array = [arena._end_overlay]
	while not stack.is_empty() and not found:
		var n: Node = stack.pop_back()
		for c in n.get_children():
			if c is Label and (c as Label).text.find("TRIAL REPORT") != -1:
				found = true
			stack.append(c)
	if not found:
		_fail("end screen should contain the TRIAL REPORT table")
	arena.queue_free()
	print("TRIAL REPORT TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)
