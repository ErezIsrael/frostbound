extends Node
## Headless test: horizon framing (advisor review 12-28) — outer plains past
## the ground edge, a rim silhouette ring OUTSIDE the play area, and Warden
## observation monoliths with emissive caps. Deterministic counts, both
## themes, nothing intruding into the arena.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("HORIZON TEST FAIL: ", msg)

func _check(map_id: String) -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = map_id
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	var root := arena.get_node_or_null("horizon")
	if root == null:
		_fail(map_id + ": missing horizon node")
		arena.queue_free()
		await get_tree().process_frame
		return

	# Outer plains: a RING frame outside the ground square (12-30 reshape —
	# the old centered quads poked through the relief dips -> black patches).
	var near_quads := 0
	var near0: Node3D = null
	var far0: Node3D = null
	for c in root.get_children():
		var nm2 := str(c.name)
		if nm2.begins_with("outer_plain_near"):
			near_quads += 1
			if near0 == null:
				near0 = c as Node3D
		elif nm2.begins_with("outer_plain_far"):
			if far0 == null:
				far0 = c as Node3D
	if near_quads < 4 or near0 == null or far0 == null:
		_fail(map_id + ": missing outer plain ring quads")
	else:
		if far0.position.y >= near0.position.y:
			_fail(map_id + ": plain banding inverted (far not below near)")
		# No plain quad may cover the interior square (|x|,|z| < 100).
		for c2 in root.get_children():
			var nm3 := str(c2.name)
			if not (nm3.begins_with("outer_plain_near") \
					or nm3.begins_with("outer_plain_far")):
				continue
			var sz: Vector2 = ((c2 as MeshInstance3D).mesh as PlaneMesh).size
			var p2: Vector3 = (c2 as Node3D).position
			if abs(p2.x) - sz.x / 2.0 < 99.9 and abs(p2.z) - sz.y / 2.0 < 99.9 \
					and abs(p2.x) + sz.x / 2.0 > -99.9 \
					and abs(p2.z) + sz.y / 2.0 > -99.9:
				_fail(map_id + ": plain quad covers the play area (" + nm3 + ")")

	var rims := 0
	var mons := 0
	var bad_ring := 0
	var bad_mono := 0
	var no_cap := 0
	for c in root.get_children():
		var nm := str(c.name)
		var p3: Vector3 = (c as Node3D).global_position
		var rr := Vector2(p3.x, p3.z).length()
		# The ground is a square (+/-100): rim/monoliths must hug ITS edge per
		# angle (offset past the square boundary), never a fixed circle.
		var ang := atan2(p3.z, p3.x)
		var edge_r: float = 100.0 / max(abs(cos(ang)), abs(sin(ang)))
		var off: float = rr - edge_r
		if nm.begins_with("rim_"):
			rims += 1
			if off < 6.0 or off > 22.0:
				bad_ring += 1
		elif nm.begins_with("monolith_"):
			mons += 1
			if off < 8.0 or off > 18.0:
				bad_mono += 1
			if (c as Node3D).get_node_or_null("cap") == null:
				no_cap += 1
	if rims < 20:
		_fail(map_id + ": rim count " + str(rims))
	if mons != 7:
		_fail(map_id + ": monolith count " + str(mons))
	if bad_ring > 0:
		_fail(map_id + ": " + str(bad_ring) + " rim shapes misplaced/floating")
	if bad_mono > 0:
		_fail(map_id + ": " + str(bad_mono) + " monoliths misplaced")
	if no_cap > 0:
		_fail(map_id + ": " + str(no_cap) + " monoliths without emissive cap")

	arena.queue_free()
	await get_tree().process_frame

func _ready() -> void:
	_check("summer_meadow")
	_check("frosthaven")
	print("HORIZON TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)