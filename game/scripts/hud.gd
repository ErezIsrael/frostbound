extends CanvasLayer
## In-game HUD: resources top-left, build/train/upgrade buttons bottom,
## selection panel (what is selected + HP bars) bottom-right.

const Abilities := preload("res://scripts/abilities.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")

const MINI := 168.0   # minimap texture size in px

var arena: Node3D

var gold_label: Label
var lumber_label: Label
var food_label: Label
var hint_label: Label
var mute_label: Label
var farm_btn: Button
var barracks_btn: Button
var tower_btn: Button
var blacksmith_btn: Button
var worker_btn: Button
var soldier_btn: Button
var hero_btn: Button
var squad_tier_btn: Button
var squad_boost_btn: Button
var nova_btn: Button
var heal_btn: Button
var mana_label: Label
var ability_btns: Array = []
var _hud_hero_uid := -1
var _hud_abilities: Array = []
var attack_btn: Button
var upg_attack_btn: Button
var upg_armor_btn: Button
var altar_btn: Button
var help_label: Label
var objective_label: Label
var _respawn_label: Label
var _cast_hint: Label
var sel_panel: VBoxContainer
var _sel_signature := ""
var _sel_rows := []   # Array of {"label": Label, "fill": ColorRect}
var _shop_panel: VBoxContainer
var _top_mine: Control
var _top_enemy: Control
var _top_score: Label
var _top_timer: Label
var _feed_box: VBoxContainer
var _stat_dmg: Label
var _stat_arm: Label
var _stat_lvl: Label
var _owned_box: HBoxContainer
var _owned_sig := ""
var _grade: ColorRect
var _help_full := ""
var _band_small := false
var _band_cap := false
var _cap_f0: Array = []
var _shop_frame: PanelContainer
var _sel_frame: PanelContainer
var _shop_btns: Array = []
var _shop_open := false
var _mini_rect: TextureRect
var _mini_img: Image
var _mini_base: Image
var _hud_por_frame: PanelContainer
var _hud_por_tex: TextureRect
var _mini_tex: ImageTexture
var _mini_timer := 0.0
var _ability_wraps: Array = []
var _ability_cd_fills: Array = []
var _cap_pairs: Array = []   # [Button, caption Label] — visibility sync

func setup(a: Node3D) -> void:
	arena = a
	_build()

