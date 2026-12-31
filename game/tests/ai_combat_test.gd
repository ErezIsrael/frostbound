extends Node
## Headless test: AI hero combat + base defense.
## 1) Champion Trial: the AI hero (Vess, roster-next after the player's Orr)
##    spends mana + damages a foe in range.
## 2) Base defense: a foe near the AI base draws a squad counterattack.
## 3) Classic: the AI hero novas foes inside the blast and heals when hurt.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("AI COMBAT TEST FAIL: ", msg)

func _ready() -> void:
	# --- Champion Trial: the AI hero casts at a foe within range ---
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "twin_lanes"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	var ai_hero: Node3D = null
	for id in arena.units:
		var u: Node3D = arena.units[id]
		if u.side == 1 and u.unit_type == "hero":
			ai_hero = u
	if ai_hero == null:
		_fail("no AI hero in hero arena")
	else:
		if ai_hero.hero_kit != "vess":
			_fail("AI kit should be vess (roster-next after orr), got '%s'" % ai_hero.hero_kit)
		# Park a side-0 soldier 8 m from the AI hero (Venom Spit range is 10).
		var uid: int = arena._next_unit_id
		arena._next_unit_id += 1
		arena._spawn_unit(uid, ai_hero.global_position + Vector3(8, 0, 0),
				arena.SIDE_COLORS[0], 0, "soldier")
		var foe: Node3D = arena.units[uid]
		var mana0: float = ai_hero.mana
		arena._ai_tick_for(1)
		if ai_hero.mana >= mana0:
			_fail("AI hero should have spent mana on a spell (%.0f)" % ai_hero.mana)
		if foe.hp >= foe.max_hp:
			_fail("AI spell should have damaged the foe")
		# Base defense: the soldier sits near the AI base -> squad responds.
		var responding := 0
		for id in arena.units:
			var u: Node3D = arena.units[id]
			if u.side == 1 and (u.unit_type == "soldier" or u.unit_type == "hero") \
					and u.hp > 0.0 \
					and (u.combat_target != null or u.state == u.State.ATTACK_MOVE):
				responding += 1
		if responding == 0:
			_fail("AI squad should counterattack a base threat")

	# --- Classic: AI hero novas in melee and heals when hurt ---
	var arena2: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena2.solo = true
	arena2.game_mode = "classic"
	arena2.map_id = "frosthaven"
	add_child(arena2)
	await get_tree().process_frame
	await get_tree().process_frame

	var hid: int = arena2._next_unit_id
	arena2._next_unit_id += 1
	arena2._spawn_unit(hid, arena2._base_pos(1) + Vector3(0, 0, 6),
			arena2.SIDE_COLORS[1], 1, "hero")
	var h2: Node3D = arena2.units[hid]
	h2.set_hero_level(2)
	var eid: int = arena2._next_unit_id
	arena2._next_unit_id += 1
	arena2._spawn_unit(eid, h2.global_position + Vector3(4, 0, 0),
			arena2.SIDE_COLORS[0], 0, "soldier")
	var e2: Node3D = arena2.units[eid]
	var hp0: float = e2.hp
	arena2._ai_tick_for(1)
	if e2.hp >= hp0:
		_fail("Classic AI hero should nova a foe inside 6 m")

	h2.set_hero_level(4)
	h2.hp = h2.max_hp * 0.3
	arena2._ai_tick_for(1)
	if h2.hp <= h2.max_hp * 0.3:
		_fail("Classic AI hero should heal when hurt (%.0f)" % h2.hp)

	# --- AI shopping: surplus gold buys an item, capped at 4 ---
	if ai_hero != null:
		arena.economy[1].gold = 1000
		arena._ai_shop(1)
		if ai_hero.inventory.size() != 1:
			_fail("AI hero should buy one item with 1000g")
		if int(arena.economy[1].gold) != 700:
			_fail("AI shopping gold wrong: %d" % int(arena.economy[1].gold))
		arena.economy[1].gold = 5000
		for _k in 5:
			arena._ai_shop(1)
		if ai_hero.inventory.size() != 4:
			_fail("AI shopping should cap at 4 items (got %d)" % ai_hero.inventory.size())

	print("AI COMBAT TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)