extends Node
## Headless test: the procedural sound system (autoload "Sound").

var _ok := true
var _got_mute_signal := false

func _fail(msg: String) -> void:
	_ok = false
	print("SOUND TEST FAIL: ", msg)

func _on_mute(_m: bool) -> void:
	_got_mute_signal = true

func _ready() -> void:
	# 1) Every SFX was synthesized into a non-empty 16-bit WAV.
	for name in ["click", "hit", "hit_heavy", "swing", "cast_frost", "cast_storm", \
			"death", "building_down", "gold", "buy", "ping", "error", "victory", "defeat"]:
		if not Sound._streams.has(name):
			_fail("missing stream: " + name)
		else:
			var w: AudioStreamWAV = Sound._streams[name]
			if w.data.is_empty():
				_fail("empty wav data: " + name)
	print("  streams: ", Sound._streams.size(), " synthesized")

	# 2) play() must not crash (headless audio may use a dummy driver).
	for name in ["click", "hit", "hit_heavy", "swing", "death", "gold", "ping", \
			"victory", "cast_frost", "cast_storm"]:
		Sound.play(name)
	Sound.play("hit", -6.0, 1.1, 0.0)
	print("  play() ok")

	# 3) Mute toggles the SFX bus and emits mute_changed.
	Sound.set_muted(false)
	_got_mute_signal = false
	Sound.mute_changed.connect(_on_mute)
	Sound.set_muted(true)
	if not Sound.muted:
		_fail("set_muted(true) should set muted")
	if not _got_mute_signal:
		_fail("mute_changed should emit on mute")
	var bus := AudioServer.get_bus_index("SFX")
	if bus != -1 and not AudioServer.is_bus_mute(bus):
		_fail("SFX bus should be muted")
	Sound.set_muted(false)
	if Sound.muted:
		_fail("set_muted(false) should unmute")
	if bus != -1 and AudioServer.is_bus_mute(bus):
		_fail("SFX bus should be unmuted")
	print("  mute toggle ok")

	# 4) The mute choice persists to user://.
	Sound.set_muted(true)
	var cfg := ConfigFile.new()
	if cfg.load(Sound.SAVE_PATH) != OK:
		_fail("mute setting should persist to user://")
	elif not bool(cfg.get_value("sound", "muted", false)):
		_fail("persisted muted should be true")
	Sound.set_muted(false)
	print("  persistence ok")

	# P5: ambience theme layer + synthesized chirp stream.
	if not Sound._streams.has("chirp"):
		_fail("chirp stream missing")
	Sound.set_ambience_theme("summer")
	if Sound._amb_theme != "summer":
		_fail("ambience theme not applied")
	await get_tree().create_timer(0.5).timeout
	Sound.set_ambience_theme("winter")

	_finish()

func _finish() -> void:
	print("SOUND TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)