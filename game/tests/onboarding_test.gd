extends Node
## Headless test: first-run onboarding card — forced build shows the panel,
## dismissing persists per mode, and a seen mode never re-shows it.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("ONBOARDING TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "classic"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	# Headless _ready must NOT auto-show (gate/smoke never see it).
	if arena._onb != null:
		_fail("onboarding must not auto-show in headless")

	# Force it: panel appears.
	arena._maybe_onboarding(true)
	if arena._onb == null:
		_fail("forced onboarding did not build")
		arena.queue_free()
		await get_tree().process_frame
		print("ONBOARDING TEST ", "PASS" if _ok else "FAIL")
		get_tree().quit(0 if _ok else 1)
		return

	# Dismiss persists.
	arena._onb_dismiss()
	await get_tree().process_frame
	if arena._onb != null:
		_fail("onboarding should be freed on dismiss")
	if not arena._onb_seen("classic"):
		_fail("dismiss should persist seen flag")

	# A seen mode never re-shows, even when forced.
	arena._maybe_onboarding(true)
	if arena._onb != null:
		_fail("seen mode re-showed onboarding")

	arena.queue_free()
	await get_tree().process_frame
	print("ONBOARDING TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)