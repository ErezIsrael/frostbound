extends Node
## AI-vs-AI balance probe (tool, not a pass/fail test): runs one match with
## both sides AI-controlled and prints end-state stats.
## Usage: godot --headless res://tests/ai_balance_probe.tscn -- --diff hard --dur 90

var _dur := 90.0
var _diff := "normal"
var _elapsed := 0.0
var _arena: Node3D
var _deaths := 0

func _arg(name: String, def: String) -> String:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--" + name and i + 1 < args.size():
			return args[i + 1]
	return def

func _ready() -> void:
	_dur = float(_arg("dur", "90"))
	_diff = _arg("diff", "normal")
	_arena = load("res://scenes/arena.tscn").instantiate()
	_arena.solo = true
	_arena.game_mode = "classic"
	_arena.map_id = "frosthaven"
	_arena.ai_sides = [0, 1]
	_arena.ai_difficulty = _diff
	# Count deaths by wrapping the death callback.
	_arena.unit_died_hook = func(_uid: int, _pos: Vector3) -> void:
		_deaths += 1
	add_child(_arena)

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < _dur and not _arena.game_over:
		return
	var s0 := 0
	var s1 := 0
	var b0 := 0
	var b1 := 0
	for id in _arena.units:
		var u: Node3D = _arena.units[id]
		if u.side == 0:
			s0 += 1
		elif u.side == 1:
			s1 += 1
	for bid in _arena.buildings:
		var b: Node3D = _arena.buildings[bid]
		if b.side == 0:
			b0 += 1
		elif b.side == 1:
			b1 += 1
	var g0: int = int(_arena.economy.get(0, {}).get("gold", 0))
	var g1: int = int(_arena.economy.get(1, {}).get("gold", 0))
	print("PROBE diff=%s ended=%s at=%.0fs winner_side=%s units %d/%d buildings %d/%d gold %d/%d deaths=%d" \
			% [_diff, _arena.game_over, _elapsed,
			   ("0" if _arena.game_over and _arena.winner == 0 else
			    "1" if _arena.game_over and _arena.winner == 1 else "-"),
			   s0, s1, b0, b1, g0, g1, _deaths])
	get_tree().quit()