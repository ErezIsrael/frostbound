extends Node
## Main menu flow: choose mode -> choose map -> choose how to play, then
## start the arena with the chosen config. Practice (vs AI) is the primary
## path; LAN host/join supports 2-5 players (mode/map sync is a later step).

const PORT := 7777
const MAX_PLAYERS := 8
const GameConfig := preload("res://scripts/game_config.gd")
const Abilities := preload("res://scripts/abilities.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const OpeningScreen := preload("res://scripts/opening_screen.gd")
const MenuBackdrop := preload("res://scripts/menu_backdrop.gd")
const Visuals := preload("res://scripts/visuals.gd")

var _menu: Control
var _vbox: VBoxContainer
var _status: Label
var _name_edit: LineEdit
var _ip_edit: LineEdit

var _player_name := "Player"
var _mode := "classic"
var _map := "summer_meadow"
var _hero_kit := "orr"
var _ai_difficulty := "normal"
var _arena: Node3D = null
# LAN lobby state (host-authoritative): roster of peer kits, lobby overlay.
var _in_lobby := false
var _is_host := false
var _lobby: CanvasLayer
var _roster_label: Label
var _peer_kits := {}
var _last_solo := true
var _step := 1
var _opening: Control = null

func _ready() -> void:
	if "--selftest" in OS.get_cmdline_args() \
			or "--selftest" in OS.get_cmdline_user_args() \
			or "--selftest-wide" in OS.get_cmdline_args() \
			or "--selftest-wide" in OS.get_cmdline_user_args():
		_run_selftest("--selftest-wide" in OS.get_cmdline_args()
				or "--selftest-wide" in OS.get_cmdline_user_args())
		return
	if "--selftest-unit3d" in OS.get_cmdline_args() \
			or "--selftest-unit3d" in OS.get_cmdline_user_args():
		_run_unit3d_selftest()
		return
	if "--selftest-opening" in OS.get_cmdline_args() \
			or "--selftest-opening" in OS.get_cmdline_user_args():
		_run_opening_selftest()
		return
	for a in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if str(a).begins_with("--selftest-orn"):
			_run_orn_selftest(str(a).trim_prefix("--selftest-orn").trim_prefix("="))
		if str(a).begins_with("--selftest-tour"):
			_run_selftest_tour(str(a).trim_prefix("--selftest-tour").trim_prefix("="))
			return
		if str(a).begins_with("--selftest-skirmish"):
			_run_skirmish_selftest()
			return
		if str(a).begins_with("--selftest-report"):
			_run_report_selftest()
			return
	_map = GameConfig.first_map_for_mode(_mode)
	# The atmospheric opening plays once per process, on a real display only
	# (headless runs — the test suite — drive menus directly).
	if OpeningScreen.has_played() or DisplayServer.get_name() == "headless":
		_build_menu()
	else:
		_opening = OpeningScreen.new()
		_opening.finished.connect(_on_opening_finished)
		add_child(_opening)

func _on_opening_finished() -> void:
	_opening = null
	_build_menu()

## Opening-screen self-test: let the reveal sequence finish, capture the
## framebuffer to user://opening.png and quit (same ssh/CI channel as the
## arena selftest).
func _run_opening_selftest() -> void:
	var o: Control = OpeningScreen.new()
	add_child(o)
	var t := get_tree().create_timer(5.2)
	t.timeout.connect(func() -> void:
		var t2 := get_tree().create_timer(0.3)
		t2.timeout.connect(func() -> void:
			var img := get_viewport().get_texture().get_image()
			img.save_png("user://opening.png")
			print("OPENING_SHOT saved")
			get_tree().quit()))

## Render self-test: boot a solo Hero Arena match, let it simulate
## and render, save the framebuffer, quit. Can be launched
## non-interactively (CI, ssh) so the game verifies itself
## without a human tester.
func _run_selftest(wide := false) -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	var t := get_tree().create_timer(6.0)
	t.timeout.connect(func() -> void:
		# Close camera so units are judgeable in the shot; capture one frame
		# later so the new camera position is actually rendered.
		if arena.camera != null:
			if wide:
				# Wide zoomed-out edge view — the user's F12 complaint frame:
				# border rocks + fog must not dominate or wash the scene.
				arena.cam_target = Vector3(35, 0, 0)
				arena.cam_zoom = 30.0
				arena.camera.position = Vector3(0, 30, 21)
			else:
				arena.camera.position = Vector3(0, 16.0, 11.0)
		var t2 := get_tree().create_timer(0.4)
		t2.timeout.connect(func() -> void:
			for id in arena.units:
				var u: Node3D = arena.units[id]
				if u.unit_type == "soldier":
					print("DBG soldier pos=", u.global_position, " scale=",
							u._body.scale, " ps=",
							(u._body as Sprite3D).pixel_size)
					break
			var img := get_viewport().get_texture().get_image()
			img.save_png("user://selftest.png")
			print("SELFTEST_SHOT saved")
			get_tree().quit()))

## Mid-lane skirmish readability probe (user pre-LAN ask): let the lane
## creeps clash mid-map, frame the clash close, step both heroes into it and
## force their first spells so projectile/effect VFX share the frame; save
## to user://selftest_skirmish.png. Close pose only (ssh-safe).
func _run_skirmish_selftest() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	if arena.has_method("_onb_dismiss"):
		arena._onb_dismiss()
	var t := get_tree().create_timer(9.0)
	t.timeout.connect(func() -> void:
		# Clash centroid: units within 30 m of the origin (mid-map fight).
		var c := Vector3.ZERO
		var n := 0
		for id in arena.units:
			var u: Node3D = arena.units[id]
			if u == null or not is_instance_valid(u) or u.hp <= 0 \
					or u._dying:
				continue
			var p2 := Vector2(u.global_position.x, u.global_position.z)
			if p2.length() < 30.0:
				c += Vector3(p2.x, 0, p2.y)
				n += 1
		var ctr := Vector3.ZERO
		if n > 0:
			ctr = c / float(n)
		if arena.camera != null:
			arena.cam_target = ctr
			arena.cam_zoom = 15.0
			arena.camera.position = ctr + Vector3(0, 15, 10)
		var t2 := get_tree().create_timer(0.6)
		t2.timeout.connect(func() -> void:
			var A: Script = load("res://scripts/abilities.gd")
			for side in [0, 1]:
				var h: Node3D = arena._hero_for_side(int(side))
				if h == null or not is_instance_valid(h) or h.hp <= 0 \
						or not h.has_kit():
					continue
				# Step the hero into the clash so casts land in frame.
				var ox: float = 6.0 if int(side) == 0 else -6.0
				h.global_position = ctr + Vector3(ox, 0, 3.0)
				var foe: Node3D = _probe_foe(arena, h, int(side))
				var ids: Array = h.kit_ability_ids()
				var casts := 0
				for k in mini(ids.size(), 2):
					var sp: Dictionary = A.spell(str(ids[k]))
					var kind: String = str(sp.get("target", "self"))
					var ok := false
					if kind == "self" or kind == "self_aoe":
						ok = h.cast_spell(str(ids[k]), h.global_position)
					elif foe != null:
						ok = h.cast_spell(str(ids[k]), foe.global_position, foe)
					if ok:
						casts += 1
				print("SKIRMISH side=", side, " casts=", casts)
			var t3 := get_tree().create_timer(1.1)
			t3.timeout.connect(func() -> void:
				var img := get_viewport().get_texture().get_image()
				img.save_png("user://selftest_skirmish.png")
				print("SKIRMISH_SHOT saved")
				get_tree().quit())
		)
	)

## Playtest-report chain probe (real display only — the overlay is gated out
## of headless): boot, wait for the world to settle, send a report through the
## relay and print the status; the relay's chat wake is the end-to-end proof.
func _run_report_selftest() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	if arena.has_method("_onb_dismiss"):
		arena._onb_dismiss()
	var t := get_tree().create_timer(3.0)
	t.timeout.connect(func() -> void:
		var rep = arena.get("_report")
		if rep == null:
			print("REPORT_PROBE no overlay (headless?)")
			get_tree().quit(1)
			return
		arena._set_report_open(true)
		var paused_ok: bool = get_tree().paused
		rep.send("SELFTEST REPORT — verify the playtest-report chain (relay -> dev chat wake) + pause/resume.")
		# process_always: the tree is PAUSED here (the probe opened the panel);
		# a default timer would never fire under the pause (12-30 hang).
		var t2 := get_tree().create_timer(2.5, true)
		t2.timeout.connect(func() -> void:
			arena._set_report_open(false)
			var resume_ok: bool = not get_tree().paused
			print("REPORT_PROBE status=", rep.last_status,
					" pause_on_open=", paused_ok, " resume_on_close=", resume_ok)
			get_tree().quit(0 if str(rep.last_status).begins_with("sent") \
					and paused_ok and resume_ok else 1)))

func _probe_foe(arena: Node3D, h: Node3D, side: int) -> Node3D:
	var best: Node3D = null
	var best_d := 1e9
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u == null or not is_instance_valid(u) or u.hp <= 0 \
				or u._dying:
			continue
		if int(u.side) == side:
			continue
		var d: float = h.global_position.distance_to(u.global_position)
		if d < best_d and d < 20.0:
			best_d = d
			best = u
	return best

## 1.2 root-cause probe: close pose framing the side-0 town hall AND a squad
## soldier together — the render difference between the two isolates the unit
## sliver bug (buildings render fine, units sliver). Prints body/material
## telemetry so the hypothesis tree can be judged from one capture.
## Close pose only — wide poses hang the session-0 GPU renderer.
func _run_selftest_tour(map_id := "summer_meadow") -> void:
	# Bare --selftest-tour (the nightly task) trims to "" — an explicit empty
	# argument defeats the default and MAPS.get("", {}) yields an empty theme
	# dict (winter palette, fallback layout): the 12-31 nightly tour shots read
	# dark and plaza-less because of this, not a world regression.
	if map_id == "":
		map_id = "summer_meadow"
	# Autonomous capture tour: cycle fixed camera poses, saving one png per
	# pose, so the agent can review the game WITHOUT the user F12-ing. Close
	# poses are ssh-safe; the top-down pose is last (wide poses can hang the
	# session-0 GPU) so earlier shots survive a hang.
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = map_id
	add_child(arena)
	# Dismiss the first-run onboarding card so it doesn't block the shots.
	if arena.has_method("_onb_dismiss"):
		arena._onb_dismiss()
	var poses: Array = [
		["tour_base", Vector3(0, 16.0, 11.0), Vector3.ZERO],
		["tour_units", Vector3(0, 9.0, 6.0), Vector3.ZERO],
		["tour_mid", Vector3(0, 22.0, 16.0), Vector3.ZERO],
		["tour_map", Vector3(0, 60.0, 0.5), Vector3(9e9, 0, 9e9)],
	]
	for p in poses:
		if arena.camera != null:
			arena.cam_target = (arena._base_pos(0) if Vector2(p[2]).length() < 1.0
					else Vector3(0, 0, 0))
			arena.camera.position = p[1]
			if str(p[0]) == "tour_map":
				arena.camera.look_at(Vector3(0, 0, 0))
		await get_tree().create_timer(0.7).timeout
		var img := get_viewport().get_texture().get_image()
		img.save_png("user://" + str(p[0]) + ".png")
		print("TOUR_SHOT ", p[0])
	get_tree().quit()

func _run_unit3d_selftest() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	var t := get_tree().create_timer(6.0)
	t.timeout.connect(func() -> void:
		var th: Node3D = null
		var sol: Node3D = null
		for id in arena.buildings:
			var b: Node3D = arena.buildings[id]
			if th == null and b.kind == "townhall" and b.side == 0:
				th = b
		for id in arena.units:
			var u: Node3D = arena.units[id]
			if sol == null and u.unit_type == "soldier" and u.side == 0:
				sol = u
		# Spawn the two unit types hero_arena doesn't start with so ONE close
		# shot verifies soldier + creep + worker + hero + town hall together.
		var base: Vector3 = arena._base_pos(0)
		arena._next_unit_id += 1
		arena._spawn_unit(arena._next_unit_id,
				base + Vector3(-4.0, 0, 9),
				arena.SIDE_COLORS.get(0, Color.WHITE), 0, "worker")
		arena._next_unit_id += 1
		arena._spawn_unit(arena._next_unit_id, base + Vector3(4.0, 0, 9),
				arena.CREEP_COLOR, 0, "creep", {"bounty": 40, "xp": 20})
		arena.cam_target = base + Vector3(0, 0, 5)
		arena.camera.position = Vector3(0, 9.0, 13.0)
		arena.camera.rotation = Vector3(deg_to_rad(-38.0), 0, 0)
		_telemetry_body("townhall", th)
		for id in arena.units:
			_telemetry_body(str(arena.units[id].unit_type), arena.units[id])
		var t2 := get_tree().create_timer(0.5)
		t2.timeout.connect(func() -> void:
			var img := get_viewport().get_texture().get_image()
			img.save_png("user://selftest_unit3d.png")
			print("UNIT3D_SHOT saved")
			get_tree().quit()))

func _telemetry_body(label: String, root: Node3D) -> void:
	if root == null:
		print("TELEMETRY %s: MISSING" % label)
		return
	print("TELEMETRY %s pos=%s scale=%s world_aabb=%s" % [label,
			root.global_position, root.scale, Visuals._model_aabb(root)])
	var body: Variant = root.get("_body")
	if body is Node3D:
		print("TELEMETRY %s body scale=%s pos=%s" % [label,
				(body as Node3D).scale, (body as Node3D).position])
	for mi in Visuals._mesh_instances(root):
		var m: MeshInstance3D = mi
		var mat: BaseMaterial3D = m.get_active_material(0) as BaseMaterial3D
		print("TELEMETRY %s mesh '%s' aabb=%s cull=%s alb=%s shade=%s" % [label,
				m.name, m.get_aabb(),
				str(mat.cull_mode) if mat != null else "nomat",
				str(mat.albedo_color) if mat != null else "?",
				str(mat.shading_mode) if mat != null else "?"])

## Ornament render probe (R3): close camera on the first placed TRELLIS2
## prop — the plain selftest camera frames the base plaza but leaves the
## rim ornaments out of shot, so target-GPU verification needs its own pose.
func _run_orn_selftest(key := "") -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	var t := get_tree().create_timer(6.0)
	t.timeout.connect(func() -> void:
		var root := arena.find_child("ornaments", true, false)
		var target := Vector3.ZERO
		if root != null:
			for h in root.get_children():
				if key == "" or (h.get_child_count() > 0 \
						and str(h.get_child(0).name) == key):
					target = h.global_position
					break
		arena.cam_target = target
		arena.cam_zoom = 10.0
		arena.camera.position = Vector3(0, 7.0, 8.0)
		var t2 := get_tree().create_timer(0.4)
		t2.timeout.connect(func() -> void:
			var img := get_viewport().get_texture().get_image()
			img.save_png("user://orn_%s.png" % ("all" if key == "" else key))
			print("ORN_SELFTEST_SHOT saved ", key)
			get_tree().quit()))

# ---------- menu scaffolding ----------

func _build_menu() -> void:
	_menu = Control.new()
	_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_menu)
	# The menu shares the opening's night backdrop (dimmed) so the whole
	# front-end feels like one place; a light veil keeps panels readable.
	var bg := MenuBackdrop.new()
	bg.intensity = 0.55
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(bg)
	var veil := ColorRect.new()
	veil.color = Color(0.012, 0.02, 0.045, 0.5)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(veil)
	# Normalize the ambience bed after a themed match (summer chirps -> wind).
	Sound.set_ambience_theme("winter")
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(520, 0)
	UiTheme.style_panel(panel)
	_menu.add_child(panel)
	_vbox = VBoxContainer.new()
	_vbox.add_theme_constant_override("separation", 10)
	panel.add_child(_vbox)
	_fill()

