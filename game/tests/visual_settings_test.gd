extends Node
## Headless test: F11 visuals menu — open/close, slider plumbing, snow
## toggle, persistence to user://, and reset-to-map-defaults.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("VISUALS TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	# F11 opens the menu (driven directly: headless pumps no input).
	var ev := InputEventKey.new()
	ev.keycode = KEY_F11
	ev.pressed = true
	arena._unhandled_input(ev)
	if not arena._vis_open or not arena._vis_menu.visible:
		_fail("F11 should open the visuals menu")
	arena._unhandled_input(ev)
	if arena._vis_open:
		_fail("F11 should close the visuals menu")
	arena._unhandled_input(ev)

	# Sliders plumb through to the lights.
	arena._set_vis("sun", 2.5)
	if not is_equal_approx(arena._sun.light_energy, 2.5):
		_fail("sun slider should drive sun light_energy")
	arena._set_vis("ambient", 0.9)
	if not is_equal_approx(arena._env.ambient_light_energy, 0.9):
		_fail("ambient slider should drive env ambient")
	arena._set_vis("fill", 0.7)
	if not is_equal_approx(arena._fill.light_energy, 0.7):
		_fail("fill slider should drive fill light")

	# Snow toggle + density.
	arena._set_vis("snow_on", false)
	if arena._snow.emitting:
		_fail("snow off should stop emitting")
	arena._set_vis("snow_amount", 100.0)
	if arena._snow.amount != 100:
		_fail("snow density slider should set particle amount")

	# Persistence: the cfg file exists and reloads.
	var path := ProjectSettings.globalize_path(arena.VIS_CFG)
	if not FileAccess.file_exists(path):
		_fail("visuals config should be saved to user://")
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		_fail("saved visuals config should load")
	elif float(cf.get_value(arena._vis_section(), "sun", 0.0)) != 2.5:
		_fail("saved sun value wrong: %s" % cf.get_value(arena._vis_section(), "sun", null))

	# Reset returns to the map theme defaults (summer: sun 1.5, snow OFF).
	arena._reset_vis()
	if not is_equal_approx(arena._sun.light_energy, 1.5) or arena._snow.emitting != false:
		_fail("reset should restore map defaults (sun 1.5, snow off in summer)")

	# Don't leave test values in the player's persisted config.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(arena.VIS_CFG))

	print("VISUALS TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)