func _build() -> void:
	# P12 atmosphere: vignette + per-theme grade tint, drawn FIRST so every
	# later control sits on top. Screen-space only — the 12-25 user directive
	# removed 3D fog; this is mood, not visibility.
	var vig := TextureRect.new()
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vig.stretch_mode = TextureRect.STRETCH_SCALE
	vig.texture = load("res://art/fx/vignette.png")
	add_child(vig)
	_grade = ColorRect.new()
	_grade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grade.color = Color(0, 0, 0, 0)
	add_child(_grade)
	# Resources + status, top-left, in a themed panel.
	var res_panel := PanelContainer.new()
	res_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	res_panel.offset_left = 10
	res_panel.offset_top = 10
	res_panel.custom_minimum_size = Vector2(430, 0)
	UiTheme.style_panel(res_panel)
	add_child(res_panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	res_panel.add_child(margin)
	var res_vbox := VBoxContainer.new()
	res_vbox.add_theme_constant_override("separation", 3)
	margin.add_child(res_vbox)

	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 14)
	res_vbox.add_child(res_row)
	gold_label = Label.new()
	gold_label.text = "Gold 0"
	UiTheme.style_label(gold_label, 17, Color(1.0, 0.84, 0.37))
	res_row.add_child(gold_label)
	lumber_label = Label.new()
	lumber_label.text = "Lumber 0"
	UiTheme.style_label(lumber_label, 17, Color(0.62, 0.86, 0.48))
	res_row.add_child(lumber_label)
	food_label = Label.new()
	food_label.text = "Food 0/10"
	UiTheme.style_label(food_label, 17, Color(0.5, 0.8, 1.0))
	res_row.add_child(food_label)

	hint_label = Label.new()
	UiTheme.style_label(hint_label, 14, Color(1, 1, 0.8))
	res_vbox.add_child(hint_label)

	mana_label = Label.new()
	UiTheme.style_label(mana_label, 15, Color(0.55, 0.75, 1.0))
	mana_label.visible = false
	res_vbox.add_child(mana_label)

	mute_label = Label.new()
	UiTheme.style_label(mute_label, 14, Color(1, 0.5, 0.45))
	mute_label.visible = false
	res_vbox.add_child(mute_label)
	if not Sound.mute_changed.is_connected(_on_mute_changed):
		Sound.mute_changed.connect(_on_mute_changed)
	_update_mute_label()

	# Bottom bar with action buttons.
	# NOTE: anchored controls need explicit negative offsets or they render
	# off-screen (this was the "missing menu" bug).
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 200
	# Height must fit the tallest child (64 px portrait frame) or the whole
	# row overflows below the screen bottom (user report: "can't see the HUD
	# on the bottom") — a 38 px band with 64 px children clips ~18 px off every
	# button at every resolution.
	bar.offset_top = -96
	bar.offset_bottom = -12
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 10)
	add_child(bar)

	# Hero portrait frame (Dota-style identity anchor, P4).
	_hud_por_frame = PanelContainer.new()
	_hud_por_frame.custom_minimum_size = Vector2(64, 64)
	UiTheme.style_panel(_hud_por_frame)
	bar.add_child(_hud_por_frame)
	_hud_por_tex = TextureRect.new()
	_hud_por_tex.custom_minimum_size = Vector2(56, 56)
	_hud_por_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_hud_por_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hud_por_frame.add_child(_hud_por_tex)

	# P11 HUD chrome: top bar (team tiles + kill score + match timer),
	# kill-feed stack under it, stat column in the command band, and an
	# owned-item tile grid in the shop panel.
	var top := Control.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.offset_left = -170.0
	top.offset_right = 170.0
	top.offset_top = 6.0
	top.offset_bottom = 52.0
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	var top_box := HBoxContainer.new()
	top_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	top_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_box.add_theme_constant_override("separation", 10)
	top.add_child(top_box)
	_top_mine = _make_crest_tile("crest_ally")
	top_box.add_child(_top_mine)
	_top_score = Label.new()
	_top_score.add_theme_font_size_override("font_size", 22)
	_top_score.add_theme_color_override("font_color", Color.WHITE)
	_top_score.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_top_score.add_theme_constant_override("outline_size", 5)
	top_box.add_child(_top_score)
	_top_timer = Label.new()
	_top_timer.add_theme_font_size_override("font_size", 18)
	_top_timer.add_theme_color_override("font_color", Color(0.9, 0.9, 0.95))
	_top_timer.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_top_timer.add_theme_constant_override("outline_size", 4)
	top_box.add_child(_top_timer)
	_top_enemy = _make_crest_tile("crest_enemy")
	top_box.add_child(_top_enemy)
	_feed_box = VBoxContainer.new()
	_feed_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_feed_box.offset_left = -220.0
	_feed_box.offset_right = 220.0
	_feed_box.offset_top = 82.0
	_feed_box.offset_bottom = 190.0
	_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_feed_box)
	var stat_col := VBoxContainer.new()
	stat_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(stat_col)
	_stat_dmg = _make_stat_label(stat_col)
	_stat_arm = _make_stat_label(stat_col)
	_stat_lvl = _make_stat_label(stat_col)

	farm_btn = _make_button(bar, "Farm (60g)",
			"Place a Farm: +5 food capacity. You need food to train units.",
			"res://art/icons/building_farm.png")
	farm_btn.pressed.connect(func() -> void: arena.toggle_placement("farm"))
	barracks_btn = _make_button(bar, "Barracks (160g)",
			"Place a Barracks: unlocks training Footmen (your basic melee line).",
			"res://art/icons/building_barracks.png")
	barracks_btn.pressed.connect(func() -> void: arena.toggle_placement("barracks"))
	tower_btn = _make_button(bar, "Tower (60g)",
			"Place a Tower: auto-attacks enemies in range. Pure defense.",
			"res://art/icons/building_tower.png")
	tower_btn.pressed.connect(func() -> void: arena.toggle_placement("tower"))
	blacksmith_btn = _make_button(bar, "Blacksmith (150g)",
			"Place a Blacksmith: unlocks attack/armor upgrades for your army.",
			"res://art/icons/building_blacksmith.png")
	blacksmith_btn.pressed.connect(func() -> void: arena.toggle_placement("blacksmith"))
	altar_btn = _make_button(bar, "Altar (150g)",
			"Place an Altar: where your hero respawns after death.",
			"res://art/icons/building_altar.png")
	altar_btn.pressed.connect(func() -> void: arena.toggle_placement("altar"))

	squad_tier_btn = _make_button(bar, "Squad: Elite (250g)",
			"Upgrade your squad one tier: Footman -> Elite -> Champion (stronger units).")
	squad_tier_btn.pressed.connect(func() -> void: arena.request_squad_tier())
	squad_boost_btn = _make_button(bar, "Boost Strength (150g)",
			"Permanent +10% squad HP and damage (stacks).")
	squad_boost_btn.pressed.connect(func() -> void: arena.request_squad_boost())


	worker_btn = _make_button(bar, "Train Worker (50g)",
			"Train a Worker: gathers gold and lumber from mines.")
	worker_btn.pressed.connect(func() -> void: arena.request_train_worker())
	worker_btn.visible = false

	soldier_btn = _make_button(bar, "Train Footman (100g)",
			"Train a Footman: basic melee unit for your army.")
	soldier_btn.pressed.connect(func() -> void: arena.request_train_soldier())
	soldier_btn.visible = false

	hero_btn = _make_button(bar, "Train Hero (200g)",
			"Train a Hero: your levelled spell-caster with a 3-spell kit + ultimate.")
	hero_btn.pressed.connect(func() -> void: arena.request_train_hero())
	hero_btn.visible = false

	# Mode gating (user 12-26): Dota mode hides the classic build/train row
	# and shows squad growth instead; Classic hides the squad row.
	if arena.game_mode == "hero_arena":
		farm_btn.visible = false
		barracks_btn.visible = false
		blacksmith_btn.visible = false
		altar_btn.visible = false
		worker_btn.visible = false
		soldier_btn.visible = false
		hero_btn.visible = false
	else:
		squad_tier_btn.visible = false
		squad_boost_btn.visible = false

	nova_btn = _make_button(bar, "[1] Holy Nova",
			"ULTIMATE-adjacent burst: damage + slow all nearby enemies (Classic hero).")
	nova_btn.pressed.connect(func() -> void: arena.request_nova())
	nova_btn.visible = false

	heal_btn = _make_button(bar, "[2] Lay on Hands",
			"Heal yourself or a nearby ally over time (Classic hero).")
	heal_btn.pressed.connect(func() -> void: arena.request_heal())
	heal_btn.visible = false

	# Hero Arena kit-ability buttons (text/state filled in _process; hidden
	# otherwise). Each sits in a VBox with a thin cooldown bar underneath.
	for i in 4:
		var wrap := VBoxContainer.new()
		wrap.add_theme_constant_override("separation", 2)
		bar.add_child(wrap)
		var ab := _make_button(wrap, "")
		# Chunk 6 insignia: gold-framed ability buttons.
		ab.add_theme_stylebox_override("normal",
				UiTheme._sb(UiTheme.BTN_NORMAL, UiTheme.GOLD))
		ab.add_theme_stylebox_override("hover",
				UiTheme._sb(UiTheme.BTN_HOVER, UiTheme.GOLD))
		ab.visible = false
		ab.pressed.connect(_cast_hud_ability.bind(i))
		ability_btns.append(ab)
		var cbg := ColorRect.new()
		cbg.color = Color(0, 0, 0, 0.65)
		cbg.custom_minimum_size = Vector2(0, 5)
		cbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrap.add_child(cbg)
		var cfill := ColorRect.new()
		cfill.color = Color(0.35, 0.7, 1.0)
		cfill.position = Vector2(1, 1)
		cfill.size = Vector2(0, 3)
		cbg.add_child(cfill)
		_ability_wraps.append(wrap)
		_ability_cd_fills.append(cfill)

	upg_attack_btn = _make_button(bar, "Upgrade Attack (100g)")
	upg_attack_btn.pressed.connect(func() -> void: arena.request_buy_upgrade("attack"))
	upg_attack_btn.visible = false

	upg_armor_btn = _make_button(bar, "Upgrade Armor (100g)")
	upg_armor_btn.pressed.connect(func() -> void: arena.request_buy_upgrade("armor"))
	upg_armor_btn.visible = false

	attack_btn = _make_button(bar, "Attack-move (X)",
			"Click a spot: selected units march there and engage enemies on the way.")
	attack_btn.pressed.connect(func() -> void: arena.toggle_attack_move())

	# Selection panel, bottom-right, themed frame.
	var sel_frame := PanelContainer.new()
	sel_frame.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	sel_frame.offset_left = -238
	sel_frame.offset_right = -10
	sel_frame.offset_top = -338
	sel_frame.offset_bottom = -54
	UiTheme.style_panel(sel_frame)
	add_child(sel_frame)
	var sel_margin := MarginContainer.new()
	sel_margin.add_theme_constant_override("margin_left", 10)
	sel_margin.add_theme_constant_override("margin_right", 10)
	sel_margin.add_theme_constant_override("margin_top", 8)
	sel_margin.add_theme_constant_override("margin_bottom", 8)
	sel_frame.add_child(sel_margin)
	sel_panel = VBoxContainer.new()
	sel_panel.add_theme_constant_override("separation", 4)
	sel_margin.add_child(sel_panel)
	var sel_head := Label.new()
	sel_head.text = "SELECTED"
	sel_head.add_theme_font_size_override("font_size", 11)
	UiTheme.style_label(sel_head, 13, Color(1, 1, 1, 0.55), false)
	sel_panel.add_child(sel_head)
	_sel_frame = sel_frame

	# Controls help, TOP-right (was bottom-right where it covered the button
	# bar). Compact, toggleable with H.
	help_label = Label.new()
	help_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	help_label.offset_left = -620
	help_label.offset_top = 8
	help_label.offset_right = -8
	help_label.offset_bottom = 56
	help_label.add_theme_font_size_override("font_size", 14)
	UiTheme.style_label(help_label, 14, Color(1, 1, 1, 0.7))
	help_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	help_label.text = "H: help · B: shop · F: fog · M: mute · F11: visuals · ESC: pause"
	_help_full = "LMB select · drag box-select · dbl-click all of type · Ctrl+1-9 groups\nX attack-move · RMB move/gather/attack · WASD camera · C camera-follow · H toggles help\nB: item shop (buy gear for your hero) · F: toggle fog of war · M: mute sound\nHigh ground: ridges block sight lines; standing higher extends vision\n1-4: abilities (Classic hero: 1 Holy Nova, 2 Lay on Hands; point spells: click target, ESC cancels)\nF11: visuals menu (light, snow) · ESC: cancel / pause (solo)"
	add_child(help_label)

	objective_label = Label.new()
	objective_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	objective_label.offset_left = 10
	objective_label.offset_right = 480
	objective_label.offset_top = 104
	objective_label.offset_bottom = 128
	objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	objective_label.add_theme_font_size_override("font_size", 15)
	# Big respawn countdown (user playtest 12-26): centered and unmistakable
	# while the player's hero is dead.
	_respawn_label = Label.new()
	_respawn_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_respawn_label.offset_top = 64
	_respawn_label.offset_bottom = 124
	_respawn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_respawn_label.add_theme_font_size_override("font_size", 40)
	UiTheme.style_label(_respawn_label, 40, Color(1.0, 0.85, 0.55))
	_respawn_label.visible = false
	add_child(_respawn_label)
	# Targeting hint for armed point-spells (user 12-26 hotkeys/targeting).
	_cast_hint = Label.new()
	_cast_hint.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_cast_hint.offset_left = -300
	_cast_hint.offset_right = 300
	_cast_hint.offset_top = 150
	_cast_hint.offset_bottom = 176
	_cast_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(_cast_hint, 14, Color(1.0, 0.9, 0.5))
	_cast_hint.visible = false
	add_child(_cast_hint)
	UiTheme.style_label(objective_label, 16, Color(1, 0.9, 0.5))
	objective_label.text = "Raze the enemy Town Hall to end the Trial."
	add_child(objective_label)

	# Item shop panel (Hero Arena), toggled with B — themed frame.
	var shop_frame := PanelContainer.new()
	shop_frame.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	shop_frame.offset_left = -258
	shop_frame.offset_right = -12
	shop_frame.offset_top = -218
	shop_frame.offset_bottom = 138
	UiTheme.style_panel(shop_frame)
	add_child(shop_frame)
	_shop_frame = shop_frame
	_shop_frame.visible = false
	var shop_margin := MarginContainer.new()
	shop_margin.add_theme_constant_override("margin_left", 12)
	shop_margin.add_theme_constant_override("margin_right", 12)
	shop_margin.add_theme_constant_override("margin_top", 10)
	shop_margin.add_theme_constant_override("margin_bottom", 10)
	shop_frame.add_child(shop_margin)
	_shop_panel = VBoxContainer.new()
	_shop_panel.add_theme_constant_override("separation", 4)
	shop_margin.add_child(_shop_panel)
	_shop_panel.visible = false
	_owned_box = HBoxContainer.new()
	_owned_box.add_theme_constant_override("separation", 4)
	_owned_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shop_panel.add_child(_owned_box)
	var shop_title := Label.new()
	UiTheme.style_label(shop_title, 16, Color(1, 0.9, 0.5))
	shop_title.text = "Item Shop  (B to close)"
	_shop_panel.add_child(shop_title)
	var shop_items: Array = arena.get_shop_items()
	for i in shop_items.size():
		var sdef: Dictionary = shop_items[i]
		var scost: int = int(sdef.get("cost", 0))
		var sb := _make_button(_shop_panel, "%s — %dg" % [sdef.get("name", "?"), scost])
		sb.pressed.connect(_buy_shop_item.bind(i))
		_shop_btns.append(sb)

	# Minimap, bottom-left: click to center the camera there.
	var mini_panel := PanelContainer.new()
	mini_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	mini_panel.offset_left = 10
	mini_panel.offset_right = 10.0 + MINI + 20.0
	mini_panel.offset_top = -10.0 - MINI - 20.0
	mini_panel.offset_bottom = -10
	UiTheme.style_panel(mini_panel)
	add_child(mini_panel)
	var mini_margin := MarginContainer.new()
	mini_margin.add_theme_constant_override("margin_left", 10)
	mini_margin.add_theme_constant_override("margin_right", 10)
	mini_margin.add_theme_constant_override("margin_top", 10)
	mini_margin.add_theme_constant_override("margin_bottom", 10)
	mini_panel.add_child(mini_margin)
	_mini_rect = TextureRect.new()
	_mini_rect.custom_minimum_size = Vector2(MINI, MINI)
	_mini_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_mini_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mini_margin.add_child(_mini_rect)
	_mini_img = Image.create(int(MINI), int(MINI), false, Image.FORMAT_RGBA8)
	_mini_tex = ImageTexture.create_from_image(_mini_img)
	_mini_rect.texture = _mini_tex
	_mini_rect.gui_input.connect(_mini_input)
	# Bake a terrain base from the ground tile so the minimap reads like a
	# map instead of a void (P4 HUD fidelity).
	_mini_base = Image.create(int(MINI), int(MINI), false, Image.FORMAT_RGBA8)
	var gpath := "res://art/tiles/ground_tile.png"
	if arena != null:
		gpath = str(arena._map_data().get("ground_tex", gpath))
	var gimg := (load(gpath) as Texture2D).get_image()
	var gs := gimg.get_size()
	for py in int(MINI):
		for px in int(MINI):
			var wx := (float(px) / MINI - 0.5) * 180.0
			var wz := (float(py) / MINI - 0.5) * 180.0
			var uu := fposmod((wx + 100.0) / 200.0 * 32.0, 1.0)
			var vv := fposmod((wz + 100.0) / 200.0 * 32.0, 1.0)
			var c := gimg.get_pixel(int(uu * float(gs.x)), int(vv * float(gs.y)))
			_mini_base.set_pixel(px, py, c * Color(0.72, 0.78, 0.84))
		# Lane roads + plaza discs on the minimap (P12): world-space structure
		# so the map reads like a map, not dots on a void. Same ±90 mapping
		# as _mini_dot.
		var s2 := MINI / 180.0
		var road := Color(0.42, 0.38, 0.30)
		for seg in arena._lane_segments():
			var a2: Vector2 = seg[0]
			var b2: Vector2 = seg[1]
			var ln := a2.distance_to(b2)
			var steps := maxi(1, int(ln / 1.5))
			for t in steps:
				var px2 := int(((a2.x + (b2.x - a2.x) * float(t) / float(steps))
						+ 90.0) / 180.0 * MINI)
				var py2 := int(((a2.y + (b2.y - a2.y) * float(t) / float(steps))
						+ 90.0) / 180.0 * MINI)
				for dy in 2:
					for dx in 2:
						if px2 + dx < int(MINI) and py2 + dy < int(MINI):
							_mini_base.set_pixel(px2 + dx, py2 + dy, road)
		for bp in arena._map_data().get("base_positions", []):
			var cx := int((float(bp.x) + 90.0) / 180.0 * MINI)
			var cy := int((float(bp.z) + 90.0) / 180.0 * MINI)
			var rad := int(8.0 * s2)
			for dy in range(-rad, rad + 1):
				for dx in range(-rad, rad + 1):
					if dx * dx + dy * dy <= rad * rad:
						var px3 := cx + dx
						var py3 := cy + dy
						if px3 >= 0 and py3 >= 0 and px3 < int(MINI) \
								and py3 >= 0 and py3 < int(MINI):
							_mini_base.set_pixel(px3, py3,
									Color(0.40, 0.38, 0.34))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_H:
		help_label.text = _help_full if help_label.text != _help_full \
				else "H: help · B: shop · F: fog · M: mute · F11: visuals · ESC: pause"
	elif event is InputEventKey and event.pressed and event.keycode == KEY_B:
		_shop_open = not _shop_open
		_shop_panel.visible = _shop_open
		_shop_frame.visible = _shop_open