func _clear() -> void:
	for c in _vbox.get_children():
		_vbox.remove_child(c)
		c.queue_free()

func _fill() -> void:
	_clear()
	var title := Label.new()
	title.text = "TRIALGROUND"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(title, 40, Color(0.75, 0.88, 1.0))
	_vbox.add_child(title)
	var sub := Label.new()
	sub.text = _step_title()
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.style_label(sub, 14, Color(1, 1, 1, 0.7))
	_vbox.add_child(sub)
	match _step:
		1: _step_mode()
		2: _step_map()
		3:
			if _mode == "hero_arena":
				_step_hero()
			else:
				_step_play()
		4: _step_play()
	_style_tree(_vbox)

## Walk the menu tree and theme every button/input (called after each _fill).
func _style_tree(node: Node) -> void:
	for c in node.get_children():
		if c is Button:
			UiTheme.style_button(c)
		elif c is LineEdit:
			(c as LineEdit).add_theme_color_override("font_color", UiTheme.FONT_COLOR)
			(c as LineEdit).add_theme_color_override(
				"font_placeholder_color", Color(0.5, 0.55, 0.65))
		_style_tree(c)

func _step_title() -> String:
	match _step:
		1: return "Choose your mode"
		2: return "Choose a map  —  %s" % GameConfig.MODES[_mode].name
		3:
			if _mode == "hero_arena":
				return "Choose your hero"
			return "Choose how to play"
		4: return "Choose how to play"
	return ""

