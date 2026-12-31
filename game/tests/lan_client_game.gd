extends Node
## Real two-process LAN test — CLIENT half.
## Joins the host arena (tests/lan_host_game.tscn on 127.0.0.1:7791), then
## verifies client-side expectations:
##   1. assigned side 1, world replicated (own + enemy units, both town halls),
##   2. hero kit replicated (visuals/HUD depend on it),
##   3. economy replicates (passive trickle grows gold past the start value),
##   4. host-simulated creeps move on this machine via transform replication,
##   5. sends a cmd_move for one of its soldiers (host verifies the rest).
## Run: godot --headless res://tests/lan_client_game.tscn   (exit 0 = PASS)

const HOST_IP := "127.0.0.1"
const PORT := 7791
const TIMEOUT := 45.0
const ORDER_POINT := Vector3(0, 0, 70)

var _elapsed := 0.0
var _joined := false
var _arena: Node3D
var _side := 1
var _kit := "orr"
var _ok_world := false
var _ok_side := false
var _ok_fog := false
var _ok_kit := false
var _ok_gold := false
var _move_sent := false
var _soldier_id := -1
var _creep_a := {}        # uid -> position snapshot at t+5
var _creep_snap_done := false
var _ok_creeps := false

func _arg(name: String, def: int) -> int:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--" + name and i + 1 < args.size():
			return int(args[i + 1])
	return def

func _arg_str(name: String, def: String) -> String:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--" + name and i + 1 < args.size():
			return args[i + 1]
	return def

func _ready() -> void:
	_side = _arg("side", 1)
	_kit = _arg_str("kit", "orr" if _side == 1 else "ninth")
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(HOST_IP, PORT)
	assert(err == OK)
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)

func _on_failed() -> void:
	print("lan_client_game FAIL: connection failed")
	get_tree().quit(1)

func _on_connected() -> void:
	_arena = load("res://scenes/arena.tscn").instantiate()
	_arena.solo = false
	_arena.game_mode = "hero_arena"
	_arena.map_id = "twin_lanes"
	_arena.hero_choice = _kit   # sent to the host via request_setup
	add_child(_arena)
	_joined = true
	print("lan_client_game: joined host")

func _process(delta: float) -> void:
	_elapsed += delta
	if not _joined:
		if _elapsed > 15.0:
			print("lan_client_game FAIL: never connected")
			get_tree().quit(1)
		return
	if _elapsed > TIMEOUT:
		print("lan_client_game FAIL: timeout; world=%s side=%s kit=%s gold=%s creeps=%s move_sent=%s" \
				% [_ok_world, _ok_side, _ok_kit, _ok_gold, _ok_creeps, _move_sent])
		get_tree().quit(1)
		return
	if _arena == null:
		return

	# t+2: side assignment + replicated world.
	if not _ok_world and _elapsed > 2.0:
		_ok_side = _arena.my_side == _side
		var own := 0
		var enemy := 0
		var halls := 0
		for id in _arena.units:
			var u: Node3D = _arena.units[id]
			if u.side == _side:
				own += 1
			elif u.side >= 0:
				enemy += 1
		for bid in _arena.buildings:
			var b: Node3D = _arena.buildings[bid]
			if b.kind == "townhall":
				halls += 1
		_ok_world = own >= 3 and enemy >= 3 and halls >= 2
		_ok_fog = _arena.fog_enabled
		print("lan_client_game: t=2 world check side=%d own=%d enemy=%d halls=%d" \
				% [_arena.my_side, own, enemy, halls])

	# t+3: hero kit replicated + fire the move command at the host.
	if not _move_sent and _elapsed > 3.0 and _ok_world:
		for id in _arena.units:
			var u: Node3D = _arena.units[id]
			if u.side == _side and u.unit_type == "hero":
				_ok_kit = u.hero_kit == _kit
				print("lan_client_game: hero kit = '%s' (wanted %s)" % [u.hero_kit, _kit])
			elif u.side == _side and u.unit_type == "soldier" and _soldier_id < 0:
				_soldier_id = int(id)
		if _soldier_id >= 0:
			_move_sent = true
			_arena.rpc_id(1, "cmd_move", [_soldier_id], ORDER_POINT)
			print("lan_client_game: sent cmd_move soldier %d -> %s" % [_soldier_id, ORDER_POINT])

	# t+5: snapshot side-0 creep positions (lane creeps march; camps are neutral).
	if not _creep_snap_done and _elapsed > 4.0:
		_creep_snap_done = true
		for id in _arena.units:
			var u: Node3D = _arena.units[id]
			if u.side == 0 and u.unit_type == "creep":
				_creep_a[int(id)] = u.position
		print("lan_client_game: t=5 creep snapshot: %s" % _creep_a)

	# t+6: economy replication (passive trickle: +1 gold/s past the 500 start).
	if not _ok_gold and _elapsed > 6.0:
		var gold := int(_arena.economy.get(_side, {}).get("gold", 0))
		_ok_gold = gold > 500
		print("lan_client_game: t=6 side-1 gold = %d" % gold)

	# t+7: the 3 side-0 lane creeps must have moved (host simulates,
		# client receives transforms). Camp creeps are side -2, so every
		# side-0 creep here is a marching lane creep.
	if not _ok_creeps and _creep_snap_done and _elapsed > 6.0:
		var moved := 0
		var total := 0
		for uid in _creep_a:
			total += 1
			var u: Node3D = _arena.units.get(uid)
			if u != null and u.position.distance_to(_creep_a[uid]) > 0.5:
				moved += 1
		_ok_creeps = moved >= 3
		print("lan_client_game: creep replication %d/%d moved" % [moved, total])
		for uid in _creep_a:
			var u2: Node3D = _arena.units.get(uid)
			print("lan_client_game:   creep %d: %s -> %s" % [uid, _creep_a[uid], u2.position if u2 != null else null])

	if _ok_world and _ok_side and _ok_fog and _ok_kit and _ok_gold and _ok_creeps and _move_sent \
			and _elapsed > 10.0:
		print("lan_client_game PASS: world+side+kit+economy+replication verified, cmd sent")
		get_tree().quit(0)