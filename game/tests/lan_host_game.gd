extends Node
## Real two-process LAN test — HOST half.
## Boots a full Hero Arena arena as ENet server, waits for a real client
## process (tests/lan_client_game.tscn), then verifies host-side expectations:
##   1. the client's side got its units on the host (id-synced spawns),
##   2. the client's cmd_move arrived, was authorized, and was simulated,
##   3. the host did NOT adopt the client's selection (selection-hijack fix),
##   4. when the client quits, the dropped side is taken over by AI control
##      (the match continues — no forfeit).
## Run: godot --headless res://tests/lan_host_game.tscn   (exit 0 = PASS)

const PORT := 7791
const TIMEOUT := 45.0
const ORDER_POINT := Vector3(0, 0, 70)   # far from both bases (escort-follow can't fake it)

var _want_clients := 1

func _arg(name: String, def: int) -> int:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--" + name and i + 1 < args.size():
			return int(args[i + 1])
	return def

var _elapsed := 0.0
var _phase := 0
var _arena: Node3D
var _move_seen := false
var _tele5 := false
var _t_move := 0.0
var _sides_ready := false

func _ready() -> void:
	_want_clients = _arg("clients", 1)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, 4)
	assert(err == OK)
	multiplayer.multiplayer_peer = peer
	_arena = load("res://scenes/arena.tscn").instantiate()
	_arena.solo = false
	_arena.game_mode = "hero_arena"
	_arena.map_id = "twin_lanes"
	add_child(_arena)
	print("lan_host_game: hosting on port %d" % PORT)

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed > TIMEOUT:
		print("lan_host_game FAIL: timeout in phase %d" % _phase)
		get_tree().quit(1)
		return
	if _arena == null:
		return
	if not _tele5 and _elapsed > 5.0:
		_tele5 = true
		var parts: Array = []
		for id in _arena.units:
			var u: Node3D = _arena.units[id]
			if u.side == 0 and u.unit_type == "creep":
				parts.append(str(id) + "@" + str(u.position.round()))
		print("lan_host_game: t=5 side-0 creeps: " + ", ".join(parts))
	match _phase:
		0:
			# Wait until every client's side exists on host. Latch the result:
			# later disconnects (clients quit after passing) must not revert.
			if not _sides_ready:
				if _arena.peer_side.size() < _want_clients:
					return
				var all_ok := true
				for s in range(1, _want_clients + 1):
					var n := 0
					for id in _arena.units:
						var u: Node3D = _arena.units[id]
						if u.side == s:
							n += 1
					if n < 3:
						all_ok = false
				if not all_ok:
					return
				_sides_ready = true
				_phase = 1
				print("lan_host_game: %d client(s) connected, sides ready" % _want_clients)
		1:
			# Wait for the client's move order to land on one of its soldiers.
			if not _move_seen:
				for id in _arena.units:
					var u: Node3D = _arena.units[id]
					if u.side != 1 or u.unit_type != "soldier":
						continue
					if u._target.distance_to(ORDER_POINT) < 8.0:
						_move_seen = true
						break
				if not _move_seen:
					return
				# The host's own selection must stay untouched by the client's cmd.
				if not _arena.selected.is_empty():
					print("lan_host_game FAIL: host selection hijacked by client cmd (%d ids)" % _arena.selected.size())
					get_tree().quit(1)
					return
				_t_move = _elapsed
				print("lan_host_game: client cmd_move simulated, host selection intact")
				return
			# Move confirmed — wait for the client to quit, then verify the
			# dropped side was taken over by AI (match continues, no forfeit).
			if _arena.game_over:
				print("lan_host_game FAIL: game must not forfeit on a drop")
				get_tree().quit(1)
				return
			if _arena.peer_side.is_empty():
				if _arena._lan_ai_sides.has(1):
					print("lan_host_game PASS: cmd_move simulated + drop -> AI takeover")
					get_tree().quit(0)
					return
				if _elapsed - _t_move > 25.0:
					print("lan_host_game FAIL: drop not handled within 25 s")
					get_tree().quit(1)
					return
				return