func _add_back() -> void:
	var back := Button.new()
	back.text = "< Back"
	back.pressed.connect(func() -> void:
		_step = maxi(1, _step - 1)
		_fill())
	_vbox.add_child(back)

# ---------- step 1: mode + name ----------

func _step_mode() -> void:
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Your name"
	_name_edit.text = _player_name
	_vbox.add_child(_name_edit)
	for mode_id in GameConfig.MODES:
		var m: Dictionary = GameConfig.MODES[mode_id]
		var btn := Button.new()
		btn.text = "%s  —  %s" % [m.name, m.tagline]
		btn.tooltip_text = m.desc
		if mode_id == _mode:
			btn.modulate = Color(0.6, 1.0, 0.6)
		btn.pressed.connect(func() -> void: _pick_mode(mode_id))
		_vbox.add_child(btn)
		var d := Label.new()
		d.text = m.desc
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.modulate = Color(1, 1, 1, 0.6)
		d.add_theme_font_size_override("font_size", 12)
		_vbox.add_child(d)

func _pick_mode(mode_id: String) -> void:
	Sound.play("click")
	if _name_edit != null:
		_player_name = _name_edit.text
	_mode = mode_id
	_map = GameConfig.first_map_for_mode(_mode)
	_step = 2
	_fill()

