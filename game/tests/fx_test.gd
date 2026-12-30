extends Node3D
## Headless test: the FX module (autoload "Fx"). Every spawner must run
## without errors, be null-safe, and self-free its nodes.

var _ok := true
var _t := 0.0
var _root: Node3D
var _owner: Node3D

func _fail(msg: String) -> void:
	_ok = false
	print("FX TEST FAIL: ", msg)

func _ready() -> void:
	_root = Node3D.new()
	add_child(_root)
	# 1) Every spawner runs without errors (incl. edge cases: vertical bolt,
	#    unknown spell, zero radius).
	Fx.add_shake(0.5)
	if Fx.camera_offset().length() > 5.0:
		_fail("camera_offset should be bounded")
	Fx.damage_number(_root, Vector3.ZERO, "42")
	Fx.impact(_root, Vector3.ONE, Color.RED, 5)
	Fx.bolt(_root, Vector3.ZERO, Vector3(3, 1, 2), Color.YELLOW)
	Fx.bolt(_root, Vector3.ZERO, Vector3(0, 5, 0), Color.YELLOW)
	Fx.bolt(_root, Vector3.ZERO, Vector3.ZERO, Color.YELLOW)  # degenerate
	Fx.ring(_root, Vector3.ZERO, 4.0, Color.CYAN)
	Fx.death_burst(_root, Vector3.ZERO, Color.WHITE)
	Fx.building_debris(_root, Vector3.ZERO, Color.GRAY)
	Fx.heal_burst(_root, Vector3.ZERO)
	Fx.blizzard(_root, Vector3.ZERO, 6.0, 1.0)
	for spell in ["stasis_strike", "crystal_aegis", "tremor", "judgment",
			"venom_spit", "hunger_swarm", "chitin_surge", "hungry_dark",
			"discharge", "cascade", "noise_field", "root_access",
			"shadow_slash", "entropy_field", "veil_walk", "hour_hunter"]:
		Fx.spell_vfx(_root, "stasis", spell, Vector3.ZERO, Vector3(2, 0, 0), 5.0, true)
		Fx.spell_vfx(_root, "surge", spell, Vector3.ZERO, Vector3(2, 0, 0), 5.0, true)
	Fx.spell_vfx(_root, "ember", "unknown_spell", Vector3.ZERO, Vector3.ZERO, 0.0, false)
	print("  spawners ok")

	# 2) Null-safety: a missing parent must never crash.
	Fx.damage_number(null, Vector3.ZERO, "x")
	Fx.impact(null, Vector3.ZERO, Color.WHITE)
	Fx.bolt(null, Vector3.ZERO, Vector3.ONE, Color.WHITE)
	Fx.ring(null, Vector3.ZERO, 1.0, Color.WHITE)
	Fx.death_burst(null, Vector3.ZERO, Color.WHITE)
	Fx.building_debris(null, Vector3.ZERO, Color.WHITE)
	Fx.heal_burst(null, Vector3.ZERO)
	Fx.blizzard(null, Vector3.ZERO, 2.0, 0.5)
	Fx.spell_vfx(null, "stasis", "stasis_strike", Vector3.ZERO, Vector3.ZERO, 1.0, true)
	Fx.shield_bubble(null, 1.0)
	print("  null-safety ok")

	# 3) Shield bubble follows its owner and frees with it.
	_owner = Node3D.new()
	add_child(_owner)
	Fx.shield_bubble(_owner, 5.0)
	if _owner.get_child_count() != 1:
		_fail("shield bubble should be parented to the owner")
	_owner.queue_free()

	# 4) Shake energy is bounded and decays (checked after the run below).
	Fx.add_shake(5.0)
	# 5) Dota-dome ultimate shell (P5): must self-free like everything else.
	Fx.dome(_root, Vector3.ZERO, 3.0, Color.WHITE, 1.5)
	if Fx._shake > 1.0:
		_fail("shake should clamp at SHAKE_MAX")

func _physics_process(delta: float) -> void:
	_t += delta
	if _t < 4.0:
		return
	# All short-lived effects must have freed themselves by now.
	var leftover := 0
	for c in _root.get_children():
		if c is MeshInstance3D or c is Label3D or c is OmniLight3D:
			leftover += 1
	if leftover > 0:
		_fail("%d effect nodes did not self-free" % leftover)
	if Fx._shake > 0.001:
		_fail("shake should decay to zero (still %.3f)" % Fx._shake)
	print("FX TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)