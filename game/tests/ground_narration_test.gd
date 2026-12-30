extends Node
## Headless test: chunk 1 ground narration — roadside flower clusters, dirt
## edge-wear ribbons, and hue-varied ground patch tints (adjacent patches
## must differ in hue, not just brightness). Scorch decals were REMOVED
## 12-29 (user: stray brown squares) — this test now locks their absence.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("GROUND_NARRATION TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	# --- flowers hug the road edges -----------------------------------------
	var decals := arena.get_node_or_null("ground_decals")
	if decals == null:
		_fail("missing ground_decals node")
	var dkc: Array = decals.get_children() if decals != null else []
	var flowers := 0
	for c in dkc:
		var s: Script = c.get_script()
		if s != null and s.resource_path == "res://scripts/deco.gd" \
				and (c as Node3D).deco_key == "flowers":
			flowers += 1
	if flowers < 14:
		_fail("expected >=14 flower clusters, got %d" % flowers)
	# Flowers stay off the road surface and clear of the hedges (5.5 m).
	var segs: Array = arena._lane_segments()
	for c in dkc:
		var s: Script = c.get_script()
		if s == null or s.resource_path != "res://scripts/deco.gd":
			continue
		if (c as Node3D).deco_key != "flowers":
			continue
		var pos: Vector3 = (c as Node3D).global_position
		var pv := Vector2(pos.x, pos.z)
		var dmin := 1e9
		for seg in segs:
			dmin = minf(dmin, Terrain_dist(pv, seg))
		if dmin < 3.4 or dmin > 5.3:
			_fail("flower at %.2f m from nearest road centerline (band 3.5-5.2)" % dmin)

	# --- scorch decals REMOVED (12-29 user playtest: stray brown squares) ---
	var scorch := 0
	for c in dkc:
		if c.name.begins_with("scorch_decal"):
			scorch += 1
	if scorch != 0:
		_fail("scorch decals should be removed, got %d" % scorch)

	# --- edge-wear ribbons: 2 per lane segment, own root ---------------------
	var wear := arena.get_node_or_null("ground_wear")
	if wear == null:
		_fail("missing ground_wear node")
	else:
		var ribbons := 0
		for wc in wear.get_children():
			if not str(wc.name).begins_with("bridge"):
				ribbons += 1
		if ribbons != segs.size() * 2:
			_fail("ground_wear should hold 2 ribbons per lane segment, got %d"
					% ribbons)

	# --- ground vertex colors vary in HUE across patches ---------------------
	var gm := arena.get_node_or_null("ground_mesh")
	if gm == null:
		_fail("missing ground_mesh node")
	else:
		var arr: Array = (gm.mesh as ArrayMesh).surface_get_arrays(0)
		var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var rmin := 1.0
		var rmax := 0.0
		var bmin := 1.0
		var bmax := 0.0
		for c in cols:
			rmin = minf(rmin, c.r)
			rmax = maxf(rmax, c.r)
			bmin = minf(bmin, c.b)
			bmax = maxf(bmax, c.b)
		if (rmax - rmin) < 0.08 or (bmax - bmin) < 0.08:
			_fail("ground patch tints not hue-varied (r %.3f b %.3f)"
					% [(rmax - rmin), (bmax - bmin)])

	# --- compact map (twin_lanes): density must survive the smaller map ----
	var arena_t: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena_t.solo = true
	arena_t.game_mode = "hero_arena"
	arena_t.map_id = "twin_lanes"
	add_child(arena_t)
	await get_tree().process_frame
	await get_tree().process_frame
	var flowers_t := 0
	var decals_t := arena_t.get_node_or_null("ground_decals")
	for c in (decals_t.get_children() if decals_t != null else []):
		var s: Script = c.get_script()
		if s != null and s.resource_path == "res://scripts/deco.gd" \
				and (c as Node3D).deco_key == "flowers":
			flowers_t += 1
	if flowers_t < 10:
		_fail("twin_lanes: expected >=10 flower clusters, got %d" % flowers_t)

	print("GROUND_NARRATION TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)


func Terrain_dist(pv: Vector2, seg: Array) -> float:
	var Terrain: Script = load("res://scripts/terrain.gd")
	return Terrain.dist_to_seg(pv, seg[0], seg[1])