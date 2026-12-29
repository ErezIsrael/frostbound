extends Node3D
## One-off diagnostic: dump what the real scene tree actually contains.

var _t := 0.0

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	add_child(arena)

func _physics_process(delta: float) -> void:
	_t += delta
	if _t < 1.0:
		return
	# terrain mesh stats
	var mi: MeshInstance3D = null
	for c in get_child(0).get_children():
		if c is MeshInstance3D and c.mesh is ArrayMesh:
			mi = c
	if mi == null:
		print("DBG: no terrain mesh found")
	else:
		var n := mi.mesh.get_surface_count()
		print("DBG: terrain surfaces=", n)
	# units
	var arena_node: Node3D = get_child(0)
	var counts := {"sprite": 0, "capsule": 0, "model3d": 0}
	var hero_info := ""
	for id in arena_node.units:
		var u: Node3D = arena_node.units[id]
		if u.unit_type == "hero" and not hero_info.is_empty():
			continue
		if u._body3d:
			counts["model3d"] += 1
			hero_info = "hero: body3d children=%d anim=%s" % [
				u._body.get_child_count(), str(u._anim_player != null)]
		elif u._body is Sprite3D:
			counts["sprite"] += 1
			if u.unit_type == "soldier":
				hero_info += " soldier tex=%s hframes=%d ps=%.4f" % [
					str((u._body as Sprite3D).texture != null),
					(u._body as Sprite3D).hframes, (u._body as Sprite3D).pixel_size]
		else:
			counts["capsule"] += 1
			hero_info += " %s=CAPSULE" % u.unit_type
	print("DBG: bodies=", str(counts), " ", hero_info)
	# buildings
	var bcounts := {"sprite": 0, "model3d": 0, "mesh": 0}
	for id in arena_node.buildings:
		var b: Node3D = arena_node.buildings[id]
		if b.get_child_count() > 0 and b.get_child(0) is Sprite3D:
			bcounts["sprite"] += 1
		elif b.get_child_count() > 0 and b.get_child(0) is MeshInstance3D:
			bcounts["model3d"] += 1
		else:
			bcounts["mesh"] += 1
	print("DBG: buildings=", str(bcounts))
	get_tree().quit()
