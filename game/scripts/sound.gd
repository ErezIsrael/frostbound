extends Node
## Trialground procedural sound system — autoload singleton "Sound".
##
## Every SFX is synthesized at runtime as 16-bit PCM (AudioStreamWAV); there are
## no external audio assets, so the stack stays fully open-source. Press M
## anywhere to mute/unmute — the choice is persisted to
## user://frostbound_sound.cfg.
##
## All players share a dedicated "SFX" bus (routed to Master) so muting SFX never
## touches anything else, and a small round-robin pool caps polyphony.

signal mute_changed(is_muted: bool)

const SR := 22050
const SAVE_PATH := "user://frostbound_sound.cfg"
const POOL_SIZE := 14

var muted := false

var _streams := {}
var _players: Array = []
var _next_player := 0
var _bus := -1
var _last_play := {}
# Audio polish (advisor): a dedicated Music bus so combat can duck it and the
# F11 panel can set per-bus volumes; small pitch jitter avoids robot-gun SFX.
var _music_bus := -1
var _duck := 0.0
var _sfx_user_db := 0.0
var _music_user_db := 0.0
const COMBAT_SFX := ["hit", "hit_heavy", "swing", "death", "building_down"]
var _amb_player: AudioStreamPlayer   # dedicated looping ambience (not pooled)
var _amb_theme := "winter"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_bus()
	_build_streams()
	_build_pool()
	_load_muted()
	_apply_mute()

# ---------------------------------------------------------------- bus / pool

func _build_bus() -> void:
	_bus = AudioServer.get_bus_index("SFX")
	if _bus == -1:
		_bus = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(_bus, "SFX")
		AudioServer.set_bus_send(_bus, "Master")
	_music_bus = AudioServer.get_bus_index("Music")
	if _music_bus == -1:
		_music_bus = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(_music_bus, "Music")
		AudioServer.set_bus_send(_music_bus, "Master")
	_apply_bus_vols()

func _process(delta: float) -> void:
	# Duck envelope decays back to full music after a combat hit.
	if _duck > 0.0:
		_duck = maxf(0.0, _duck - delta * 2.0)
		_apply_bus_vols()

func _apply_bus_vols() -> void:
	if _bus != -1:
		AudioServer.set_bus_volume_db(_bus, _sfx_user_db)
	if _music_bus != -1:
		AudioServer.set_bus_volume_db(_music_bus, _music_user_db - 6.0 * _duck)

func set_sfx_volume(db: float) -> void:
	_sfx_user_db = db
	_apply_bus_vols()

func set_music_volume(db: float) -> void:
	_music_user_db = db
	_apply_bus_vols()

func _build_pool() -> void:
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)

func play(sfx: String, vol_db := 0.0, pitch := 1.0, throttle := 0.0) -> void:
	if muted or _players.is_empty() or not _streams.has(sfx):
		return
	if throttle > 0.0:
		var now := Time.get_ticks_msec() / 1000.0
		if _last_play.has(sfx) and now - float(_last_play[sfx]) < throttle:
			return
		_last_play[sfx] = now
	var p: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = _streams[sfx]
	p.volume_db = vol_db
	# Subtle per-play pitch jitter so repeated impacts don't sound identical.
	p.pitch_scale = pitch * randf_range(0.97, 1.03)
	p.play()
	if sfx in COMBAT_SFX:
		_duck = 1.0

# ---------------------------------------------------------------- ambience

func start_ambience(vol_db := -19.0) -> void:
	if _amb_player != null or not _streams.has("wind"):
		return
	_amb_player = AudioStreamPlayer.new()
	_amb_player.bus = "SFX"
	_amb_player.stream = _streams["wind"]
	_amb_player.volume_db = vol_db
	add_child(_amb_player)
	_amb_player.play()

# Theme layer (P5): summer dips the wind bed. The bird song is no longer a
# global ambience layer (user 12-26: "annoying") — it lives at the wild-site
# bird and chirps only near it (arena._bird_chirp).
func set_ambience_theme(theme: String) -> void:
	_amb_theme = theme
	if _amb_player != null:
		_amb_player.volume_db = -26.0 if theme == "summer" else -19.0

func stop_ambience() -> void:
	if _amb_player != null:
		_amb_player.queue_free()
		_amb_player = null

