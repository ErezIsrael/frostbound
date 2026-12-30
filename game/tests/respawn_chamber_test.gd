extends Node
## Headless test: the hero respawn chamber (reconstitution vat). A chamber
## materialises when the hero dies (host/solo) at the respawn point and
## dissolves as the hero re-forms — locks the lifecycle so a stray vat can
## never linger over a base.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("RESPAWN CHAMBER TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	var hero: Node3D = null
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0 and u.unit_type == "hero":
			hero = u
	if hero == null:
		_fail("no hero in hero arena")
		return

	# Death schedules a respawn AND materialises the reconstitution chamber.
	hero.take_damage(999999.0, "magic", 1)
	if not arena._hero_respawns.has(0):
		_fail("hero death should schedule a respawn")
	if not arena._respawn_chambers.has(0):
		_fail("hero death should spawn a reconstitution chamber")
	else:
		var chamber: Node3D = arena._respawn_chambers[0]
		if chamber == null or not is_instance_valid(chamber):
			_fail("chamber node invalid")
		else:
			# The vat sits at the respawn point (base fountain, stepped clear).
			var rp: Vector3 = arena._respawn_point(0)
			if Vector2(chamber.global_position.x - rp.x,
					chamber.global_position.z - rp.z).length() > 1.0:
				_fail("chamber not at the respawn point")

	# Re-forming the hero dissolves the chamber.
	arena._hero_respawns[0] = 0.1
	arena._tick_hero_respawns(0.2)
	var reborn := false
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0 and u.unit_type == "hero":
			reborn = true
	if not reborn:
		_fail("hero should re-form after the chamber gestation")
	if arena._respawn_chambers.has(0):
		_fail("chamber should dissolve when the hero re-forms")

	if _ok:
		print("RESPAWN CHAMBER TEST PASS")
	get_tree().quit(0 if _ok else 1)