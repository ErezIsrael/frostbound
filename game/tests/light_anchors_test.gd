extends Node
## Headless test: chunk 3 light anchors — opaque warm ground pools under
## every brazier, camera-distance flame scaling, and the ult-cast screen
## flash lifecycle (fire -> fade).

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("LIGHT_ANCHORS TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	var broot := arena.get_node_or_null("braziers")
	if broot == null:
		_fail("missing braziers root")
		print("LIGHT_ANCHORS TEST ", "PASS" if _ok else "FAIL")
		get_tree().quit(0 if _ok else 1)
		return

	var braz := 0
	var pools := 0
	for c in broot.get_children():
		var nm: String = c.name
		if nm.begins_with("brazier_"):
			braz += 1
			var has_pool := false
			for gc in c.get_children():
				if String(gc.name).begins_with("glow_pool_"):
					has_pool = true
			if not has_pool:
				_fail("brazier without a glow pool")
			else:
				pools += 1
	if braz < 8:
		_fail("expected >=8 braziers, got %d" % braz)
	if pools != braz:
		_fail("pool/brazier mismatch %d/%d" % [pools, braz])

	# Pool gradient: warm bright center vs dimmer rim.
	var b0: Node3D = broot.get_children()[0]
	var pool: Node3D = null
	for gc in b0.get_children():
		if String(gc.name).begins_with("glow_pool_"):
			pool = gc
	if pool == null:
		_fail("no pool on first brazier")
	else:
		var cols: PackedColorArray = (pool.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		if cols[0].r <= cols[1].r or cols[0].g <= cols[1].g:
			_fail("pool center not warmer than rim")

	# Distance-scaled flames: park the camera far and check the pulse grows them.
	arena.camera.global_position = Vector3(80, 24, 80)
	await get_tree().process_frame
	await get_tree().process_frame
	var f0: Node3D = arena._braziers[0]["flames"][0]
	if f0.scale.x < 1.3:
		_fail("flames did not scale with camera distance (%.2f)" % f0.scale.x)

	# Ult flash lifecycle.
	Fx.screen_flash(Color(1.0, 0.7, 0.4))
	await get_tree().process_frame
	if Fx._flash_rect == null or Fx._flash_rect.color.a < 0.2:
		_fail("screen flash not visible at fire")
	await get_tree().create_timer(0.9).timeout
	if Fx._flash_rect.color.a > 0.1:
		_fail("screen flash did not fade")

	print("LIGHT_ANCHORS TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)