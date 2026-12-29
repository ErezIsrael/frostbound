extends RefCounted
## Per-unit-type sprite-sheet animations.
##
## Each animation state maps to a horizontal sprite sheet (N equal frames side
## by side), a playback fps, and a loop flag. A unit picks its animation from
## game state every frame (see unit.gd `_desired_anim`):
##   - attacking (in range of a target) -> "attack"
##   - actually moving                  -> "walk"
##   - otherwise                        -> "idle"
##
## Types/states with no entry here fall back to the static sprite + the
## procedural bob/breath/pulse in unit.gd, so nothing regresses while art is
## still being generated.
##
## Sheets are produced by `gaming/tools/make_animation.py` and live under
## res://art/anim/<type>/<state>.png. `ANIM` is a `static var` (not const) so
## tests can inject fixture sheets at runtime.
##
## Entry shape:
##   {"sheet": "res://art/anim/worker/walk.png", "frames": 6, "fps": 10.0, "loop": true}
##   (or {"texture": <Texture2D>, ...} to inject a texture object directly)
static var ANIM := {
	"worker": {
		"idle": {"sheet": "res://art/anim/worker/idle.png", "frames": 4, "fps": 3.0, "loop": true},
		"walk": {"sheet": "res://art/anim/worker/walk.png", "frames": 6, "fps": 6.0, "loop": true},
	},
	"soldier": {
		"idle": {"sheet": "res://art/anim/soldier/idle.png", "frames": 4, "fps": 3.0, "loop": true},
		"walk": {"sheet": "res://art/anim/soldier/walk.png", "frames": 6, "fps": 8.0, "loop": true},
		"attack": {"sheet": "res://art/anim/soldier/attack.png", "frames": 5, "fps": 10.0, "loop": false},
	},
	"hero_frost": {
		"idle": {"sheet": "res://art/anim/hero_frost/idle.png", "frames": 4, "fps": 3.0, "loop": true},
		"walk": {"sheet": "res://art/anim/hero_frost/walk.png", "frames": 6, "fps": 7.0, "loop": true},
		"attack": {"sheet": "res://art/anim/hero_frost/attack.png", "frames": 5, "fps": 10.0, "loop": false},
	},
	"hero_storm": {
		"idle": {"sheet": "res://art/anim/hero_storm/idle.png", "frames": 4, "fps": 3.0, "loop": true},
		"walk": {"sheet": "res://art/anim/hero_storm/walk.png", "frames": 6, "fps": 7.0, "loop": true},
		"attack": {"sheet": "res://art/anim/hero_storm/attack.png", "frames": 5, "fps": 10.0, "loop": false},
	},
}

static func get_anim(u_type: String, state_name: String) -> Dictionary:
	var by_type: Dictionary = ANIM.get(u_type, {})
	return by_type.get(state_name, {})