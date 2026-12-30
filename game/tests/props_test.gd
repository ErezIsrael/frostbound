extends Node
## Headless test: P1 prop scatter — deterministic per map, keeps bases and
## creep camps clear, trees are real resources, deco nodes exist.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("PROPS TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	var trees := 0
	var deco := 0
	var cover := 0
	var blocked := 0
	var base0: Vector3 = arena._base_pos(0)
	var base1: Vector3 = arena._base_pos(1)
	for c in arena.get_children():
		var s: Script = c.get_script()
		var path := ""
		if s != null:
			path = s.resource_path
		if path == "res://scripts/tree.gd":
			trees += 1
			var pos: Vector3 = (c as Node3D).global_position
			if pos.distance_to(base0) < 14.0 or pos.distance_to(base1) < 14.0:
				blocked += 1
		elif path == "res://scripts/deco.gd":
			deco += 1
			var dkey: String = (c as Node3D).deco_key
			if dkey in ["bush", "tall_grass", "flower_drift", "log"]:
				cover += 1
			var pos2: Vector3 = (c as Node3D).global_position
			if pos2.distance_to(base0) < 14.0 or pos2.distance_to(base1) < 14.0:
				blocked += 1
	if trees < 10:
		_fail("scatter should add trees (got %d)" % trees)
	if deco < 20:
		_fail("scatter should add deco props (got %d)" % deco)
	if cover < 8:
		_fail("R2 cover vignettes should place bush/tall_grass/flower_drift/log (got %d)" % cover)
	# Ground patches REMOVED 12-29 (user: stray brown squares); rock clusters
	# still break up the ground.
	var decals := arena.get_node_or_null("ground_decals")
	var patches := 0
	if decals != null:
		for c in decals.get_children():
			if str(c.name).begins_with("patch_"):
				patches += 1
	if patches != 0:
		_fail("ground patches should be removed, got %d" % patches)
	var rocks: Array = []
	for c in arena.get_children():
		var s2: Script = c.get_script()
		if s2 != null and s2.resource_path == "res://scripts/deco.gd" \
				and (c as Node3D).deco_key == "rock":
			rocks.append((c as Node3D).global_position)
	var clustered := 0
	for i in rocks.size():
		for j in range(i + 1, rocks.size()):
			if rocks[i].distance_to(rocks[j]) < 3.0:
				clustered += 1
				break
	if clustered < 4:
		_fail("R4 rock formations should cluster (got %d clustered rocks)" % clustered)
	if blocked > 0:
		_fail("%d props inside the base clear radius" % blocked)

	# Gate-mouth clearance (user playtest 12-30): no tree hugs a gate spot.
	var gate_hugs := 0
	for c in arena.get_children():
		var s3: Script = c.get_script()
		if s3 != null and s3.resource_path == "res://scripts/tree.gd":
			var tp: Vector3 = (c as Node3D).global_position
			for g in arena._gate_spots():
				if Vector2(tp.x - g.x, tp.z - g.y).length() < 6.9:
					gate_hugs += 1
					break
	if gate_hugs > 0:
		_fail("%d trees hug a gate mouth (keep >=7 m clear)" % gate_hugs)

	# Trees are harvestable resources (lumber source on every map).
	if arena.resources.size() < trees:
		_fail("scattered trees should register in resources")

	# Determinism: a second arena on the same map scatters the same world.
	var arena2: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena2.solo = true
	arena2.game_mode = "hero_arena"
	arena2.map_id = "summer_meadow"
	add_child(arena2)
	await get_tree().process_frame
	await get_tree().process_frame
	var deco2 := 0
	for c in arena2.get_children():
		var s2 = c.get_script()
		if s2 != null and s2.resource_path == "res://scripts/deco.gd":
			deco2 += 1
	if deco2 != deco:
		_fail("scatter not deterministic (%d vs %d deco)" % [deco, deco2])

	print("PROPS TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)