extends Node
## Headless test: every R3 ornament resolves a 3D model from art/models3d/
## and the arena places them with valid ground/lane clearance and sane
## render size (catches missing imports, renamed keys, ~200x-scale traps).
const Terrain := preload("res://scripts/terrain.gd")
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
	for key in V.ORNAMENT_3D_KEYS:
		if V.ornament_model3d(key) == null:
			ok = false
			print("PROBE missing ornament model for ", key)
	var root := arena.find_child("ornaments", true, false)
	if root == null:
		ok = false
		print("PROBE arena has no ornaments root")
		print("ORNAMENTS3D TEST FAIL")
		get_tree().quit(1)
		return
	var segs: Array = arena._all_lane_candidates()
	var placed := 0
	for holder in root.get_children():
		placed += 1
		var p: Vector3 = holder.global_position
		if p.length() > 88.0:
			ok = false
			print("PROBE ornament out of bounds: ", holder.name, " ", p)
		var gh: float = arena.terrain_height(Vector3(p.x, 0, p.z))
		if absf(p.y - gh) > 0.01:
			ok = false
			print("PROBE ornament off ground: ", holder.name)
		for seg in segs:
			if Terrain.dist_to_seg(Vector2(p.x, p.z), seg[0], seg[1]) < 4.5:
				ok = false
				print("PROBE ornament on a lane: ", holder.name)
		# Render-size sanity: world-space mesh height within 0.5..10 m
		# (the rigged-GLB 200x trap showed up as a screen-filling giant).
		var max_h := 0.0
		for mi in _meshes(holder):
			var la: AABB = mi.get_aabb()
			var gt: Transform3D = holder.global_transform.affine_inverse() * mi.global_transform
			var lo := gt * la.position
			var hi := gt * la.end
			max_h = maxf(max_h, absf(hi.y - lo.y))
		if max_h < 0.5 or max_h > 10.0:
			ok = false
			print("PROBE ornament size off: ", holder.name, " h=", max_h)
	if placed < 4:
		ok = false
		print("PROBE too few ornaments placed: ", placed)
	print("ORNAMENTS3D TEST ", "PASS" if ok else "FAIL",
			" (placed: ", placed, ")")
	get_tree().quit(0 if ok else 1)

func _meshes(node: Node) -> Array:
	var out: Array = []
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		out.append_array(_meshes(c))
	return out