func _buy_shop_item(idx: int) -> void:
	if arena != null:
		arena.request_buy_item(idx)

func _on_mute_changed(_is_muted: bool) -> void:
	_update_mute_label()

func _update_mute_label() -> void:
	if mute_label != null and is_instance_valid(mute_label):
		mute_label.text = "SOUND MUTED — press M to unmute"
		mute_label.visible = Sound.muted

func _make_button(parent: Control, text: String, tip := "",
		icon := "") -> Button:
	# Button + caption Label as SIBLINGS in a VBox: in exported builds
	# Button.text and Label children of the Button rendered blank, while
	# Labels elsewhere under the HUD render fine (user F12 reports 12-26).
	# Icons are pre-downscaled to 64 px on disk: Button has no icon scale in
	# 4.8 and 512 px icons blew every button up to ~500 px wide. The icon goes
	# ABOVE the button as a sibling TextureRect (children of a Button render
	# blank in export), so icon-first cards never hit that trap.
	var item := VBoxContainer.new()
	item.add_theme_constant_override("separation", 2)
	parent.add_child(item)
	if icon != "" and ResourceLoader.exists(icon):
		var tex := load(icon) as Texture2D
		if tex != null:
			var ic := TextureRect.new()
			ic.texture = tex
			ic.custom_minimum_size = Vector2(40, 40)
			ic.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			item.add_child(ic)
	var b := Button.new()
	b.text = ""
	if tip != "":
		b.tooltip_text = tip
	UiTheme.style_button(b)
	item.add_child(b)
	var cap := Label.new()
	cap.text = text
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.style_label(cap, 14, UiTheme.FONT_COLOR, false)
	item.add_child(cap)
	b.set_meta("caption", cap)
	_cap_pairs.append([b, cap])
	return b


