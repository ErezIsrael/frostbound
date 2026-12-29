extends Node
## Headless test: motion layer — sprite-sheet walk/idle playback while units
## move and rest, team rings on every unit, and foliage sway. (Units are 3D
## by default since the 12-28 target-GPU verification; this framework test
## forces Visuals.sprites_only so it keeps exercising the sheet path.)

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("MOTION TEST FAIL: ", msg)

func _ready() -> void:
	# Sheet playback is tested on sprite bodies; units ship 3D by default.
	load("res://scripts/visuals.gd").sprites_only = true
	# Classic arena: trees + soldiers.
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "classic"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	var sol: Node3D = null
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0 and u.unit_type == "soldier":
			sol = u
			break
	if sol == null:
		_fail("no side-0 soldier")
	else:
		# Team ring present and side-colored.
		if sol._team_ring == null:
			_fail("unit should carry a team ring")
		else:
			var mat := sol._team_ring.material_override as StandardMaterial3D
			if mat == null or absf(mat.albedo_color.a - 0.85) > 0.01:
				_fail("team ring alpha wrong")
			elif mat.albedo_color.r < 0.1 or mat.albedo_color.b < 0.5:
				_fail("team ring should be side-0 blue")
		# Sprite-path motion: walk-sheet frames advance while moving.
		sol.set_move_target(arena._base_pos(0) + Vector3(0, 0, 40))
		var f0: int = (sol._body as Sprite3D).frame
		var advanced := false
		for i in 8:
			await get_tree().create_timer(0.05).timeout
			if (sol._body as Sprite3D).frame != f0:
				advanced = true
				break
		if not advanced:
			_fail("walking sprite should advance sheet frames")
		# Stopping switches the body to the idle sheet.
		sol.set_move_target(sol.global_position)
		await get_tree().create_timer(0.6).timeout
		var tex_idle: String = (sol._body as Sprite3D).texture.resource_path
		if "idle" not in tex_idle:
			_fail("stopping should switch to the idle sheet (%s)" % tex_idle)

	# Foliage sway: a scattered tree's roll changes over time.
	var tree: Node3D = null
	for id in arena.resources:
		var r: Node3D = arena.resources[id]
		var s = r.get_script()
		if s != null and s.resource_path == "res://scripts/tree.gd":
			tree = r
			break
	if tree == null:
		_fail("no tree in resources")
	else:
		# Sample across ~1 s of real time (headless frames are ms apart).
		var lo := 1e9
		var hi := -1e9
		for i in 20:
			await get_tree().create_timer(0.05).timeout
			lo = minf(lo, tree.rotation.z)
			hi = maxf(hi, tree.rotation.z)
		if hi - lo < 0.0005:
			_fail("tree should sway (rotation.z static: %.5f..%.5f)" % [lo, hi])

	print("MOTION TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)