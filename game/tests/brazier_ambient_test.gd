extends Node
## Headless test: P9 light anchors — roadside/plaza braziers stay clear of
## roads/gates/wild site and the border ring, flames pulse + billboards, and
## the per-theme ambient particle layer starts with the right particle count.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("BRAZIER_AMBIENT TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame

	var root := arena.get_node_or_null("braziers")
	if root == null:
		_fail("arena missing braziers node")
		print("BRAZIER_AMBIENT TEST ", "PASS" if _ok else "FAIL")
		get_tree().quit(0 if _ok else 1)
		return
	if root.get_child_count() < 8:
		_fail("expected >= 8 braziers, got %d" % root.get_child_count())
	var segs: Array = arena._lane_segments()
	var T: Script = load("res://scripts/terrain.gd")
	var wp: Vector3 = arena._map_data().get("wild_pos", Vector3(0, 0, 55))
	var bad := 0
	for c in root.get_children():
		var p: Vector3 = (c as Node3D).global_position
		var p2 := Vector2(p.x, p.z)
		if p2.length() > 84.5:
			bad += 1
			continue
		if p2.distance_to(Vector2(wp.x, wp.z)) < 11.5:
			bad += 1
			continue
		for seg in segs:
			if T.dist_to_seg(p2, seg[0], seg[1]) < 2.9:
				bad += 1
	if bad > 0:
		_fail("%d braziers infringe road/wild/border clearance" % bad)

	# Flames pulse and groups face the camera after a few frames.
	var g0: Node3D = root.get_child(0)
	if g0.get_child_count() < 6:
		_fail("brazier group should hold base+bowl+2 flames+glow+2 embers")
	var flame: Node3D = g0.get_child(3)
	# Chunk 3: flames also scale with camera distance; bound the pulse
	# relative to that factor instead of absolute scale. Settle the camera
	# rig first — scale.y encodes the pulse-time distance, so the check must
	# run against a static camera (gate defect on bd0597e).
	var prev_cam: Vector3 = arena.camera.global_position
	for _i in 90:
		await get_tree().process_frame
		if arena.camera.global_position.distance_to(prev_cam) < 0.001:
			break
		prev_cam = arena.camera.global_position
	var s_dist := clampf(arena.camera.global_position.distance_to(
			g0.global_position) / 26.0, 1.0, 2.1)
	if flame.scale.y < 0.8 * s_dist or flame.scale.y > 1.2 * s_dist:
		_fail("flame pulse out of range: %s (s_dist %.2f)" % [flame.scale, s_dist])

	# Ambient layer: summer petals, camera-centred volume.
	if not Fx._ambient.has("root"):
		_fail("ambient layer not started")
	elif not bool(Fx._ambient.get("summer", true)):
		_fail("summer map should start the petal layer")
	elif Fx._ambient["parts"].size() != 36:
		_fail("summer ambient should hold 36 petals, got %d" % Fx._ambient["parts"].size())
	else:
		# The volume must follow the camera (gate defect D1, 12-27: the start
		# call used to run before the camera existed and pinned at origin).
		# Settle the opening pan first: the rig lerps origin->base and Fx
		# runs before arena._process, so mid-pan the root legitimately lags a
		# frame by more than any sane fixed tolerance (gate T1, 12-27).
		var cam0: Node3D = arena.camera
		var prev: Vector3 = cam0.global_position
		var settled := false
		for _i in 200:
			await get_tree().process_frame
			var d: float = cam0.global_position.distance_to(prev)
			prev = cam0.global_position
			if d < 0.001:
				settled = true
				break
		if not settled:
			_fail("camera pan never settled")
		cam0.global_position += Vector3(7.0, 0.0, -5.0)
		prev = cam0.global_position
		var max_step := 0.0
		for _i in 3:
			await get_tree().process_frame
			max_step = maxf(max_step, cam0.global_position.distance_to(prev))
			prev = cam0.global_position
		var aroot: Node3D = Fx._ambient["root"]
		# Root lags at most one frame: bound the tolerance by the observed
		# per-frame camera step instead of a fixed epsilon.
		if aroot.global_position.distance_to(cam0.global_position) \
				> max_step * 1.1 + 0.05:
			_fail("ambient volume does not follow the camera")

	# Winter map: frost motes instead.
	var arena2: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena2.solo = true
	arena2.game_mode = "hero_arena"
	arena2.map_id = "frosthaven"
	add_child(arena2)
	await get_tree().process_frame
	await get_tree().process_frame
	if not Fx._ambient.has("root") or bool(Fx._ambient.get("summer", true)):
		_fail("winter map should start the mote layer")
	elif Fx._ambient["parts"].size() != 28:
		_fail("winter ambient should hold 28 motes, got %d" % Fx._ambient["parts"].size())
	var root2 := arena2.get_node_or_null("braziers")
	if root2 == null:
		_fail("winter arena missing braziers")
	else:
		var wp2: Vector3 = arena2._map_data().get("wild_pos", Vector3(0, 0, 55))
		var bad2 := 0
		for c in root2.get_children():
			var p: Vector3 = (c as Node3D).global_position
			var p2 := Vector2(p.x, p.z)
			if p2.length() > 84.5 or p2.distance_to(Vector2(wp2.x, wp2.z)) < 11.5:
				bad2 += 1
				continue
			for seg in arena2._lane_segments():
				if T.dist_to_seg(p2, seg[0], seg[1]) < 2.9:
					bad2 += 1
		if bad2 > 0:
			_fail("winter: %d braziers infringe clearance" % bad2)

	# Determinism: same map, same brazier count.
	var arena3: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena3.solo = true
	arena3.game_mode = "hero_arena"
	arena3.map_id = "summer_meadow"
	add_child(arena3)
	await get_tree().process_frame
	await get_tree().process_frame
	var r3 := arena3.get_node_or_null("braziers")
	if r3 == null or r3.get_child_count() != root.get_child_count():
		_fail("brazier placement not deterministic")

	print("BRAZIER_AMBIENT TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)