static func _set_caption(btn: Button, text: String) -> void:
	var cap: Label = btn.get_meta("caption")
	if cap != null:
		cap.text = text

func _update_ability_bar(hero: Node3D, kit_hero: bool) -> void:
	if not kit_hero or hero == null:
		_hud_hero_uid = -1
		_hud_abilities = []
		mana_label.visible = false
		for btn in ability_btns:
			btn.visible = false
		for w in _ability_wraps:
			w.visible = false
		return
	_hud_hero_uid = hero.unit_id
	_hud_abilities = hero.kit_ability_ids()
	var mana_now: float = hero.mana
	mana_label.visible = true
	var kit_name: String = str(Abilities.KITS.get(hero.hero_kit, {}).get("name", "Hero"))
	var deaths: int = int(arena._hero_deaths.get(arena.my_side, 0))
	mana_label.text = "%s Lv.%d  ·  HP %d/%d  ·  Mana %d/%d  ·  Deaths %d" % [
		kit_name, hero.level, int(hero.hp), int(hero.max_hp),
		int(mana_now), int(hero.mana_max), deaths]
	for i in ability_btns.size():
		var btn: Button = ability_btns[i]
		var wrap: VBoxContainer = _ability_wraps[i]
		if i >= _hud_abilities.size():
			btn.visible = false
			wrap.visible = false
			continue
		wrap.visible = true
		var spell_id: String = _hud_abilities[i]
		var sp: Dictionary = Abilities.spell(spell_id)
		var cd: float = float(hero.ability_cds.get(spell_id, 0.0))
		var cost: float = float(sp.get("mana", 0.0))
		btn.visible = true
		var icon_path := "res://art/icons/%s.png" % spell_id
		btn.icon = load(icon_path) if ResourceLoader.exists(icon_path) else null
		var hk := ["1", "2", "3", "4"]
		if cd > 0.0:
			_set_caption(btn, "[%s] %s (%.1fs)" % [hk[i], sp.get("name", "?"), cd])
		else:
			_set_caption(btn, "[%s] %s · %d mana" % [hk[i], sp.get("name", "?"), int(cost)])
		btn.disabled = cd > 0.0 or mana_now < cost
		btn.tooltip_text = sp.get("desc", "")
		var total := maxf(float(sp.get("cooldown", 1.0)), 0.1)
		var frac: float = clampf(cd / total, 0.0, 1.0)
		_ability_cd_fills[i].size = Vector2(maxf(0.0, (btn.size.x - 2.0) * frac), 3)

