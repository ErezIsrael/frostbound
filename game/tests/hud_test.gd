extends Node
## Headless test: Hero Arena HUD ability bar — mana label + the four kit
## spell buttons appear (and are populated) when a kit hero is selected.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("HUD TEST FAIL: ", msg)

func _ready() -> void:
	var arena = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	await get_tree().process_frame

	# The HUD is the arena's CanvasLayer carrying hud.gd.
	var hud = null
	for c in arena.get_children():
		if c is CanvasLayer:
			var s = c.get_script()
			if s != null and s.resource_path == "res://scripts/hud.gd":
				hud = c
				break

	var hero_id := -1
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0 and u.unit_type == "hero":
			hero_id = int(id)
			break
	if hero_id == -1:
		_fail("no player hero")
		_finish()
		return

	arena.selected.clear()
	arena.selected.append(hero_id)
	await get_tree().process_frame
	await get_tree().process_frame

	if hud == null:
		_fail("HUD not found")
		_finish()
		return
	if not hud.mana_label.visible:
		_fail("mana label should be visible for a kit hero")
	var visible_btns := 0
	for b in hud.ability_btns:
		if b.visible:
			visible_btns += 1
	if visible_btns != 4:
		_fail("should show 4 ability buttons, got %d" % visible_btns)
	if hud.ability_btns.size() > 0:
		var cap0: Label = hud.ability_btns[0].get_meta("caption")
		if cap0 == null or cap0.text.find("Stasis") == -1:
			_fail("first ability caption should be a Stasis spell, got '%s'"
					% (cap0.text if cap0 else "<no caption>"))

	_finish()

func _finish() -> void:
	print("HUD TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)