# Bright synthesized bird/insect chirp (summer ambience layer).
func _chirp() -> PackedFloat32Array:
	var n := int(0.22 * SR)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / SR
		var f := 2500.0 + 800.0 * sin(t * 42.0) + 1200.0 * t / 0.22
		phase += TAU * f / SR
		var env := minf(t / 0.01, 1.0) * exp(-t * 9.0)
		out[i] = sin(phase) * env * 0.5
	return out

# ---------------------------------------------------------------- music

var _music_player: AudioStreamPlayer

func start_music(vol_db := -13.0) -> void:
	if _music_player != null or not _streams.has("music"):
		return
	_music_player = AudioStreamPlayer.new()
	_music_player.bus = "Music"
	_music_player.stream = _streams["music"]
	_music_player.volume_db = vol_db
	add_child(_music_player)
	_music_player.play()

func stop_music() -> void:
	if _music_player != null:
		_music_player.queue_free()
		_music_player = null

# Seamless 20 s ambient loop: four 5 s chords (i-VI-III-VII in A minor) as
# detuned sine pads with envelopes that reach zero at every chord boundary
# (seamless wrap), plus a soft bell motif mid-chord that decays to silence
# before the boundary. Pure synthesis — no external audio assets.
func _synth_music() -> PackedFloat32Array:
	var chord_dur := 5.0
	var n := int(chord_dur * 4.0 * SR)
	var out := PackedFloat32Array()
	out.resize(n)
	var chords := [
		[220.00, 261.63, 329.63],   # Am
		[174.61, 220.00, 261.63],   # F
		[261.63, 329.63, 392.00],   # C
		[196.00, 246.94, 293.66],   # G
	]
	for ci in 4:
		var notes: Array = chords[ci]
		var t0 := int(ci * chord_dur * SR)
		for si in notes.size():
			var f: float = float(notes[si])
			var ph_a := 0.0
			var ph_b := 0.0
			var inc_a := TAU * f / SR
			var inc_b := TAU * f * 1.006 / SR
			for k in int(chord_dur * SR):
				ph_a += inc_a
				ph_b += inc_b
				var env := _chord_env(float(k) / SR, chord_dur)
				out[t0 + k] += (sin(ph_a) * 0.5 + sin(ph_b) * 0.5) * env * 0.10
		# Bell motif: chord root an octave up, from mid-chord, decaying to
		# silence (with a 0.3 s tail fade) before the chord boundary.
		var bf := float(notes[0]) * 2.0
		var bell_start := t0 + int(chord_dur * 0.5 * SR)
		var ph := 0.0
		var inc := TAU * bf / SR
		for k in int(2.4 * SR):
			ph += inc
			var t := float(k) / SR
			var env := minf(t / 0.02, 1.0) * exp(-t * 1.7) \
					* minf((2.4 - t) / 0.3, 1.0)
			var idx := bell_start + k
			if idx < n:
				out[idx] += sin(ph) * env * 0.05
	var peak := 0.001
	for i in n:
		peak = maxf(peak, absf(out[i]))
	var g := 0.7 / peak
	for i in n:
		out[i] *= g
	return out

func _chord_env(t: float, dur: float) -> float:
	var a := 1.2
	if t < a:
		return t / a
	if t > dur - a:
		return maxf(0.0, (dur - t) / a)
	return 1.0

# ---------------------------------------------------------------- mute

func toggle_mute() -> void:
	set_muted(not muted)

func set_muted(value: bool) -> void:
	if muted == value:
		return
	muted = value
	_apply_mute()
	_save_muted()
	mute_changed.emit(muted)

func _apply_mute() -> void:
	if _bus != -1:
		AudioServer.set_bus_mute(_bus, muted)

func _load_muted() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		muted = bool(cfg.get_value("sound", "muted", false))

func _save_muted() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("sound", "muted", muted)
	cfg.save(SAVE_PATH)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_M:
		toggle_mute()
		get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- synthesis

