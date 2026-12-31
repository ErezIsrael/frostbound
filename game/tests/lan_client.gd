extends Node
## Headless smoke test, client half: joins the ENet server on loopback.
## Run: godot --headless res://tests/lan_client.tscn   (exits when connected)

var _client: ENetMultiplayerPeer
var _elapsed := 0.0

func _ready() -> void:
	_client = ENetMultiplayerPeer.new()
	var err := _client.create_client("127.0.0.1", 7799)
	assert(err == OK)
	multiplayer.multiplayer_peer = _client
	multiplayer.connected_to_server.connect(_pass)
	multiplayer.connection_failed.connect(_fail)

func _pass() -> void:
	print("LAN smoke test PASS: client connected to host on port 7799")
	# Linger before quitting: a client that exits immediately after
	# connecting can have its peer dropped inside the host's poll
	# interval (ENet removes peers that disconnect within the same
	# service batch), which makes the host's peer_connected event
	# invisible and the pair looks like a host timeout.
	await get_tree().create_timer(1.5).timeout
	get_tree().quit(0)

func _fail() -> void:
	print("LAN smoke test FAIL: connection_failed")
	get_tree().quit(1)

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed > 10.0:
		print("LAN smoke test FAIL: timeout")
		get_tree().quit(1)