func _cast_hud_ability(idx: int) -> void:
	if arena != null and _hud_hero_uid >= 0 and idx < _hud_abilities.size():
		arena.request_cast(_hud_hero_uid, _hud_abilities[idx])

func _make_sel_row() -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	sel_panel.add_child(row)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 13)
	label.custom_minimum_size = Vector2(90, 0)
	row.add_child(label)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	bg.custom_minimum_size = Vector2(84, 10)
	row.add_child(bg)
	var fill := ColorRect.new()
	fill.color = Color(0.2, 0.9, 0.2)
	fill.position = Vector2(2, 2)
	fill.size = Vector2(80, 6)
	bg.add_child(fill)
	return {"label": label, "fill": fill}

func _make_stat_label(parent: Node) -> Label:
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color(0.9, 0.9, 0.95))
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	lbl.add_theme_constant_override("outline_size", 4)
	parent.add_child(lbl)
	return lbl


## Kill-feed line (Dota-style): centered label under the top bar, fades out.
## Chunk 6: heraldic crest plate for the top bar (ColorRect fallback when
## the art is missing, so headless/minimal installs never show a hole).
func _make_crest_tile(crest_name: String) -> Control:
	var path := "res://art/ui/%s.png" % crest_name
	if ResourceLoader.exists(path):
		var tr := TextureRect.new()
		tr.texture = load(path)
		tr.custom_minimum_size = Vector2(40, 40)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return tr
	var cr := ColorRect.new()
	cr.color = Color(0.2, 0.4, 0.9) if crest_name == "crest_ally" else Color(0.8, 0.25, 0.2)
	cr.custom_minimum_size = Vector2(40, 40)
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return cr