# ---------- step 2: map ----------

func _step_map() -> void:
	for map_id in GameConfig.maps_for_mode(_mode):
		var m: Dictionary = GameConfig.MAPS[map_id]
		var btn := Button.new()
		btn.text = m.name
		if map_id == _map:
			btn.modulate = Color(0.6, 1.0, 0.6)
		btn.pressed.connect(func() -> void: _pick_map(map_id))
		_vbox.add_child(btn)
		var d := Label.new()
		d.text = m.desc
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.modulate = Color(1, 1, 1, 0.6)
		d.add_theme_font_size_override("font_size", 12)
		_vbox.add_child(d)
	_add_back()

func _pick_map(map_id: String) -> void:
	Sound.play("click")
	_map = map_id
	_step = 3
	_fill()

# ---------- step 3 (Hero Arena): hero choice ----------

func _step_hero() -> void:
	for kit_id in Abilities.KITS:
		var k: Dictionary = Abilities.KITS[kit_id]
		var btn := Button.new()
		btn.text = "%s  —  %s" % [k.name, k.role]
		btn.tooltip_text = k.desc
		if kit_id == _hero_kit:
			btn.modulate = Color(0.6, 1.0, 0.6)
		btn.pressed.connect(_pick_hero.bind(kit_id))
		_vbox.add_child(btn)
		var d := Label.new()
		d.text = k.desc
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.modulate = Color(1, 1, 1, 0.6)
		d.add_theme_font_size_override("font_size", 12)
		_vbox.add_child(d)
	_add_back()

