extends Node
## Headless test: the atmospheric opening screen — structure, fade-in,
## advance -> fade-out -> finished signal, one-shot gating, and input
## handling (early inputs ignored; keys/clicks advance once open).
## NOTE: headless Godot does not pump synthetic input, so the input test
## drives opening._unhandled_input() directly (project convention).

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("OPENING TEST FAIL: ", msg)

func _ready() -> void:
	var OpeningScreen = load("res://scripts/opening_screen.gd")
	if OpeningScreen.has_played():
		_fail("opening should not have played yet in a fresh process")

	# --- Instance 1: full reveal + advance flow.
	var o: Control = OpeningScreen.new()
	add_child(o)
	await get_tree().process_frame
	if o._title == null or o._title.text != "TRIALGROUND":
		_fail("title label missing or wrong text")
	if o._tag == null or o._tag.text == "":
		_fail("tagline label missing")
	if o._hint == null or o._hint.text == "":
		_fail("hint label missing")
	if o._backdrop == null:
		_fail("backdrop missing")
	if o._veil == null:
		_fail("fade veil missing")

	# Fade-in window is [0.25, 1.5] s — by 1.7 s the veil must be gone.
	await get_tree().create_timer(1.7).timeout
	var veil_a: float = o._veil.color.a
	if veil_a > 0.08:
		_fail("fade-in did not complete, veil alpha %f" % veil_a)

	var fired: Array = []
	o.finished.connect(func() -> void: fired.append(1))
	o.advance()
	await get_tree().create_timer(1.2).timeout
	if fired.is_empty():
		_fail("finished signal not emitted after advance")
	if not OpeningScreen.has_played():
		_fail("played flag not set after finish")
	if is_instance_valid(o):
		_fail("opening should free itself after finishing")

	# --- Instance 2: mouse click advances (GUI-phase path — the reported bug:
	# a STOP-rooted overlay consumes clicks before _unhandled_input).
	var o2: Control = OpeningScreen.new()
	add_child(o2)
	await get_tree().process_frame
	var ev2 := InputEventMouseButton.new()
	ev2.button_index = MOUSE_BUTTON_LEFT
	ev2.pressed = true
	var evw := InputEventMouseButton.new()
	evw.button_index = MOUSE_BUTTON_WHEEL_UP
	evw.pressed = true
	o2._gui_input(evw)
	if o2._fading:
		_fail("wheel scroll should not advance the opening")
	o2._gui_input(ev2)  # t < INPUT_OPEN -> must be ignored
	if o2._fading:
		_fail("early mouse click should not advance the opening")
	o2._t = 1.2
	o2._gui_input(ev2)  # inside the window -> must advance
	if not o2._fading:
		_fail("mouse click inside the window should advance the opening")
	o2.queue_free()

	# --- Instance 3: key path still advances via _unhandled_input.
	var o3: Control = OpeningScreen.new()
	add_child(o3)
	await get_tree().process_frame
	var ev := InputEventKey.new()
	ev.keycode = KEY_ENTER
	ev.pressed = true
	o3._unhandled_input(ev)  # t < INPUT_OPEN -> must be ignored
	if o3._fading:
		_fail("early input should not advance the opening")
	o3._t = 1.2
	o3._unhandled_input(ev)  # now inside the window -> must advance
	if not o3._fading:
		_fail("key input inside the window should advance")
	var ev3 := InputEventMouseButton.new()
	ev3.button_index = MOUSE_BUTTON_LEFT
	ev3.pressed = true
	o3._unhandled_input(ev3)  # already fading -> no-op, no crash
	o3.queue_free()

	print("OPENING TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)