func push_kill_feed(text: String, color: Color) -> void:
	if _feed_box == null:
		return
	while _feed_box.get_child_count() >= 4:
		var old: Node = _feed_box.get_child(0)
		_feed_box.remove_child(old)
		old.queue_free()
	var lbl := Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	lbl.add_theme_constant_override("outline_size", 5)
	_feed_box.add_child(lbl)
	var t := create_tween()
	t.tween_interval(3.5)
	t.tween_property(lbl, "modulate:a", 0.0, 1.0)
	t.tween_callback(lbl.queue_free)


func _process(delta: float) -> void:
	for p in _cap_pairs:
		(p[1] as Label).visible = (p[0] as Button).visible
	if arena == null or arena.my_side == -1:
		return
	var rt: float = float(arena._hero_respawns.get(arena.my_side, 0.0))
	_respawn_label.visible = rt > 0.0
	if rt > 0.0:
		_respawn_label.text = "HERO RESPAWNS IN %d" % ceili(rt)
	var pending: bool = not arena._pending_point_cast.is_empty()
	_cast_hint.visible = pending
	if pending:
		_cast_hint.text = "Click a ground target — right-click or ESC cancels"
	var econ: Dictionary = arena.economy.get(arena.my_side, {"gold": 0, "lumber": 0})
	var gold: int = econ.gold
	gold_label.text = "Gold %d" % gold
	lumber_label.text = "Lumber %d" % int(econ.lumber)
	food_label.text = "Food %d/%d" % [
		arena.food_used(arena.my_side), arena.food_cap(arena.my_side)]
	# P11 chrome: top bar score/timer/tiles, stat column, shop owned grid.
	var esides: Array = arena.spawned_sides.keys()
	esides.sort()
	var enemy_side := -1
	for s in esides:
		if int(s) != arena.my_side:
			enemy_side = int(s)
			break
	if _top_mine != null:
		# Chunk 6: tiles may be crest TextureRects — tint via modulate.
		_top_mine.modulate = arena.SIDE_COLORS.get(arena.my_side, Color.WHITE)
		if enemy_side >= 0:
			_top_enemy.modulate = arena.SIDE_COLORS.get(enemy_side, Color.WHITE)
		var km: int = int(arena.side_kills.get(arena.my_side, 0))
		var ke: int = int(arena.side_kills.get(enemy_side, 0)) \
				if enemy_side >= 0 else 0
		_top_score.text = "%d : %d" % [km, ke]
		var ms: int = int(arena._match_seconds)
		_top_timer.text = "%d:%02d" % [int(ms / 60.0), ms % 60]
		var hero_s: Node3D = arena._hero_for_side(arena.my_side)
		if hero_s != null:
			_stat_dmg.text = "DMG %d" % int(hero_s.attack_damage)
			_stat_arm.text = "ARM %d" % int(hero_s.armor)
			_stat_lvl.text = "LV %d" % int(hero_s.level)
		else:
			_stat_dmg.text = ""
			_stat_arm.text = ""
			_stat_lvl.text = ""
	if _shop_open and _owned_box != null:
		var hero_o: Node3D = arena._hero_for_side(arena.my_side)
		var inv: Array = hero_o.inventory if hero_o != null else []
		var sig := ",".join(inv)
		if sig != _owned_sig:
			_owned_sig = sig
			for oc in _owned_box.get_children():
				oc.queue_free()
			var counts := {}
			var order: Array = []
			for it in inv:
				if not counts.has(it):
					counts[it] = 0
					order.append(it)
				counts[it] = int(counts[it]) + 1
			for it in order:
				var tile := ColorRect.new()
				tile.custom_minimum_size = Vector2(22, 22)
				tile.color = Color.from_hsv(
						fmod(float(hash(it)) / 1e9, 1.0), 0.5, 0.8)
				_owned_box.add_child(tile)
				var cnt := Label.new()
				cnt.text = "×%d" % int(counts[it])
				cnt.add_theme_font_size_override("font_size", 12)
				_owned_box.add_child(cnt)
	# P12: grade tint per theme + narrow-window band shrink. The band width is
	# CAPTION-driven (buttons carry no minimum), so the lever is the caption
	# font size; a bool guard keeps the default capture from re-firing (gate
	# D1-D3, 12-27: a `== 0.0` guard poisoned on a 0.0 base).
	if _grade != null:
		var theme12 := str(arena._map_data().get("theme", "winter"))
		_grade.color = Color(1.0, 0.82, 0.55, 0.05) if theme12 == "summer" \
				else Color(0.65, 0.78, 1.0, 0.06)
	var vw: float = get_viewport().get_visible_rect().size.x
	if not _band_cap and ability_btns.size() > 0:
		_band_cap = true
		for p in _cap_pairs:
			_cap_f0.append((p[1] as Label).get_theme_font_size("font_size"))
	var small := vw < 1100.0
	if small != _band_small:
		_band_small = small
		for i in _cap_pairs.size():
			(_cap_pairs[i][1] as Label).add_theme_font_size_override(
					"font_size", 12 if small else int(_cap_f0[i]))
	_mini_timer += delta
	if _mini_timer >= 0.2:
		_mini_timer = 0.0
		_update_minimap()
	if squad_tier_btn != null and squad_tier_btn.visible:
		var tier: int = int(arena.squad_tier.get(arena.my_side, 0))
		if tier + 1 >= arena.SQUAD_TIERS.size():
			_set_caption(squad_tier_btn, "Squad: max tier")
			squad_tier_btn.disabled = true
		else:
			var tcost: int = int(arena.SQUAD_TIER_COST[tier + 1])
			_set_caption(squad_tier_btn, "Squad: %s (%dg)" % [
					arena.SQUAD_TIERS[tier + 1].name, tcost])
			squad_tier_btn.disabled = gold < tcost
		squad_boost_btn.disabled = gold < int(arena.SQUAD_BOOST_COST)

	farm_btn.disabled = gold < arena.COST_FARM
	barracks_btn.disabled = gold < arena.COST_BARRACKS
	tower_btn.disabled = gold < arena.COST_TOWER
	blacksmith_btn.disabled = gold < arena.COST_BLACKSMITH
	altar_btn.disabled = gold < arena.COST_ALTAR
	worker_btn.disabled = gold < arena.COST_WORKER
	soldier_btn.disabled = gold < arena.COST_SOLDIER
	hero_btn.disabled = gold < arena.COST_HERO
	attack_btn.disabled = arena.selected.is_empty()

	# Shop buttons: dim items the player can't afford.
	var shop_defs: Array = arena.get_shop_items()
	for i in _shop_btns.size():
		var sb: Button = _shop_btns[i]
		sb.disabled = gold < int(shop_defs[i].get("cost", 0))

	# Context buttons for the selected building (own side only).
	var b: Node3D = arena.selected_building
	worker_btn.visible = b != null and b.kind == "townhall" and b.side == arena.my_side
	soldier_btn.visible = b != null and b.kind == "barracks" and b.side == arena.my_side
	hero_btn.visible = b != null and b.kind == "altar" and b.side == arena.my_side
	var upgs: Dictionary = arena.upgrades.get(arena.my_side, {"attack": false, "armor": false})
	upg_attack_btn.visible = b != null and b.kind == "blacksmith" and b.side == arena.my_side and not upgs.attack
	upg_armor_btn.visible = b != null and b.kind == "blacksmith" and b.side == arena.my_side and not upgs.armor
	upg_attack_btn.disabled = gold < arena.COST_UPGRADE
	upg_armor_btn.disabled = gold < arena.COST_UPGRADE

	# Hero ability buttons: kit spells (Hero Arena) or Classic nova/heal.
	var hero: Node3D = arena._first_selected_hero()
	if hero == null:
		# Mana/status are per hero: show YOUR hero when nothing is selected.
		hero = arena._hero_for_side(arena.my_side)
	var kit_hero: bool = hero != null and hero.has_kit()
	if _hud_por_frame != null:
		if hero != null:
			var ppath := str(Abilities.KITS.get(hero.hero_kit, {}).get("sprite", ""))
			if ppath == "" or not ResourceLoader.exists(ppath):
				ppath = "res://art/heroes/hero_frostwarden.png"
			_hud_por_tex.texture = load(ppath)
			_hud_por_frame.visible = true
		else:
			_hud_por_frame.visible = false
	nova_btn.visible = hero != null and not kit_hero and hero.level >= 2
	heal_btn.visible = hero != null and not kit_hero and hero.level >= 4
	if hero != null and not kit_hero:
		nova_btn.disabled = hero.nova_cooldown > 0.0
		heal_btn.disabled = hero.heal_cooldown > 0.0
		_set_caption(nova_btn, "[1] Holy Nova (%ds)" % ceili(hero.nova_cooldown) if hero.nova_cooldown > 0.0 else "[1] Holy Nova")
		_set_caption(heal_btn, "[2] Lay on Hands (%ds)" % ceili(hero.heal_cooldown) if hero.heal_cooldown > 0.0 else "[2] Lay on Hands")
	_update_ability_bar(hero, kit_hero)

	# Hint line.
	if b != null:
		hint_label.text = "%s selected (HP %.0f/%.0f)" % [b.kind, b.hp, b.max_hp]
	elif arena.tutorial_step < arena.tut_steps().size():
		hint_label.text = "▶ " + str(arena.tut_steps()[arena.tutorial_step])
	elif arena.selected.is_empty():
		hint_label.text = "Tip: click your Town Hall to train workers · dbl-click a unit selects all of its type"
	elif hero != null and not hero.inventory.is_empty():
		hint_label.text = "Hero items: %s" % ", ".join(hero.inventory)
	else:
		hint_label.text = ""

	_update_selection_panel()
	# The selection frame is an empty dark slab when nothing is selected.
	if _sel_frame != null:
		_sel_frame.visible = not arena.selected.is_empty() \
				or arena.selected_building != null

