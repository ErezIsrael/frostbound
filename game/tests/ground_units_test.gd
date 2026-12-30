extends Node
## Headless test: chunk 4 ground-the-units — visual body scale 1.2x,
## strengthened blob shadow (opacity + footprint).

const Visuals := preload("res://scripts/visuals.gd")

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("GROUND_UNITS TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	var checked := 0
	for u in arena.units.values():
		var body: Node3D = u._body
		if body == null:
			continue
		checked += 1
		if u._body3d:
			# 3D bodies keep the normalize_model3d scale: world height must
			# equal the type's h3d (unit.gd), not the 1.2x sprite scale.
			var h3d: float = {"worker": 1.75, "soldier": 1.95,
					"creep": 1.5, "hero": 2.4}.get(u.unit_type, 2.4)
			# _model_aabb measures in root-LOCAL space (excludes the root's
			# own scale), so fold the body scale in for the world height.
			var wh: float = Visuals._model_aabb(body).size.y * body.scale.y
			if absf(wh - h3d) > 0.12:
				_fail("3D body height %s != %s for %s" % [wh, h3d, u.unit_type])
		elif absf(body.scale.x - 1.2) > 0.02:
			_fail("body scale not ~1.2: %s" % str(body.scale))
		var sh: MeshInstance3D = u._shadow
		if sh == null:
			_fail("unit without blob shadow")
			continue
		if absf(sh.scale.x - 1.38) > 0.01 or absf(sh.scale.z - 1.05) > 0.01:
			_fail("shadow footprint not widened: %s" % str(sh.scale))
		var mat: StandardMaterial3D = sh.material_override
		if mat == null or mat.albedo_color.a < 0.4:
			_fail("shadow not strengthened")
	if checked < 5:
		_fail("too few units checked (%d)" % checked)

	print("GROUND_UNITS TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)