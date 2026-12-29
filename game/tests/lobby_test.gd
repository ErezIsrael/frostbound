extends Node
## Headless test: LAN lobby match-config sync — the host-authoritative
## rpc_lobby_start payload lands on the client (_mode/_map/_diff) and
## launches the arena with it.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("LOBBY TEST FAIL: ", msg)

func _ready() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.rpc_lobby_start({"mode": "hero_arena", "map": "twin_lanes",
			"diff": "hard"})
	await get_tree().process_frame
	if main._mode != "hero_arena":
		_fail("config mode not applied: %s" % main._mode)
	if main._map != "twin_lanes":
		_fail("config map not applied: %s" % main._map)
	if main._ai_difficulty != "hard":
		_fail("config diff not applied: %s" % main._ai_difficulty)
	if main._arena == null or not is_instance_valid(main._arena):
		_fail("lobby start did not launch the arena")
	else:
		if main._arena.game_mode != "hero_arena":
			_fail("arena launched with wrong mode")
		if main._arena.map_id != "twin_lanes":
			_fail("arena launched with wrong map")
	print("LOBBY TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)