func _pick_hero(kit_id: String) -> void:
	Sound.play("click")
	_hero_kit = kit_id
	_step = 4
	_fill()

func _pick_difficulty(diff_id: String) -> void:
	Sound.play("click")
	_ai_difficulty = diff_id
	_fill()

# ---------- step 3/4: how to play ----------

func _step_play() -> void:
	var summary := Label.new()
	if _mode == "hero_arena":
		summary.text = "Mode: %s    |    Map: %s    |    Hero: %s    |    AI: %s" % [
			GameConfig.MODES[_mode].name, GameConfig.MAPS[_map].name,
			Abilities.KITS.get(_hero_kit, {}).get("name", "?"), _ai_difficulty.capitalize()]
	else:
		summary.text = "Mode: %s    |    Map: %s    |    AI: %s" % [
			GameConfig.MODES[_mode].name, GameConfig.MAPS[_map].name,
			_ai_difficulty.capitalize()]
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary.add_theme_font_size_override("font_size", 15)
	_vbox.add_child(summary)

	# AI difficulty picker (solo practice only affects the AI side).
	var diff_box := HBoxContainer.new()
	diff_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_vbox.add_child(diff_box)
	for diff_id in ["easy", "normal", "hard"]:
		var dbtn := Button.new()
		dbtn.text = diff_id.capitalize()
		dbtn.tooltip_text = {
			"easy": "Relaxed AI — slow waves, small army.",
			"normal": "Standard AI — the reference difficulty.",
			"hard": "Fast waves, big army, bonus gold.",
		}.get(diff_id, "")
		if diff_id == _ai_difficulty:
			dbtn.modulate = Color(0.6, 1.0, 0.6)
		dbtn.pressed.connect(_pick_difficulty.bind(diff_id))
		diff_box.add_child(dbtn)

	var solo_btn := Button.new()
	solo_btn.text = "Play solo  (practice vs AI)"
	solo_btn.pressed.connect(func() -> void: _start_game(true))
	_vbox.add_child(solo_btn)

	var host_btn := Button.new()
	host_btn.text = "Host game (LAN)"
	host_btn.pressed.connect(_host)
	_vbox.add_child(host_btn)

	var hbox := HBoxContainer.new()
	_vbox.add_child(hbox)
	_ip_edit = LineEdit.new()
	_ip_edit.placeholder_text = "192.168.1.x"
	_ip_edit.text = "127.0.0.1"
	_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(_ip_edit)
	var join_btn := Button.new()
	join_btn.text = "Join"
	join_btn.pressed.connect(_join)
	hbox.add_child(join_btn)

	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vbox.add_child(_status)
	_add_back()

