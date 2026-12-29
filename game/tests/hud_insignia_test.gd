extends Node
## Headless test: chunk 6 HUD insignia — crest plates on the top bar,
## gold-framed ability buttons, gold panel trim.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("HUD_INSIGNIA TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: Node = arena._hud
	if hud == null:
		_fail("no hud")
		print("HUD_INSIGNIA TEST ", "PASS" if _ok else "FAIL")
		get_tree().quit(0 if _ok else 1)
		return

	# Crest plates: TextureRects with loaded crest textures (art shipped).
	if not (hud._top_mine is TextureRect) or hud._top_mine.texture == null:
		_fail("ally crest tile missing/blank")
	if not (hud._top_enemy is TextureRect) or hud._top_enemy.texture == null:
		_fail("enemy crest tile missing/blank")

	# Gold trim on panels.
	var UiTheme: Script = load("res://scripts/ui_theme.gd")
	var ps: StyleBoxFlat = UiTheme.panel_style()
	if ps.border_color.r <= ps.border_color.b or ps.border_width_left < 2:
		_fail("panel trim not gold/2px")

	# Ability buttons carry the gold frame.
	var framed := 0
	for btn in hud.ability_btns:
		var sb: StyleBoxFlat = btn.get_theme_stylebox("normal")
		if sb != null and sb.border_color.r > sb.border_color.b:
			framed += 1
	if framed != hud.ability_btns.size():
		_fail("ability buttons not gold-framed (%d/%d)" % [framed, hud.ability_btns.size()])

	print("HUD_INSIGNIA TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)