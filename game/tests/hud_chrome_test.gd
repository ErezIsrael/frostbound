extends Node
## Headless test: P11 HUD chrome — top bar (team tiles, kill score, match
## timer), kill-feed line on a credited kill, stat column, shop owned grid.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("HUD_CHROME TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame

	var hud = arena._hud
	if hud == null:
		_fail("arena does not keep a hud reference")
		print("HUD_CHROME TEST ", "PASS" if _ok else "FAIL")
		get_tree().quit(0 if _ok else 1)
		return

	# Top bar: tiles tinted per side, timer in m:ss form.
	if hud._top_mine == null or hud._top_score == null \
			or hud._top_timer == null or hud._top_enemy == null:
		_fail("top bar controls missing")
	elif hud._top_mine.modulate == Color.WHITE:
		# Chunk 6: tiles are crest TextureRects — side tint lives in modulate.
		_fail("my-side tile should carry the side color")
	var timer_txt: String = hud._top_timer.text
	if not RegEx.create_from_string("^\\d+:\\d{2}$").search(timer_txt):
		_fail("timer should read m:ss, got %s" % timer_txt)

	# Stat column reflects the hero.
	if not hud._stat_dmg.text.begins_with("DMG"):
		_fail("stat column DMG missing: %s" % hud._stat_dmg.text)

	# Credited kill: score increments, feed line appears.
	var uid := 9100
	arena._spawn_unit(uid, arena._base_pos(0) + Vector3(6, 0, 6),
			Color(0.9, 0.3, 0.2), 1, "creep", {})
	await get_tree().process_frame
	var cu: Node3D = arena.units.get(uid)
	if cu == null:
		_fail("test creep spawn failed")
	else:
		cu.take_damage(99999.0, "normal", 0)
		await get_tree().process_frame
		await get_tree().process_frame
		if int(arena.side_kills.get(0, 0)) != 1:
			_fail("side-0 kill score should be 1, got %d"
					% int(arena.side_kills.get(0, 0)))
		if hud._top_score.text != "1 : 0":
			_fail("top score should read 1 : 0, got %s" % hud._top_score.text)
		if hud._feed_box.get_child_count() < 1:
			_fail("kill feed should hold a line after a kill")

	# Shop owned grid: buying an item shows a stack tile.
	arena.economy[0].gold = 500
	if not arena.buy_item(0, 0):
		_fail("buy_item(0,0) failed with 500 gold")
	hud._shop_open = true
	await get_tree().process_frame
	await get_tree().process_frame
	if hud._owned_box.get_child_count() < 1:
		_fail("owned-item grid should show a tile after a buy")

	# P12: vignette + grade present, help collapsed to one line by default,
	# narrow-window band shrink active (headless viewport is 64 px wide),
	# minimap base carries the lane roads, summer trees carry the tint.
	var has_vig := false
	for c in hud.get_children():
		if c is TextureRect and (c as TextureRect).texture != null \
				and (c as TextureRect).texture.resource_path \
					== "res://art/fx/vignette.png":
			has_vig = true
	if not has_vig:
		_fail("vignette TextureRect (art/fx/vignette.png) missing")
	if hud._grade == null or hud._grade.color.a <= 0.0:
		_fail("grade tint not applied")
	if hud.help_label.text.contains("\n"):
		_fail("help wall should collapse to one line by default")
	if not hud._band_small:
		_fail("headless 64 px viewport should engage the band shrink")
	elif hud._cap_pairs.size() > 0:
		var cap0: Label = hud._cap_pairs[0][1]
		if cap0.get_theme_font_size("font_size") != 12:
			_fail("narrow band should drop captions to the 12 px floor, got %d"
					% cap0.get_theme_font_size("font_size"))
	var road_px: Color = hud._mini_base.get_pixel(int(hud.MINI / 2.0),
			int(hud.MINI / 2.0))
	var rd := absf(road_px.r - 0.42) + absf(road_px.g - 0.38) + absf(road_px.b - 0.30)
	if rd > 0.03:
		_fail("minimap center pixel should be the lane road, got %s" % road_px)
	var tinted := 0
	for c in arena.get_children():
		var s: Script = c.get_script()
		if s != null and s.resource_path == "res://scripts/tree.gd":
			if (c as Node3D).get_child_count() > 0:
				var spr = (c as Node3D).get_child(0)
				if spr is Sprite3D and (spr as Sprite3D).modulate != Color.WHITE:
					tinted += 1
	if tinted < 1:
		_fail("summer trees should carry the foliage tint")

	print("HUD_CHROME TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)
