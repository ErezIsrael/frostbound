extends Node
## Headless test: R5 zone-aware atmosphere — the ambient particle field is
## tinted toward the biome colour of the quadrant it drifts through.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("AMBIENT ZONE TEST FAIL: ", msg)

func _cdist(a: Color, b: Color) -> float:
	return sqrt(pow(a.r - b.r, 2) + pow(a.g - b.g, 2) + pow(a.b - b.b, 2))

func _ready() -> void:
	# --- 1) Pure zone tint: four distinct corners, blended centre ---
	var nw := Fx.zone_ambient_tint(-60, -60, true)
	var ne := Fx.zone_ambient_tint(60, -60, true)
	var sw := Fx.zone_ambient_tint(-60, 60, true)
	var se := Fx.zone_ambient_tint(60, 60, true)
	if _cdist(nw, ne) < 0.05 or _cdist(nw, sw) < 0.05 or _cdist(nw, se) < 0.05:
		_fail("corner ambient tints should differ (nw-ne %.3f nw-sw %.3f nw-se %.3f)"
				% [_cdist(nw, ne), _cdist(nw, sw), _cdist(nw, se)])
	var ctr := Fx.zone_ambient_tint(0, 0, true)
	if _cdist(ctr, nw) < 0.02 and _cdist(ctr, ne) < 0.02 \
			and _cdist(ctr, sw) < 0.02 and _cdist(ctr, se) < 0.02:
		_fail("centre tint should be a blend of the four zones")

	# --- 2) Arena: each particle tinted toward its position's biome colour ---
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var amb: Dictionary = Fx._ambient
	var parts: Array = amb.get("parts", [])
	var root: Node3D = amb.get("root", null)
	var summer: bool = amb.get("summer", false)
	if parts.is_empty() or root == null:
		_fail("ambient particles missing (parts=%d)" % parts.size())
	else:
		var checked := 0
		var bad := 0
		for part in parts:
			var n: Node3D = part["n"]
			if not is_instance_valid(n):
				continue
			var world := root.global_position + n.position
			var tint := Fx.zone_ambient_tint(world.x, world.z, summer)
			var b: Color = part["base"]
			var expected := Color(lerpf(b.r, tint.r, 0.55), lerpf(b.g, tint.g, 0.55),
					lerpf(b.b, tint.b, 0.55), b.a)
			var mat := (n as MeshInstance3D).material_override as StandardMaterial3D
			if mat == null:
				bad += 1
				continue
			# colour is set from the pre-drift position; one frame of drift is
			# far below the tolerance.
			if absf(mat.albedo_color.r - expected.r) > 0.05 \
					or absf(mat.albedo_color.g - expected.g) > 0.05 \
					or absf(mat.albedo_color.b - expected.b) > 0.05:
				bad += 1
			checked += 1
		if bad > 0:
			_fail("%d particles not tinted to their zone colour" % bad)
		if checked < 10:
			_fail("too few particles checked (%d)" % checked)
	print("AMBIENT ZONE TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)
