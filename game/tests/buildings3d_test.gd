extends Node
## Headless test: every building kind resolves a 3D model from art/models3d/
## and town halls actually mount it (catches missing imports / renamed keys).
func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "classic"
	arena.map_id = "frosthaven"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame
	var ok := true
	var V := load("res://scripts/visuals.gd")
	for kind in ["townhall", "farm", "barracks", "tower", "blacksmith", "altar"]:
		if V.building_model3d(kind) == null:
			ok = false
			print("PROBE missing model for ", kind)
	var checked := 0
	for bid in arena.buildings:
		var b: Node3D = arena.buildings[bid]
		var has3d := false
		for c in b.get_children():
			if c is Sprite3D:
				continue
			if c.get_child_count() > 0:
				for gc in c.get_children():
					if gc is MeshInstance3D:
						has3d = true
		if b.kind == "townhall":
			checked += 1
			if not has3d:
				ok = false
				print("PROBE townhall has no 3D model child")
	print("BUILDINGS3D TEST ", "PASS" if ok else "FAIL", " (townhalls checked: ", checked, ")")
	get_tree().quit(0 if ok else 1)
