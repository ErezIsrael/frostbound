extends Node
## Headless test: Hero Arena spell system — mana, cooldowns, single-target
## damage+slow, shield absorption, and AoE. Runs synchronously (no physics
## ticks between casts) so cooldowns/timers don't decay mid-test.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("SPELL TEST FAIL: ", msg)

func _finish() -> void:
	print("SPELL TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)

func _ready() -> void:
	var arena = load("res://scenes/arena.tscn").instantiate()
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
			break
	if hero == null:
		_fail("no player hero")
		_finish()
		return
	if not hero.has_kit():
		_fail("player hero should have a kit")
		_finish()
		return
	if hero.kit_ability_ids().size() != 4:
		_fail("orr kit should have 4 abilities, got %d" % hero.kit_ability_ids().size())
	if hero.mana_max <= 0.0:
		_fail("hero should start with mana")
		_finish()
		return

	# A tanky dummy enemy next to the hero.
	var dummy_id: int = arena._next_unit_id
	arena._next_unit_id += 1
	arena._spawn_unit(dummy_id, hero.global_position + Vector3(3, 0, 0), Color(1, 0, 0), 1, "soldier")
	var dummy: Node3D = arena.units[dummy_id]
	dummy.hp = 1000.0
	dummy.max_hp = 1000.0

	# 1) Stasis Strike: damage + slow + mana spend.
	var mana_before: float = hero.mana
	if not hero.cast_spell("stasis_strike", dummy.global_position, dummy):
		_fail("stasis_strike should cast on an in-range enemy")
	if hero.mana >= mana_before:
		_fail("stasis_strike should spend mana")
	if dummy.hp >= 1000.0:
		_fail("stasis_strike should damage the target")
	if dummy.speed_mod >= 1.0:
		_fail("stasis_strike should slow the target")

	# 2) Cooldown blocks an immediate recast.
	if hero.cast_spell("stasis_strike", dummy.global_position, dummy):
		_fail("recast during cooldown should fail")

	# 3) Not enough mana blocks the cast.
	hero.mana = 0.0
	if hero.cast_spell("judgment", dummy.global_position):
		_fail("cast with no mana should fail")
	hero.mana = hero.mana_max

	# 4) Shield absorbs damage before hp.
	hero.grant_shield(300.0, 5.0)
	var hp_before: float = hero.hp
	hero.take_damage(50.0, "normal", 1)
	if absf(hero.hp - hp_before) > 0.01:
		_fail("shield should fully absorb 50 dmg (hp %s -> %s)" % [hp_before, hero.hp])
	if hero.shield <= 0.0 or hero.shield >= 300.0:
		_fail("shield should be reduced but remain (got %s)" % hero.shield)

	# 5) AoE (Ice Shards) damages several nearby enemies.
	hero.ability_cds = {}
	hero.mana = hero.mana_max
	var e_ids: Array = []
	for off in [Vector3(-2, 0, 2), Vector3(2, 0, -2)]:
		var eid: int = arena._next_unit_id
		arena._next_unit_id += 1
		arena._spawn_unit(eid, hero.global_position + off, Color(1, 0, 0), 1, "soldier")
		arena.units[eid].hp = 500.0
		arena.units[eid].max_hp = 500.0
		e_ids.append(eid)
	if not hero.cast_spell("tremor", hero.global_position):
		_fail("tremor should cast")
	for eid in e_ids:
		if arena.units[eid].hp >= 500.0:
			_fail("tremor should damage nearby enemy %d" % eid)

	# 6) request_cast — the HUD-button path: target a selected enemy + cast.
	hero.ability_cds = {}
	hero.mana = hero.mana_max
	var t_id: int = arena._next_unit_id
	arena._next_unit_id += 1
	arena._spawn_unit(t_id, hero.global_position + Vector3(2, 0, 0), Color(1, 0, 0), 1, "soldier")
	arena.units[t_id].hp = 800.0
	arena.units[t_id].max_hp = 800.0
	arena.selected.clear()
	arena.selected.append(t_id)
	arena.request_cast(int(hero.unit_id), "stasis_strike")
	if arena.units[t_id].hp >= 800.0:
		_fail("request_cast should damage the selected enemy")

	_finish()