func _build_streams() -> void:
	_streams["click"] = _to_wav(_blip(880.0, 0.07, false))
	_streams["hit"] = _to_wav(_impact(0.09, false))
	_streams["hit_heavy"] = _to_wav(_impact(0.15, true))
	_streams["swing"] = _to_wav(_swing(0.12))
	_streams["cast_frost"] = _to_wav(_shimmer(700.0, 1500.0, 0.28))
	_streams["cast_storm"] = _to_wav(_storm(0.32))
	# Kill tail (backlog 12-27 evening #3): the glide followed by a short
	# decaying dust tail — appended, not overlaid, so the kill lingers.
	var dl := _glide(380.0, 110.0, 0.32)
	var dtail := _death_tail(0.28)
	var dmixed := PackedFloat32Array()
	dmixed.resize(dl.size() + dtail.size())
	for i in dl.size():
		dmixed[i] = dl[i]
	for i in dtail.size():
		dmixed[dl.size() + i] = dtail[i]
	_streams["death"] = _to_wav(dmixed)
	_streams["building_down"] = _to_wav(_boom(0.55))
	_streams["gold"] = _to_wav(_chime([1180.0, 1570.0], 0.14))
	_streams["buy"] = _to_wav(_chime([880.0, 1320.0], 0.16))
	_streams["ping"] = _to_wav(_chime([1560.0, 2093.0], 0.10))
	_streams["error"] = _to_wav(_blip(150.0, 0.16, true))
	_streams["victory"] = _to_wav(_arp([523.0, 659.0, 784.0, 1047.0], 0.14))
	_streams["defeat"] = _to_wav(_arp([392.0, 330.0, 262.0, 196.0], 0.18))
	# 12-24 overhaul: combat + spell feedback sounds.
	var th := _thud(0.16)
	var cl := _clang(0.12)
	var mixed := PackedFloat32Array()
	mixed.resize(th.size())
	for i in th.size():
		mixed[i] = th[i] + (cl[i] if i < cl.size() else 0.0)
	_streams["building_hit"] = _to_wav(mixed)
	_streams["shield"] = _to_wav(_shimmer(1250.0, 480.0, 0.3))
	_streams["heal"] = _to_wav(_chime([660.0, 880.0, 1100.0], 0.24))
	_streams["levelup"] = _to_wav(_arp([523.0, 659.0, 784.0, 1047.0, 1319.0], 0.09))
	var wind := _to_wav(_wind(3.0))
	wind.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wind.loop_end = wind.data.size() / 2
	_streams["wind"] = wind
	var music := _to_wav(_synth_music())
	music.loop_mode = AudioStreamWAV.LOOP_FORWARD
	music.loop_end = music.data.size()
	_streams["music"] = music
	_streams["chirp"] = _to_wav(_chirp())

func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = false
	var n := samples.size()
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	w.data = bytes
	return w

# Envelope: linear attack, exponential decay, tail fade to zero (no clicks).
func _env(t: float, dur: float, attack: float, decay: float) -> float:
	if t < attack:
		return t / attack
	var e := exp(-(t - attack) * decay)
	var tail := (dur - t) / (dur * 0.12)
	return e * clampf(tail, 0.0, 1.0)

func _blip(freq: float, dur: float, square: bool) -> PackedFloat32Array:
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / SR
		var s := sin(TAU * freq * t)
		if square:
			s = signf(s) * 0.55
		out[i] = s * _env(t, dur, 0.004, 22.0) * 0.5
	return out

func _thud(dur: float) -> PackedFloat32Array:
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	for i in n:
		var t := float(i) / SR
		y += 0.25 * (randf_range(-1.0, 1.0) - y)
		out[i] = y * _env(t, dur, 0.002, 26.0) * 0.9
	return out

func _shimmer(f0: float, f1: float, dur: float) -> PackedFloat32Array:
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / SR
		var freq := lerpf(f0, f1, t / dur)
		var s := sin(TAU * freq * t) * 0.6 + sin(TAU * freq * 2.0 * t) * 0.25
		out[i] = s * _env(t, dur, 0.02, 6.0) * 0.5
	return out

func _storm(dur: float) -> PackedFloat32Array:
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	for i in n:
		var t := float(i) / SR
		y += 0.08 * (randf_range(-1.0, 1.0) - y)
		var crackle := 0.0
		if randf() < 0.03:
			crackle = randf_range(-0.5, 0.5)
		out[i] = (y * 1.3 + crackle) * _env(t, dur, 0.01, 8.0) * 0.6
	return out

