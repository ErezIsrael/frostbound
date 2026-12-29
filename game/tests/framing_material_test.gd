extends Node
## Headless test: chunk 2 framing material language — per-face color jitter
## on repeated boxes, moss/snow crowns on the border band, gate banners +
## torches, and flower caps on lane hedges.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("FRAMING_MATERIAL TEST FAIL: ", msg)

func _boot(map_id: String) -> Node3D:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = map_id
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame
	return arena

func _ready() -> void:
	var arena: Node3D = await _boot("summer_meadow")
	var root := arena.get_node_or_null("edge_framing")
	if root == null:
		_fail("missing edge_framing root")
		print("FRAMING_MATERIAL TEST ", "PASS" if _ok else "FAIL")
		get_tree().quit(0 if _ok else 1)
		return

	# Per-face jitter: two side faces of one border segment must differ.
	var seg0: Node3D = root.get_node_or_null("border_seg_0")
	if seg0 == null:
		_fail("missing border_seg_0")
	else:
		var cols: PackedColorArray = (seg0.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		if absf(cols[0].r - cols[4].r) < 0.001:
			_fail("border segment faces not jittered")

	# Banner + torch + cap counts.
	var banners := 0
	var torches := 0
	var caps := 0
	for c in root.get_children():
		var nm: String = c.name
		if nm.begins_with("orn_banner"):
			banners += 1
		elif nm.begins_with("orn_torch"):
			torches += 1
		elif nm.begins_with("hedge_cap"):
			caps += 1
	if banners != 6:
		_fail("expected 6 gate banners, got %d" % banners)
	if torches != 12:
		_fail("expected 12 gate torches, got %d" % torches)
	if caps < 6:
		_fail("expected >=6 hedge flower caps, got %d" % caps)

	# Winter theme: border crown reads as snow (blue-dominant top face).
	var arena_w: Node3D = await _boot("frosthaven")
	var root_w: Node3D = arena_w.get_node_or_null("edge_framing")
	var seg0w: Node3D = root_w.get_node_or_null("border_seg_0")
	if seg0w == null:
		_fail("winter: missing border_seg_0")
	else:
		var cols_w: PackedColorArray = (seg0w.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var top: Color = cols_w[16]
		if top.b <= top.r + 0.05:
			_fail("winter border crown not snow-like (%s)" % str(top))

	print("FRAMING_MATERIAL TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)