# ---------------------------------------------------------------- minimap

func _mini_dot(pos: Vector3, s: float, color: Color, size: int) -> void:
	var n := int(MINI)
	var cx := int((pos.x + 90.0) * s)
	var cy := int((pos.z + 90.0) * s)
	var half := size / 2
	for dy in size:
		for dx in size:
			var px := cx - half + dx
			var py := cy - half + dy
			if px >= 0 and py >= 0 and px < n and py < n:
				_mini_img.set_pixel(px, py, color)

func _mini_ring(pos: Vector3, s: float, color: Color, radius: int) -> void:
	var n := int(MINI)
	var cx := int((pos.x + 90.0) * s)
	var cy := int((pos.z + 90.0) * s)
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if absi(dx) != radius and absi(dy) != radius:
				continue
			var px := cx + dx
			var py := cy + dy
			if px >= 0 and py >= 0 and px < n and py < n:
				_mini_img.set_pixel(px, py, color)

func _update_minimap() -> void:
	if _mini_img == null or arena == null or arena.my_side == -1:
		return
	if _mini_base != null:
		var n0 := _mini_img.get_size()
		_mini_img.blit_rect(_mini_base, Rect2i(0, 0, n0.x, n0.y), Vector2i.ZERO)
	else:
		_mini_img.fill(Color(0.03, 0.045, 0.08))
	var s := MINI / 180.0
	var my: int = arena.my_side
	for id in arena.resources:
		var r: Node3D = arena.resources[id]
		var rc := Color(0.95, 0.8, 0.2) if r.resource_type == "gold" \
			else Color(0.4, 0.75, 0.35)
		_mini_dot(r.global_position, s, rc, 3)
	for id in arena.buildings:
		var b: Node3D = arena.buildings[id]
		var bc := Color(0.3, 0.55, 1.0) if b.side == my else Color(0.95, 0.35, 0.25)
		_mini_dot(b.global_position, s, bc, 4)
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if not u.visible:
			continue
		var uc := Color(0.45, 0.7, 1.0) if u.side == my else Color(1.0, 0.5, 0.4)
		var sz := 5 if u.unit_type == "hero" else 2
		_mini_dot(u.global_position, s, uc, sz)
	# Specimen pings (backlog #5): fading Warden marks; the ring grows as it fades.
	for p in arena.minimap_pings:
		var pt: float = clampf(float(p["t"]) / arena.PING_LIFE, 0.0, 1.0)
		var pc: Color = arena.SIDE_COLORS.get(int(p["side"]), Color.WHITE)
		pc.a = pt
		_mini_ring(Vector3(p["pos"].x, 0, p["pos"].z), s, pc,
				3 + int((1.0 - pt) * 5.0))
	_mini_dot(Vector3(arena.cam_target.x, 0, arena.cam_target.z), s,
		Color(1, 1, 1, 0.9), 3)
	_mini_tex.update(_mini_img)

