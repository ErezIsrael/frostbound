extends Node
## Headless shop test: buy_item deducts gold + applies effects, fails
## without gold / with a bad index, and the shop list is exposed.

var _failures := 0
func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok: ", msg)
	else:
		_failures += 1
		print("  FAIL: ", msg)

func _ready() -> void:
	print("=== shop test ===")
	var arena = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "frosthaven"
	arena.hero_choice = "orr"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	var my_side: int = arena.my_side
	var hero: Node3D = arena._hero_for_side(my_side)
	_check(hero != null, "player hero exists")

	# Buy a damage item with enough gold.
	arena.economy[my_side]["gold"] = 1000.0
	var dmg_before: float = hero.attack_damage
	var ok: bool = arena.buy_item(my_side, 0)  # Strength Amulet: +2 dmg, 300g
	_check(ok, "buy succeeds with enough gold")
	_check(int(arena.economy[my_side]["gold"]) == 700, "gold deducted (1000 -> 700)")
	_check(hero.attack_damage == dmg_before + 2.0, "damage +2 applied")
	_check("Strength Amulet" in hero.inventory, "item recorded in inventory")

	# Not enough gold.
	arena.economy[my_side]["gold"] = 10.0
	var ok2: bool = arena.buy_item(my_side, 5)  # War Talisman: 600g
	_check(not ok2, "buy fails without enough gold")
	_check(int(arena.economy[my_side]["gold"]) == 10, "gold unchanged on failed buy")

	# Bad index.
	var ok3: bool = arena.buy_item(my_side, 99)
	_check(not ok3, "invalid index fails")

	_check(arena.get_shop_items().size() == 6, "shop exposes 6 items")

	if _failures == 0:
		print("SHOP TEST PASS")
	else:
		print("SHOP TEST FAIL (", _failures, ")")
	get_tree().quit(0 if _failures == 0 else 1)