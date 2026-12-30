extends Node
## Headless test: procedural ambient music layer (synth loop, idempotent
## start/stop, mute covers the music bus).

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("MUSIC TEST FAIL: ", msg)

func _ready() -> void:
	if not Sound._streams.has("music"):
		_fail("music stream missing")
		print("MUSIC TEST ", "PASS" if _ok else "FAIL")
		get_tree().quit(0 if _ok else 1)
		return
	var w: AudioStreamWAV = Sound._streams["music"]
	if w.loop_mode != AudioStreamWAV.LOOP_FORWARD:
		_fail("music loop should loop forward")
	var dur := float(w.data.size()) / 2.0 / Sound.SR   # 16-bit mono
	if dur < 10.0 or dur > 40.0:
		_fail("music loop duration out of range: %.1f s" % dur)
	# Non-silent: peak amplitude check on a sample window.
	var peak := 0.0
	for i in range(0, w.data.size() - 1, 997):
		peak = maxf(peak, absf(float(w.data.decode_s16(i)) / 32000.0))
	if peak < 0.1:
		_fail("music loop looks silent (peak %.3f)" % peak)

	Sound.start_music()
	if Sound._music_player == null:
		_fail("start_music should create a player")
	Sound.start_music()   # idempotent
	if Sound._music_player == null:
		_fail("second start_music broke the player")

	Sound.set_muted(true)
	if not AudioServer.is_bus_mute(Sound._bus):
		_fail("mute should mute the SFX bus (music lives there)")
	Sound.set_muted(false)
	if AudioServer.is_bus_mute(Sound._bus):
		_fail("unmute should restore the SFX bus")

	Sound.stop_music()
	if Sound._music_player != null:
		_fail("stop_music should clear the player")

	print("MUSIC TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)