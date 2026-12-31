extends Node
## Headless test: the wild-site point of interest (secondary gold mine +
## powerful guardians + proximity-chirping bird) and the removal of the
## global summer chirp bed.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("WILD TEST FAIL: ", msg)

func _ready() -> void:
	var GC = load("res://scripts/game_config.gd")
	for map_id in GC.MAPS:
		var wp: Vector3 = GC.MAPS[map_id].get("wild_pos", Vector3.ZERO)
		if wp == Vector3.ZERO:
			_fail("map %s missing wild_pos" % map_id)

	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "classic"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().create_timer(1.5).timeout
	var wp: Vector3 = arena._map_data().get("wild_pos", Vector3.ZERO)
	# Secondary mine at the wild position (horizontal — the mine sits on the
	# terrain at wild_pos x/z, so 3D distance includes the ground height).
	var mine_found := false
	for id in arena.resources:
		var r: Node3D = arena.resources[id]
		if Vector2(r.global_position.x - wp.x,
				r.global_position.z - wp.z).length() < 2.0:
			mine_found = true
	if not mine_found:
		_fail("no gold mine at the wild position")
	# Three powerful guardians (neutral side, near the wild site).
	var guards := 0
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == -2 and Vector2(u.global_position.x - wp.x,
				u.global_position.z - wp.z).length() < 8.0:
			guards += 1
	if guards != 3:
		_fail("expected 3 guardians near the wild site, got %d" % guards)
	# Bird exists locally and chirps only near it.
	if arena._bird == null:
		_fail("bird should exist at the wild site")
	else:
		arena._bird_chirp_timer = 0.0
		if not arena._bird_should_chirp(wp + Vector3(0, 10, 0), 0.1):
			_fail("bird should chirp when the camera is near")
		arena._bird_chirp_timer = 0.0
		if arena._bird_should_chirp(wp + Vector3(80, 10, 0), 0.1):
			_fail("bird must stay silent far away")
	# The chirp synth stays (the bird uses it); the global scheduler is gone.
	var snd: Node = get_node("/root/Sound")
	if not snd.has_method("_chirp"):
		_fail("chirp synth should remain (the bird uses it)")
	if snd.get("_chirp_timer") != null:
		_fail("global chirp scheduler should be gone")

	print("WILD TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)