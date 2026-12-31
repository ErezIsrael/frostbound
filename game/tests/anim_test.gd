extends Node
## Headless test: sprite-sheet animation framework (unit_animations.gd + unit.gd).
## Injects a 4-frame fixture texture and verifies state-driven playback:
## frame advancement, walk-on-move, attack-in-range, and auto-load via
## _physics_process. Deterministic — physics is driven by hand, not real time.

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("ANIM TEST FAIL: ", msg)

func _ready() -> void:
	# 4-frame horizontal fixture (red/green/blue/yellow), 64px frames.
	var img := Image.create(64 * 4, 64, false, Image.FORMAT_RGBA8)
	var cols: Array = [Color(1, 0, 0), Color(0, 1, 0), Color(0, 0, 1), Color(1, 1, 0)]
	for i in 4:
		for y in 64:
			for x in 64:
				img.set_pixel(i * 64 + x, y, cols[i])
	var fixture := ImageTexture.create_from_image(img)

	var UA = load("res://scripts/unit_animations.gd")
	# Units now ship 3D models; the sheet-playback test needs sprite bodies.
	load("res://scripts/visuals.gd").sprites_only = true
	UA.ANIM = {
		"worker": {
			"idle": {"texture": fixture, "frames": 4, "fps": 10.0, "loop": true},
			"walk": {"texture": fixture, "frames": 4, "fps": 10.0, "loop": true},
			"attack": {"texture": fixture, "frames": 4, "fps": 10.0, "loop": false},
		},
	}

	# --- Phase 1: deterministic frame playback (physics off, hand-driven) ---
	var u := Node3D.new()
	u.set_script(load("res://scripts/unit.gd"))
	add_child(u)
	u.setup(Color(1, 1, 1), 0, 1, "worker")
	u.set_physics_process(false)

	var spr := u._body as Sprite3D
	if spr == null:
		_fail("body should be a Sprite3D")
		_finish()
		return

	u._update_sprite_anim(0.0, false)   # switches to idle, frame 0
	if spr.hframes != 4:
		_fail("expected hframes=4, got %d" % spr.hframes)
	u._update_sprite_anim(0.11, false)  # fps 10 -> 0.1s/frame
	if spr.frame != 1:
		_fail("expected frame 1, got %d" % spr.frame)
	u._update_sprite_anim(0.11, false)
	if spr.frame != 2:
		_fail("expected frame 2, got %d" % spr.frame)
	u._update_sprite_anim(0.11, false)
	if spr.frame != 3:
		_fail("expected frame 3, got %d" % spr.frame)
	u._update_sprite_anim(0.11, false)  # loops
	if spr.frame != 0:
		_fail("expected loop back to frame 0, got %d" % spr.frame)

	# Walk animation while moving.
	u._update_sprite_anim(0.11, true)
	if u._anim_name != "walk":
		_fail("expected walk animation while moving, got '%s'" % u._anim_name)

	# Attack animation when in range of a target.
	var enemy := Node3D.new()
	enemy.set_script(load("res://scripts/unit.gd"))
	add_child(enemy)
	enemy.setup(Color(1, 0, 0), 1, 2, "soldier")
	enemy.position = Vector3(1.0, 0, 0)  # within worker attack_range (1.6)
	u.combat_target = enemy
	u.state = 4  # unit.gd State.ATTACK
	var want: String = u._desired_anim(false)
	if want != "attack":
		_fail("expected attack animation in range, got '%s'" % want)
	u.combat_target = null
	u.state = 0  # IDLE

	# --- Phase 2: integration — a physics-driven unit auto-loads its anim ---
	var u2 := Node3D.new()
	u2.set_script(load("res://scripts/unit.gd"))
	add_child(u2)
	u2.setup(Color(1, 1, 1), 0, 3, "worker")
	u2._physics_process(0.016)  # one deterministic tick (idle -> loads idle sheet)
	var spr2 := u2._body as Sprite3D
	if spr2 == null or spr2.hframes != 4 or u2._anim_name != "idle":
		_fail("integration: anim did not auto-load (hframes=%s anim='%s')" \
				% [str(spr2.hframes) if spr2 else "null", u2._anim_name])

	_finish()

func _finish() -> void:
	print("ANIM TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)