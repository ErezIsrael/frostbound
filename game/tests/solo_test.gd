extends Node
## Headless test: solo arena boots, spawns both sides, economy works,
## a worker gathers lumber and deposits it at the town hall.

var _ok := true

func _ready() -> void:
	var arena = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.no_construction = true   # functionality test: placed buildings spawn finished
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	# 1) Both sides spawned: 5 units each, town hall + mine + trees each.
	if arena.my_side != 0:
		_fail("my_side should be 0, got %d" % arena.my_side)
	var wild: Vector3 = arena._map_data().get("wild_pos", Vector3.ZERO)
	var base_units := 0
	for id in arena.units:
		var u0: Node3D = arena.units[id]
		if u0.global_position.distance_to(wild) > 8.0:
			base_units += 1
	if base_units != 27:
		_fail("expected 27 units (10 base + 17 creeps, wild-site guardians "
				+ "excluded), got %d" % base_units)
	var th := 0
	var farms := 0
	for id in arena.buildings:
		if arena.buildings[id].kind == "townhall":
			th += 1
		elif arena.buildings[id].kind == "farm":
			farms += 1
	if th != 2:
		_fail("expected 2 town halls, got %d" % th)
	if arena.economy[0].gold != 500 or arena.economy[0].lumber != 500:
		_fail("starting resources wrong: %s" % str(arena.economy[0]))
	if arena.food_cap(0) != 10:
		_fail("food cap should be 10, got %d" % arena.food_cap(0))

	# 2) Order a side-0 worker to gather from the nearest tree.
	var worker_id := -1
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0 and u.unit_type == "worker":
			worker_id = id
			break
	if worker_id == -1:
		_fail("no worker found on side 0")
	else:
		var tree: Node3D = null
		var w: Node3D = arena.units[worker_id]
		var best_d := 1e9
		for rid in arena.resources:
			var r: Node3D = arena.resources[rid]
			if r.resource_type != "lumber":
				continue
			var d: float = r.global_position.distance_squared_to(w.global_position)
			if d < best_d:
				best_d = d
				tree = r
		if tree == null:
			_fail("no tree found")
		else:
			arena._order_gather([worker_id], tree)
			# Wait for: walk -> gather -> walk back -> deposit (generous).
			for i in 300:
				await get_tree().physics_frame
				if arena.economy[0].lumber > 500:
					break
			if arena.economy[0].lumber <= 500:
				_fail("worker never deposited lumber (state=%d carrying=%d)" % [w.state, w.carrying])
			else:
				print("worker deposited: lumber=%d gold=%d" % [arena.economy[0].lumber, arena.economy[0].gold])

	# 3) Training: build a farm needs gold; train a worker spends 50g.
	arena._place_building(0, "farm", Vector3(-40, 0, -15))
	if arena.economy[0].gold != 440:
		_fail("farm should cost 60g, gold=%d" % arena.economy[0].gold)
	if arena.food_cap(0) != 15:
		_fail("farm should raise cap to 15, got %d" % arena.food_cap(0))
	arena._train_unit(0, "worker")
	if arena.economy[0].gold != 390:
		_fail("worker should cost 50g, gold=%d" % arena.economy[0].gold)
	if arena.food_used(0) != 8:
		_fail("food used should be 8 (3w+2s start +1 trained), got %d" % arena.food_used(0))

	# 4) Selection: select-all-of-type, box select, control groups.
	# Point the camera at our base first so units are on screen.
	arena.cam_target = Vector3(-38, 0, 6)
	for i in 120:
		await get_tree().physics_frame
	arena.select_all_of_type("worker")
	if arena.selected.size() != 4:
		_fail("select_all_of_type(worker) should pick 4 workers, got %d" % arena.selected.size())

	# Box-select covering the whole screen should grab all 6 own units.
	arena._box_select(Vector2(-2000, -2000), Vector2(4000, 4000))
	if arena.selected.size() != 6:
		_fail("full-screen box select should pick 6 own units, got %d" % arena.selected.size())

	# Control group: save, deselect, recall.
	arena._assign_group(1)
	var saved: Array = arena.control_groups.get(1, [])
	arena._clear_selection()
	if not arena.selected.is_empty():
		_fail("clear selection failed")
	arena._recall_group(1)
	if arena.selected.size() != saved.size():
		_fail("control group recall mismatch")

	# Double-click select-all-of-type path (simulate via the helper on a soldier type).
	arena.select_all_of_type("soldier")
	if arena.selected.size() != 2:
		_fail("select_all_of_type(soldier) should pick 2, got %d" % arena.selected.size())

	# 5) Combat math (pitpeon example): 50 magic vs heavy armor 2 -> ~89.3.
	var rules = load("res://scripts/combat_rules.gd")
	var calc: float = rules.final_damage(50.0, "magic", 2.0, "heavy")
	if absf(calc - 89.3) > 0.5:
		_fail("damage calc wrong: expected ~89.3, got %.1f" % calc)
	# Normal vs fortified = 70%; pierce vs light = 200%.
	if absf(rules.final_damage(100.0, "normal", 0.0, "fortified") - 70.0) > 0.01:
		_fail("normal vs fortified should be 70%")
	if absf(rules.final_damage(100.0, "pierce", 0.0, "light") - 200.0) > 0.01:
		_fail("pierce vs light should be 200%")

	# 6) Live combat: weaken an enemy soldier next to ours, order the attack,
	#    expect the enemy to die and be removed.
	var my_soldier := -1
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0 and u.unit_type == "soldier":
			my_soldier = id
			break
	if my_soldier == -1:
		_fail("no soldier on side 0")
	else:
		arena._next_unit_id += 1
		var enemy_id: int = arena._next_unit_id
		var esp: Vector3 = arena.units[my_soldier].global_position + Vector3(3, 0, 0)
		arena._spawn_unit(enemy_id, esp, Color(0.9, 0.3, 0.2), 1, "soldier")
		arena.units[enemy_id].hp = 15.0
		arena._apply_attack([my_soldier], arena.units[enemy_id])
		for i in 1200:
			await get_tree().physics_frame
			if not arena.units.has(enemy_id):
				break
		if arena.units.has(enemy_id):
			_fail("enemy soldier never died in combat")

	# 7) Blacksmith upgrades: attack upgrade boosts existing + new soldiers.
	arena.economy[0].gold = 500
	arena._place_building(0, "blacksmith", Vector3(-45, 0, -12))
	if arena.economy[0].gold != 350:
		_fail("blacksmith should cost 150g, gold=%d" % arena.economy[0].gold)
	arena._buy_upgrade(0, "attack")
	if arena.economy[0].gold != 250:
		_fail("upgrade should cost 100g, gold=%d" % arena.economy[0].gold)
	var sol_id := -1
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0 and u.unit_type == "soldier":
			sol_id = id
			break
	if sol_id != -1 and absf(arena.units[sol_id].attack_damage - 15.0) > 0.01:
		_fail("existing soldier should have +3 attack, got %.1f" % arena.units[sol_id].attack_damage)
	arena.economy[0].gold = 500
	arena._place_building(0, "barracks", Vector3(-35, 0, -8))
	arena._train_unit(0, "soldier")
	var newest := -1
	for id in arena.units:
		if id > newest:
			newest = id
	if arena.units.has(newest) and arena.units[newest].unit_type == "soldier" \
			and absf(arena.units[newest].attack_damage - 15.0) > 0.01:
		_fail("new soldier should have +3 attack, got %.1f" % arena.units[newest].attack_damage)

	# 8) Tower defends: place a tower, spawn a weak enemy in range, expect a kill.
	arena.economy[0].gold = 500
	arena._place_building(0, "tower", Vector3(-30, 0, 0))
	if arena.economy[0].gold != 440:
		_fail("tower should cost 60g, gold=%d" % arena.economy[0].gold)
	arena._next_unit_id += 1
	var victim_id: int = arena._next_unit_id
	arena._spawn_unit(victim_id, Vector3(-26, 0, 0), Color(0.9, 0.3, 0.2), 1, "soldier")
	arena.units[victim_id].hp = 8.0
	for i in 600:
		await get_tree().physics_frame
		if not arena.units.has(victim_id):
			break
	if arena.units.has(victim_id):
		_fail("tower never killed the enemy in range")

	# 9) Hero: altar, train, level up, nova, respawn.
	arena.economy[0].gold = 1000
	arena._place_building(0, "altar", Vector3(-48, 0, 8))
	arena._train_unit(0, "hero")
	var hero_id := -1
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 0 and u.unit_type == "hero":
			hero_id = id
	if hero_id == -1:
		_fail("hero was not trained")
	else:
		var hero: Node3D = arena.units[hero_id]
		if arena.economy[0].gold != 650:
			_fail("altar(150)+hero(200) from 1000 should leave 650, gold=%d" % arena.economy[0].gold)
		# Level up: 120 xp -> level 2 (+40 hp, +4 dmg, +0.5 armor).
		hero.gain_xp(120)
		if hero.level != 2:
			_fail("hero should be level 2 after 120 xp, got %d" % hero.level)
		if absf(hero.attack_damage - 26.0) > 0.01 or absf(hero.max_hp - 390.0) > 0.01:
			_fail("level 2 stats wrong: dmg=%.1f hp=%.1f" % [hero.attack_damage, hero.max_hp])
		# Nova kills a weak enemy next to the hero.
		arena._next_unit_id += 1
		var nova_victim: int = arena._next_unit_id
		arena._spawn_unit(nova_victim, hero.global_position + Vector3(2, 0, 2),
				Color(0.9, 0.3, 0.2), 1, "soldier")
		arena.units[nova_victim].hp = 25.0
		if not hero.try_nova():
			_fail("nova should fire at level 2")
		for i in 60:
			await get_tree().physics_frame
			if not arena.units.has(nova_victim):
				break
		if arena.units.has(nova_victim):
			_fail("nova never killed the adjacent enemy")
		# Respawn: shorten the timer, kill the hero, expect him back at level 2.
		arena.hero_respawn_time = 1.0
		hero.take_damage(9999.0, "normal")
		for i in 300:
			await get_tree().physics_frame
			var found := false
			for id in arena.units:
				var u: Node3D = arena.units[id]
				if u.side == 0 and u.unit_type == "hero":
					if u.level != 2:
						_fail("respawned hero should keep level 2, got %d" % u.level)
					found = true
					break
			if found:
				break
		if not arena.units.values().any(func(u): return u.side == 0 and u.unit_type == "hero"):
			_fail("hero never respawned at the altar")

	# 10) Enemy AI sanity: by now its workers should be assigned to resources.
	var ai_working := 0
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 1 and u.unit_type == "worker" and u.resource != null:
			ai_working += 1
	if ai_working < 2:
		_fail("AI workers are not gathering (only %d assigned)" % ai_working)

	# 11) Fog of war: grid exists, our base visible, enemy base unexplored,
	#     enemy workers (far away, never in waves) hidden.
	if arena._fog_quads.size() != 625:
		_fail("fog grid wrong: %d quads" % arena._fog_quads.size())
	arena.fog_enabled = true   # fog defaults OFF (testing); this section verifies the fog mechanic
	arena._update_fog()
	var base_cell: int = arena._fog_cell(-40, 0)
	if arena._fog_state.get(base_cell, 0) != 2:
		_fail("our base should be visible, state=%s" % str(arena._fog_state.get(base_cell, -1)))
	var enemy_cell: int = arena._fog_cell(40, 0)
	if arena._fog_state.get(enemy_cell, 0) != 0:
		_fail("enemy base should be unexplored, state=%s" % str(arena._fog_state.get(enemy_cell, -1)))
	var worker_leaked := false
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 1 and u.unit_type == "worker" and u.visible:
			worker_leaked = true
	if worker_leaked:
		_fail("enemy workers visible through fog")

	# 12) Creep camps + items (wild-site guardians excluded: separate point of
	# interest, covered by wild_test).
	var creep_count := 0
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == -2 and u.global_position.distance_to(wild) > 8.0:
			creep_count += 1
	if creep_count != 17:
		_fail("expected 17 creeps (3 large x3 + 4 small x2), got %d" % creep_count)
	# Bounty: killing a creep with attacker side 0 credits side 0.
	var some_creep := -1
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == -2 and u.bounty > 0:
			some_creep = id
			break
	if some_creep == -1:
		_fail("no creep found")
	else:
		var gold_before: int = arena.economy[0].gold
		var bounty_val: int = arena.units[some_creep].bounty
		arena.units[some_creep].take_damage(9999.0, "normal", 0)
		if arena.economy[0].gold != gold_before + bounty_val:
			_fail("bounty not credited: %d -> %d (bounty %d)" % [
				gold_before, arena.economy[0].gold, bounty_val])
	# Item: clear a large camp -> item drops -> hero picks it up.
	var big_camp: Dictionary = {}
	for camp in arena._camps:
		if camp.tier == "large":
			big_camp = camp
			break
	if big_camp.is_empty():
		_fail("no large camp found")
	else:
		for cid in big_camp.creeps.duplicate():
			if arena.units.has(cid):
				arena.units[cid].take_damage(9999.0, "normal", 0)
		if arena._items.is_empty():
			_fail("cleared camp did not drop an item")
		else:
			var it: Node3D = arena._items[0]
			var hid := -1
			for id in arena.units:
				var u: Node3D = arena.units[id]
				if u.side == 0 and u.unit_type == "hero":
					hid = id
					break
			if hid == -1:
				_fail("no hero for item pickup")
			else:
				arena.units[hid].global_position = it.global_position + Vector3(1, 0, 0)
				for i in 40:
					await get_tree().physics_frame
					if arena._items.is_empty():
						break
				if not arena._items.is_empty():
					_fail("hero never picked up the item")
				elif arena.units[hid].inventory.is_empty():
					_fail("hero inventory empty after pickup")

	if _ok:
		print("SOLO TEST PASS")
		get_tree().quit(0)
	else:
		get_tree().quit(1)

func _fail(msg: String) -> void:
	_ok = false
	print("SOLO TEST FAIL: " + msg)