func _mini_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and arena != null:
		var s := MINI / 180.0
		var wp := Vector3(event.position.x / s - 90.0, 0,
				event.position.y / s - 90.0)
		if event.button_index == MOUSE_BUTTON_LEFT:
			arena.center_camera_on(wp)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			# Specimen ping (backlog 12-27 evening #5): mark the spot for everyone.
			arena.request_minimap_ping(wp)

func _update_selection_panel() -> void:
	# Rebuild rows only when the selection changes.
	var sig := ""
	for id in arena.selected:
		sig += str(id) + ","
	if arena.selected_building != null:
		sig += "B" + str(arena.selected_building.building_id)
	if sig == _sel_signature:
		pass  # rows exist; just refresh below
	else:
		_sel_signature = sig
		for row in _sel_rows:
			row.label.get_parent().queue_free()
		_sel_rows.clear()
		var shown := mini(arena.selected.size(), 10)
		for i in shown:
			_sel_rows.append(_make_sel_row())
		# Compact frame: hug the rows instead of a fixed tall slab
		# (advisor round 5: compact box with 1-2 units selected).
		var fh := 34.0 + float(shown) * 22.0
		_sel_frame.offset_top = -(54.0 + fh)

	# Refresh labels + bars.
	for i in _sel_rows.size():
		var row: Dictionary = _sel_rows[i]
		if i < arena.selected.size():
			var u: Node3D = arena.units.get(arena.selected[i])
			if u == null:
				row.label.text = "?"
				row.fill.size = Vector2(0, 6)
				continue
			var disp: String = str(u.unit_type)
			if u.unit_type == "soldier":
				disp = "Footman"
			elif u.unit_type == "creep":
				disp = "Enemy creep"
			row.label.text = "Hero Lv.%d" % u.level if u.unit_type == "hero" else disp
			var ratio: float = u.hp_ratio()
			row.fill.size = Vector2(80 * clampf(ratio, 0.0, 1.0), 6)
			row.fill.color = Color(0.2, 0.9, 0.2) if ratio > 0.5 else (
				Color(0.95, 0.8, 0.1) if ratio > 0.25 else Color(0.9, 0.2, 0.2))
		elif arena.selected_building != null:
			var b: Node3D = arena.selected_building
			row.label.text = b.kind
			var ratio2: float = b.hp / b.max_hp if b.max_hp > 0.0 else 0.0
			row.fill.size = Vector2(80 * clampf(ratio2, 0.0, 1.0), 6)
			row.fill.color = Color(0.2, 0.9, 0.2) if ratio2 > 0.5 else (
				Color(0.95, 0.8, 0.1) if ratio2 > 0.25 else Color(0.9, 0.2, 0.2))