func _set_status(text: String) -> void:
	if _status != null and is_instance_valid(_status):
		_status.text = text

# ---------- networking / launch ----------

func _host() -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS)
	if err != OK:
		_set_status("Failed to host: %d" % err)
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	_set_status("Hosting on port %d..." % PORT)
	_open_lobby(true)

func _join() -> void:
	var ip := _ip_edit.text if _ip_edit != null else "127.0.0.1"
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)
	if err != OK:
		_set_status("Failed to join: %d" % err)
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(func() -> void:
			_open_lobby(false)
			rpc_lobby_hello.rpc_id(1, _player_name, _hero_kit))
	multiplayer.connection_failed.connect(func() -> void: _set_status("Connection failed"))
	_set_status("Connecting to %s..." % ip)

func _on_peer_connected(id: int) -> void:
	_peer_kits[id] = "?"
	_set_status("Peer %d connected" % id)
	_refresh_lobby()

func _on_peer_disconnected(id: int) -> void:
	# Arena-side AI takeover + side reclaim already handle an in-match drop;
	# the lobby just marks them disconnected so a rejoin re-hellos cleanly.
	_peer_kits.erase(id)
	_set_status("Peer %d disconnected" % id)
	_refresh_lobby()

@rpc("any_peer", "reliable")
func rpc_lobby_hello(name: String, kit: String) -> void:
	if not multiplayer.is_server():
		return
	var me: int = multiplayer.get_remote_sender_id()
	_peer_kits[me] = name + " [" + kit + "]"
	_refresh_lobby()

