extends Node
## Headless test: AI blacksmith step — once the forge stands, the AI buys
## attack then armor upgrades with surplus gold.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("AI BLACKSMITH TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "classic"
	arena.map_id = "frosthaven"
	arena.no_construction = true   # functionality test: the forge must stand to upgrade
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	# Place the forge directly, then let one AI tick buy an upgrade.
	arena._place_building(1, "blacksmith", arena._base_pos(1) + Vector3(-6, 0, -16))
	arena.economy[1].gold = 1000
	arena._ai_tick_for(1)
	if not arena.upgrades[1].attack:
		_fail("AI should buy attack upgrade with a blacksmith standing")
	if int(arena.economy[1].gold) > 1000 - 100:
		_fail("upgrade should cost gold")
	arena._ai_tick_for(1)
	if not arena.upgrades[1].armor:
		_fail("AI should buy armor upgrade on the next tick")

	# No blacksmith, no upgrades.
	var arena2: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena2.solo = true
	arena2.game_mode = "classic"
	arena2.map_id = "frosthaven"
	add_child(arena2)
	await get_tree().process_frame
	await get_tree().process_frame
	arena2.economy[1].gold = 1000
	arena2._ai_tick_for(1)
	if arena2.upgrades[1].attack or arena2.upgrades[1].armor:
		_fail("AI must not upgrade without a blacksmith")

	print("AI BLACKSMITH TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)