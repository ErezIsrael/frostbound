extends Node
## Headless smoke test, host half: creates an ENet server and waits for a client.
## Run: godot --headless res://tests/lan_host.tscn   (exits when client connects)

var _server: ENetMultiplayerPeer
var _elapsed := 0.0

func _ready() -> void:
	_server = ENetMultiplayerPeer.new()
	var err := _server.create_server(7799, 4)
	assert(err == OK)
	multiplayer.multiplayer_peer = _server
	multiplayer.peer_connected.connect(_pass)

func _pass(_id: int) -> void:
	print("LAN smoke test PASS: host accepted a client on port 7799")
	get_tree().quit(0)

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed > 10.0:
		print("LAN smoke test FAIL: timeout waiting for client")
		get_tree().quit(1)