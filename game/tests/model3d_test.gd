extends Node3D
## Headless test: the 3D model layer. Missing GLBs must fall back cleanly;
## present GLBs must produce a normalized 3D body with clips wired when the
## model carries an AnimationPlayer.

const Visuals := preload("res://scripts/visuals.gd")

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("MODEL3D TEST FAIL: ", msg)

func _ready() -> void:
	# 1) Unknown type / missing file -> null (sprite fallback stays intact).
	if Visuals.model3d("nosuchtype") != null:
		_fail("missing model should return null")
	if Visuals.building_model3d("nosuchkind") != null:
		_fail("missing building model should return null")
	print("  fallback ok")

	# 2) Keys: 1.2 (12-28) target-GPU verification — the regenerated TRELLIS2
	# GLBs render as proper 3D volumes on the laptop, so units + heroes map
	# to their models by default.
	if Visuals.model3d_key("hero", "orr") != "hero_frost":
		_fail("hero should map to the hero_frost GLB")
	for t in ["soldier", "creep", "worker"]:
		if Visuals.model3d_key(t) != t:
			_fail("unit '%s' should map to its GLB" % t)

	# 3) A kit hero unit gets a 3D body.
	var u := Node3D.new()
	add_child(u)
	u.set_script(load("res://scripts/unit.gd"))
	u.hero_kit = "orr"
	u.setup(Color.WHITE, 0, 1, "hero")
	if not u._body3d or u._body == null:
		_fail("hero should use a 3D body")
	print("  hero 3d body ok")

	# 3b) Unit types get 3D bodies; the sprites_only hook still forces the
	# sprite fallback (animation-framework tests rely on it).
	for t in ["soldier", "creep", "worker"]:
		var u2 := Node3D.new()
		add_child(u2)
		u2.set_script(load("res://scripts/unit.gd"))
		u2.setup(Color.WHITE, 0, 1, t)
		if not u2._body3d or u2._body == null:
			_fail("unit '%s' should get a 3D body" % t)
	Visuals.sprites_only = true
	var u3 := Node3D.new()
	add_child(u3)
	u3.set_script(load("res://scripts/unit.gd"))
	u3.setup(Color.WHITE, 0, 1, "soldier")
	if u3._body3d or not (u3._body is Sprite3D):
		_fail("sprites_only hook should force sprite bodies")
	Visuals.sprites_only = false
	print("  unit 3d bodies + sprite hook ok")

	print("MODEL3D TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)