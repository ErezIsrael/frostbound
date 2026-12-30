extends Node
## Headless test: rematch flow — main.gd spawns a fresh arena with the same
## settings and frees the old one; the end screen carries a Rematch button
## (visible for solo/host, hidden for clients).

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("REMATCH TEST FAIL: ", msg)

func _buttons_under(node: Node) -> Array:
	var out: Array = []
	if node is Button:
		out.append(node)
	for c in node.get_children():
		out.append_array(_buttons_under(c))
	return out

func _ready() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame

	main._start_game(true)
	await get_tree().process_frame
	var a1: Node3D = main._arena
	if a1 == null:
		_fail("_start_game should track the arena")
		print("REMATCH TEST ", "PASS" if _ok else "FAIL")
		get_tree().quit(0 if _ok else 1)
		return

	# End screen carries a visible Rematch button for solo.
	a1._end_game(true)
	await get_tree().process_frame
	var btns := _buttons_under(a1._end_overlay)
	var rematch_found := false
	for b in btns:
		if b.text.begins_with("Rematch"):
			rematch_found = true
			if not b.visible:
				_fail("solo Rematch button should be visible")
	if not rematch_found:
		_fail("end screen has no Rematch button")

	# Rematch: fresh arena, old one freed, settings preserved.
	main._ai_difficulty = "hard"
	main._rematch()
	await get_tree().process_frame
	await get_tree().process_frame
	var a2: Node3D = main._arena
	if a2 == null or a2 == a1:
		_fail("rematch should spawn a fresh arena")
	else:
		if a2.ai_difficulty != "hard":
			_fail("rematch should keep the difficulty setting")
		if is_instance_valid(a1):
			_fail("old arena should be freed")

	print("REMATCH TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)