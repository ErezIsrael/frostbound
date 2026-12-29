extends Node
## Headless test: R1 per-zone palettes — quadrant biome tinting over the
## ground vertex colours + per-quadrant tree/deco tints.

const Terrain := preload("res://scripts/terrain.gd")

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("ZONE PALETTE TEST FAIL: ", msg)

func _cdist(a: Color, b: Color) -> float:
	return sqrt(pow(a.r - b.r, 2) + pow(a.g - b.g, 2) + pow(a.b - b.b, 2))

func _ready() -> void:
	# --- 1) zone_tint: four distinct corners, blended centre, smooth ---
	var nw := Terrain.zone_tint(-60, -60)
	var ne := Terrain.zone_tint(60, -60)
	var sw := Terrain.zone_tint(-60, 60)
	var se := Terrain.zone_tint(60, 60)
	if _cdist(nw, ne) < 0.05 or _cdist(nw, sw) < 0.05 or _cdist(nw, se) < 0.05:
		_fail("corner zone tints should differ (nw-ne %.3f nw-sw %.3f nw-se %.3f)"
				% [_cdist(nw, ne), _cdist(nw, sw), _cdist(nw, se)])
	var ctr := Terrain.zone_tint(0, 0)
	if _cdist(ctr, nw) < 0.02 and _cdist(ctr, ne) < 0.02:
		_fail("centre should be a neutral blend of the four zones")
	var prev := Terrain.zone_tint(-60, 0)
	var max_jump := 0.0
	for i in range(1, 25):
		var cur := Terrain.zone_tint(-60.0 + i * 5.0, 0)
		max_jump = maxf(max_jump, _cdist(cur, prev))
		prev = cur
	if max_jump > 0.06:
		_fail("zone tint should blend smoothly, no seams (max jump %.3f)" % max_jump)

	# --- 2) Ground vertex colours carry the zone bias (NW vs SE differ) ---
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame
	var gm := arena.get_node_or_null("ground_mesh")
	if gm == null:
		_fail("ground_mesh missing")
	else:
		var arr: Array = (gm.mesh as ArrayMesh).surface_get_arrays(0)
		var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nw_acc := Color(0, 0, 0, 0)
		var nw_n := 0
		var se_acc := Color(0, 0, 0, 0)
		var se_n := 0
		for i in verts.size():
			var v: Vector3 = verts[i]
			if v.x < 0 and v.z < 0:
				nw_acc += cols[i]
				nw_n += 1
			elif v.x > 0 and v.z > 0:
				se_acc += cols[i]
				se_n += 1
		if nw_n == 0 or se_n == 0:
			_fail("no quadrant vertices sampled (%d/%d)" % [nw_n, se_n])
		else:
			var nw_mean := Color(nw_acc.r / nw_n, nw_acc.g / nw_n, nw_acc.b / nw_n, 1.0)
			var se_mean := Color(se_acc.r / se_n, se_acc.g / se_n, se_acc.b / se_n, 1.0)
			if _cdist(nw_mean, se_mean) < 0.01:
				_fail("ground vertex colours should differ NW vs SE (%.4f)"
						% _cdist(nw_mean, se_mean))

	# --- 3) Trees carry per-quadrant tints (not all identical) ---
	var tints := {}
	for c in arena.get_children():
		var s: Script = c.get_script()
		if s != null and s.resource_path == "res://scripts/tree.gd":
			var pos: Vector3 = (c as Node3D).position
			var key := "NW" if (pos.x < 0 and pos.z < 0) else (
					"NE" if (pos.x >= 0 and pos.z < 0) else (
					"SW" if pos.x < 0 else "SE"))
			tints[key] = (c as Node3D).theme_tint
	if tints.size() < 2:
		_fail("expected trees in multiple quadrants, got %s" % str(tints.keys()))
	else:
		var keys: Array = tints.keys()
		var any_diff := false
		for i in keys.size():
			for j in range(i + 1, keys.size()):
				if _cdist(tints[keys[i]], tints[keys[j]]) > 0.01:
					any_diff = true
		if not any_diff:
			_fail("tree tints should vary per quadrant")

	print("ZONE PALETTE TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)