func _glide(f0: float, f1: float, dur: float) -> PackedFloat32Array:
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / SR
		var freq := lerpf(f0, f1, t / dur)
		phase += TAU * freq / SR
		out[i] = sin(phase) * _env(t, dur, 0.01, 7.0) * 0.5
	return out

func _boom(dur: float) -> PackedFloat32Array:
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	for i in n:
		var t := float(i) / SR
		y += 0.15 * (randf_range(-1.0, 1.0) - y)
		var low := sin(TAU * 55.0 * t) * 0.5
		out[i] = (y + low) * _env(t, dur, 0.005, 5.0) * 0.8
	return out

## Combat-impact layering (backlog 12-27 evening #3): the swing whoosh is a
## separate stream from the impact; impacts are three-band (low thump / mid
## body / high click) and the heavy variant deepens + lengthens the low band.
func _swing(dur: float) -> PackedFloat32Array:
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	for i in n:
		var t := float(i) / SR
		y += 0.35 * (randf_range(-1.0, 1.0) - y)
		var sweep := lerpf(1.0, 0.35, t / dur)
		out[i] = y * sweep * _env(t, dur, 0.03, 18.0) * 0.35
	return out

func _impact(dur: float, heavy: bool) -> PackedFloat32Array:
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var y_mid := 0.0
	for i in n:
		var t := float(i) / SR
		var noise := randf_range(-1.0, 1.0)
		# LOW band: sine thump — heavy = deeper, louder, slower decay.
		var f_low := 62.0 if heavy else 105.0
		var low := sin(TAU * f_low * t) * (0.85 if heavy else 0.4) \
				* _env(t, dur, 0.002, 14.0 if heavy else 30.0)
		# MID band: low-passed noise body.
		y_mid += 0.2 * (noise - y_mid)
		var mid := y_mid * _env(t, dur, 0.002, 22.0) * 0.8
		# HIGH band: short bright click.
		var high := noise * _env(t, dur, 0.001, 90.0) * 0.25
		out[i] = low + mid + high
	return out

func _death_tail(dur: float) -> PackedFloat32Array:
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	for i in n:
		var t := float(i) / SR
		y += 0.12 * (randf_range(-1.0, 1.0) - y)
		out[i] = y * _env(t, dur, 0.01, 12.0) * 0.5
	return out

func _clang(dur: float) -> PackedFloat32Array:
	# Metallic impact: decaying inharmonic partials.
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / SR
		var s := sin(TAU * 620.0 * t) * 0.5 + sin(TAU * 933.0 * t) * 0.3 \
			+ sin(TAU * 1247.0 * t) * 0.2
		out[i] = s * _env(t, dur, 0.002, 16.0) * 0.45
	return out

func _wind(dur: float) -> PackedFloat32Array:
	# Seamless-ish looping gust: low-passed noise under a full-cycle envelope.
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	var y2 := 0.0
	for i in n:
		var t := float(i) / SR
		y += 0.02 * (randf_range(-1.0, 1.0) - y)
		y2 += 0.004 * (y - y2)
		var gust := 0.55 + 0.45 * sin(TAU * t / dur)
		out[i] = y2 * 1.6 * gust
	return out

func _chime(freqs: Array, dur: float) -> PackedFloat32Array:
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var per := dur / float(freqs.size())
	for i in n:
		var t := float(i) / SR
		var idx := clampi(int(t / per), 0, freqs.size() - 1)
		var lt := t - float(idx) * per
		out[i] = sin(TAU * float(freqs[idx]) * lt) * _env(lt, per, 0.004, 20.0) * 0.45
	return out

func _arp(freqs: Array, note_dur: float) -> PackedFloat32Array:
	var total := note_dur * float(freqs.size())
	var n := int(SR * total)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / SR
		var idx := clampi(int(t / note_dur), 0, freqs.size() - 1)
		var lt := t - float(idx) * note_dur
		var freq := float(freqs[idx])
		var s := sin(TAU * freq * lt) + 0.3 * sin(TAU * freq * 2.0 * lt)
		out[i] = s * _env(lt, note_dur, 0.005, 6.0) * 0.4
	return out