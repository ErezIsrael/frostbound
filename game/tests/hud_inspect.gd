extends Node
## Headless inspection: build the solo arena + HUD, then dump every Control's
## visibility/size/position/text to find why the HUD is invisible.

func _ready() -> void:
	var arena = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var vp := get_viewport().get_visible_rect()
	print("viewport size: ", vp.size)
	_dump(arena, 0)
	get_tree().quit(0)

func _dump(node: Node, depth: int) -> void:
	var pad := "  ".repeat(depth)
	var info := "%s%s (%s)" % [pad, node.name, node.get_class()]
	if node is Control:
		var c := node as Control
		info += " visible=%s pos=%s size=%s anchors=%s/%s/%s/%s offsets=%s/%s/%s/%s" % [
			c.visible, c.position, c.size,
			c.anchor_left, c.anchor_top, c.anchor_right, c.anchor_bottom,
			c.offset_left, c.offset_top, c.offset_right, c.offset_bottom]
		if c is Label:
			info += " text='%s'" % c.text
		if c is Button:
			info += " text='%s' disabled=%s" % [c.text, c.disabled]
	print(info)
	for child in node.get_children():
		_dump(child, depth + 1)