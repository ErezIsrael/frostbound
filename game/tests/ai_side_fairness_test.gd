extends Node
## Headless test: P6 fairness locks — the AI tick must reference the OWN side
## for both the gold mine and the base-defense threat survey (the pre-fix
## code used dict-order first-gold and `en.side != 0`, which starved side 1's
## economy and blinded side 0's defense in AI-vs-AI matches).

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("AI_FAIRNESS TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "classic"
	arena.map_id = "frosthaven"
	arena.ai_sides = [0, 1]
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	# A) Side-1 workers must be ordered to side 1's OWN mine, not side 0's.
	# Spawn-time nearest-resource assignment already ordered the workers home,
	# so force one idle and re-tick (gate D1: the vacuous first version passed
	# against pre-fix code because idle_workers was empty).
	var forced: Node3D = null
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 1 and u.unit_type == "worker":
			forced = u
			break
	if forced == null:
		_fail("no side-1 worker to force idle")
	else:
		forced.resource = null
		forced.state = forced.State.IDLE
		arena._ai_tick_for(1)
		var own := 0
		var foreign := 0
		for id in arena.units:
			var u: Node3D = arena.units[id]
			if u.side != 1 or u.unit_type != "worker" or u.resource == null:
				continue
			if u.resource.global_position.distance_to(arena._base_pos(1)) < 25.0:
				own += 1
			else:
				foreign += 1
		if own < 1:
			_fail("side-1 workers should gather at their own mine (own=%d)" % own)
		if foreign > 0:
			_fail("%d side-1 workers ordered to a foreign mine" % foreign)

	# B) Side-0 AI must react to side-1 raids near its base. Move side-0 units
	# far from base first: pre-fix `en.side != 0` made side-0 order its OWN
	# units onto itself (all within 18 m), which passed the assertion for the
	# wrong reason (gate D1).
	var base0: Vector3 = arena._base_pos(0)
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0:
			u.global_position = base0 + Vector3(45, 0, 45)
	var foe_uid := 9200
	arena._spawn_unit(foe_uid, base0 + Vector3(4, 0, 4),
			Color(0.9, 0.3, 0.2), 1, "soldier", {"aggro": 0.0})
	# Zero side-0 gold so the tick cannot TRAIN a worker at base mid-section:
	# pre-fix, `en.side != 0` then targeted that fresh spawn as the "threat"
	# and the assertion passed for the wrong reason (gate D1 cycle 2).
	arena.economy[0].gold = 0.0
	arena._ai_tick_for(0)
	var reacted := 0
	var raider_pos: Vector3 = base0 + Vector3(4, 0, 4)
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0 and u.unit_type == "soldier" \
				and u.state == u.State.ATTACK_MOVE:
			# The aim point must be the RAIDER, not any other nearby unit.
			if (u.get("_target") as Vector3).distance_to(raider_pos) < 8.0:
				reacted += 1
	if reacted < 1:
		_fail("side-0 AI did not counterattack a side-1 raid at its base")

	print("AI_FAIRNESS TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)