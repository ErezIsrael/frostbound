extends Node
## Headless test: Hero Arena mode rules (user 12-26) — no construction, no
## training (no new heroes), squad grows via tiers/boosts, mana is per hero,
## HUD hides the build row in Dota mode and shows squad buttons.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("SQUAD TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	# No construction in Dota mode.
	var b0: int = arena.buildings.size()
	arena._place_building(0, "farm", arena._base_pos(0) + Vector3(10, 0, 10))
	if arena.buildings.size() != b0:
		_fail("hero arena must not allow building placement")
	# No training (no new heroes, no soldiers, no workers).
	arena.economy[0].gold = 1000
	arena._train_unit(0, "hero")
	arena._train_unit(0, "soldier")
	var heroes := 0
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0 and u.unit_type == "hero":
			heroes += 1
	if heroes != 1:
		_fail("hero arena must not train extra heroes (got %d)" % heroes)

	# Squad tier + boost upgrade the squad soldiers.
	var squad: Array = []
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0 and u.unit_type == "soldier":
			squad.append(u)
	if squad.size() < 2:
		_fail("expected 2 squad soldiers")
	else:
		arena.economy[0].gold = 1000
		arena.request_squad_tier()
		var t: Dictionary = arena.SQUAD_TIERS[1]
		if absf(squad[0].max_hp - float(t.hp)) > 0.01 \
				or absf(squad[0].attack_damage - float(t.damage)) > 0.01:
			_fail("tier 1 should set Elite stats (%s)" % squad[0].attack_damage)
		if int(arena.economy[0].gold) != 750:
			_fail("tier cost wrong: %d" % int(arena.economy[0].gold))
		arena.request_squad_boost()
		if absf(squad[0].max_hp - float(t.hp) * 1.1) > 0.01:
			_fail("boost should scale squad hp by 1.1")

	# Mana is per hero: two heroes keep independent pools.
	var arena2: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena2.solo = true
	arena2.game_mode = "classic"
	arena2.map_id = "frosthaven"
	add_child(arena2)
	await get_tree().process_frame
	await get_tree().process_frame
	var hs: Array = []
	for id in arena2.units:
		var u: Node3D = arena2.units[id]
		if u.unit_type == "hero":
			hs.append(u)
	# (classic starts hero-less; we spawn two kit heroes below)
	var uid_a: int = arena2._next_unit_id
	arena2._next_unit_id += 1
	arena2._spawn_unit(uid_a, arena2._base_pos(0) + Vector3(4, 0, 8),
			arena2.SIDE_COLORS[0], 0, "hero", {"kit": "orr"})
	var uid_b: int = arena2._next_unit_id
	arena2._next_unit_id += 1
	arena2._spawn_unit(uid_b, arena2._base_pos(0) + Vector3(-4, 0, 8),
			arena2.SIDE_COLORS[0], 0, "hero", {"kit": "orr"})
	var ha: Node3D = arena2.units[uid_a]
	var hb: Node3D = arena2.units[uid_b]
	ha.mana = 40.0
	if hb.mana != hb.mana_max:
		_fail("mana pools must be per hero")

	# HUD gating: Dota mode hides build buttons, shows squad buttons.
	var hud := _find_hud(arena)
	if hud == null:
		_fail("hud missing")
	else:
		var farm_visible := _button_visible(hud, "Farm (")
		if farm_visible:
			_fail("Dota mode should hide the build row")
		if not _button_visible(hud, "Tower ("):
			_fail("Dota mode should show the tower button (user 12-26)")
		if not _button_visible(hud, "Squad:"):
			_fail("Dota mode should show squad buttons")

	print("SQUAD TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)

func _find_hud(arena: Node3D) -> Node:
	for c in arena.get_children():
		if c is CanvasLayer and c.get_script() != null \
				and c.get_script().resource_path == "res://scripts/hud.gd":
			return c
	return null

func _button_visible(node: Node, prefix: String) -> bool:
	if node is Button:
		var b: Button = node
		var cap: Label = b.get_meta("caption") if b.has_meta("caption") else null
		if b.text.begins_with(prefix) \
				or (cap != null and cap.text.begins_with(prefix)):
			return b.visible
	for c in node.get_children():
		if _button_visible(c, prefix):
			return true
	return false