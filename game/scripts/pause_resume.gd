extends Node
## WHEN_PAUSED helper inside the arena's pause overlay: the arena itself
## stops receiving input while the tree is paused, so this node catches
## ESC and resumes the game. Only acts while the arena is actually paused.

var arena: Node3D

func _unhandled_input(event: InputEvent) -> void:
	if arena == null or not arena._paused:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		arena.toggle_pause()