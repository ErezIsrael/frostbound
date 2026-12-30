extends Node
## Headless test: minimap specimen pings (backlog 12-27 evening #5) —
## right-click marking, ping lifecycle/expiry, solo request path.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("MINIMAP PING TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: Node = arena._hud
	if hud == null:
		_fail("no hud on a solo arena")
		print("MINIMAP PING TEST FAIL")
		get_tree().quit(1)
		return

	# --- 1) Right-click on the minimap drops a ping at the right world spot ---
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	ev.position = Vector2(84.0, 84.0)   # minimap center -> world (0, 0)
	hud._mini_input(ev)
	if arena.minimap_pings.size() != 1:
		_fail("right-click should drop exactly one ping, got %d" % arena.minimap_pings.size())
	else:
		var p: Dictionary = arena.minimap_pings[0]
		var wp: Vector3 = p["pos"]
		if wp.distance_to(Vector3.ZERO) > 1.0:
			_fail("center click should ping near world origin, got %s" % str(wp))
		if int(p["side"]) != arena.my_side:
			_fail("ping should carry the sender's side")
	# --- 2) Left-click still centers the camera and adds no ping ---
	var ev2 := InputEventMouseButton.new()
	ev2.button_index = MOUSE_BUTTON_LEFT
	ev2.pressed = true
	ev2.position = Vector2(84.0, 84.0)
	hud._mini_input(ev2)
	if arena.minimap_pings.size() != 1:
		_fail("left-click should not add a ping")
	# --- 3) Solo request path adds, then expires on its own ---
	arena.request_minimap_ping(Vector3(10.0, 0, -5.0))
	if arena.minimap_pings.size() != 2:
		_fail("request_minimap_ping should add a ping")
	arena.minimap_pings[1]["t"] = 0.05
	for i in 8:
		await get_tree().process_frame
	if arena.minimap_pings.size() != 1:
		_fail("expired pings should be removed (size %d)" % arena.minimap_pings.size())
	# --- 4) Minimap rendering survives with pings present ---
	hud._update_minimap()   # must not crash with a ping in the list
	# --- 5) The receiver path (net_ping) adds exactly one ping + stings ---
	arena.net_ping(Vector3(5.0, 0, 5.0), 1)
	if arena.minimap_pings.size() != 2:
		_fail("net_ping should add exactly one ping on receivers (size %d)"
				% arena.minimap_pings.size())
	print("MINIMAP PING TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)
