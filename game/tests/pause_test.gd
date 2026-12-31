extends Node
## Headless test: pause menu (solo) — toggle, ESC flow (open when idle,
## resume when paused, clear-selection first when selected) and the LAN
## no-op guard.
## NOTE: headless Godot does not pump synthetic OS input events, so the ESC
## tests drive arena._unhandled_input() directly (the dispatch plumbing is
## Godot's; the logic under test is ours).

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("PAUSE TEST FAIL: ", msg)

func _esc_event() -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	return ev

func _esc(arena: Node3D) -> void:
	arena._unhandled_input(_esc_event())

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	# 1) Programmatic toggle.
	arena.toggle_pause()
	if not get_tree().paused:
		_fail("toggle_pause should pause the tree")
	if not arena._pause_overlay.visible:
		_fail("pause overlay should be visible while paused")
	arena.toggle_pause()
	if get_tree().paused:
		_fail("toggle_pause should resume")

	# 2) ESC with nothing selected opens the pause menu (solo).
	_esc(arena)
	if not arena._paused:
		_fail("ESC with nothing selected should open the pause menu")

	# 3) ESC while paused resumes — delivered via the overlay's WHEN_PAUSED
	# helper (the arena itself stops receiving input while paused).
	arena._pause_esc._unhandled_input(_esc_event())
	if arena._paused or get_tree().paused:
		_fail("ESC while paused should resume")

	# 4) ESC with a selection clears the selection instead of pausing.
	var ids: Array[int] = [1]
	arena._set_selection(ids)
	_esc(arena)
	if arena._paused:
		_fail("ESC with a selection should clear selection, not pause")
	if not arena.selected.is_empty():
		_fail("ESC with a selection should clear it")

	# 5) LAN guard: toggle_pause is a no-op when not solo.
	arena.solo = false
	arena.toggle_pause()
	if get_tree().paused:
		_fail("toggle_pause must not pause in LAN mode")
	arena.solo = true

	print("PAUSE TEST ", "PASS" if _ok else "FAIL")
	get_tree().paused = false
	get_tree().quit(0 if _ok else 1)