@rpc("authority", "reliable")
func rpc_lobby_start(cfg: Dictionary) -> void:
	_mode = str(cfg.get("mode", _mode))
	_map = str(cfg.get("map", _map))
	_ai_difficulty = str(cfg.get("diff", _ai_difficulty))
	_close_lobby()
	_start_game(false)

func _lobby_start() -> void:
	var cfg := {"mode": _mode, "map": _map, "diff": _ai_difficulty}
	rpc_lobby_start.rpc(cfg)
	_close_lobby()
	_start_game(false)

func _open_lobby(host: bool) -> void:
	_is_host = host
	_in_lobby = true
	if _menu != null:
		_menu.visible = false
	if _lobby == null or not is_instance_valid(_lobby):
		_lobby = CanvasLayer.new()
		_lobby.layer = 30
		add_child(_lobby)
		var root := Control.new()
		root.set_anchors_preset(Control.PRESET_FULL_RECT)
		_lobby.add_child(root)
		var panel := PanelContainer.new()
		root.add_child(panel)
		var vbox := VBoxContainer.new()
		panel.add_child(vbox)
		var title := Label.new()
		title.text = "LOBBY"
		title.add_theme_font_size_override("font_size", 22)
		vbox.add_child(title)
		_roster_label = Label.new()
		_roster_label.add_theme_font_size_override("font_size", 15)
		vbox.add_child(_roster_label)
		var info := Label.new()
		info.text = "Mode/map/difficulty are host-controlled; kits: each player picks."
		info.add_theme_font_size_override("font_size", 12)
		vbox.add_child(info)
		if host:
			var start := Button.new()
			start.text = "Start match"
			start.pressed.connect(_lobby_start)
			vbox.add_child(start)
	_refresh_lobby()

func _close_lobby() -> void:
	_in_lobby = false
	if _lobby != null and is_instance_valid(_lobby):
		_lobby.queue_free()
		_lobby = null
	if _menu != null:
		_menu.visible = false

func _refresh_lobby() -> void:
	if _roster_label == null or not is_instance_valid(_roster_label):
		return
	var txt := "Host: %s [%s]  (side 0)\n" % [_player_name, _hero_kit]
	for id in _peer_kits:
		txt += "Peer %d: %s\n" % [id, _peer_kits[id]]
	if not _is_host:
		txt += "Waiting for host to start..."
	_roster_label.text = txt

func _start_game(solo := false) -> void:
	Sound.play("click")
	if _menu != null:
		_menu.queue_free()
		_menu = null
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.player_name = _player_name
	arena.solo = solo
	arena.game_mode = _mode
	arena.map_id = _map
	arena.hero_choice = _hero_kit
	arena.ai_difficulty = _ai_difficulty
	_arena = arena
	_last_solo = solo
	add_child(arena)

# Rematch from the end screen: same mode/map/hero/difficulty, fresh match.
func _rematch() -> void:
	Sound.play("click")
	if _arena != null and is_instance_valid(_arena):
		_arena.queue_free()
		_arena = null
	_start_game(_last_solo)