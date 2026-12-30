extends CanvasLayer
## In-game playtest report channel (12-30, user idea): T opens the panel;
## type what you are seeing right now and Send captures the current frame +
## a telemetry ring-buffer slice and POSTs them to the report relay
## (tools/report_relay.py on the dev box), which wakes the dev chat with the
## snap paths — a mid-game reporting tool.
## The relay URL is machine-local config (user://frostbound_report.cfg),
## seeded by sync_to_laptop.sh — never hardcoded in the repo (public-leak
## rule: LAN IPs must not ride the public mirror).

const PANEL_W := 380.0

var open := false
var last_status := ""
var _input: LineEdit
var _status: Label
var _panel: Control
var _http: HTTPRequest
var _relay_url := ""

func _ready() -> void:
	layer = 50
	# The arena silently pauses the tree while the panel is open (the moment
	# is frozen for the capture); ALWAYS keeps the LineEdit + HTTPRequest alive
	# under the pause (INHERIT would freeze them; the WHEN_PAUSED-on-a-parent
	# trap is the reverse case).
	process_mode = CanvasLayer.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	# Anchored TOP_RIGHT with explicit negative offsets — zero offsets on an
	# anchored control place it off-screen (documented Godot trap).
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.offset_left = -PANEL_W - 12.0
	_panel.offset_right = -12.0
	_panel.offset_top = 44.0
	_panel.offset_bottom = 168.0
	_panel.visible = false
	add_child(_panel)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 6)
	_panel.add_child(box)
	var hint := Label.new()
	hint.text = "Playtest report — the game pauses while open, so the captured frame is the moment you saw. Send wakes the dev chat; Cancel/ESC resumes without sending."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	box.add_child(hint)
	_input = LineEdit.new()
	_input.placeholder_text = "e.g. gate lintel reads blocky here; units drift left"
	_input.text_submitted.connect(func(_t: String) -> void: send(_input.text))
	box.add_child(_input)
	var row := HBoxContainer.new()
	box.add_child(row)
	var send_btn := Button.new()
	send_btn.text = "Send"
	send_btn.pressed.connect(func() -> void: send(_input.text))
	row.add_child(send_btn)
	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.pressed.connect(_cancel)
	row.add_child(cancel_btn)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 12)
	row.add_child(_status)
	_http = HTTPRequest.new()
	add_child(_http)
	_http.request_completed.connect(_on_sent)
	# Hand-rolled cfg parse on purpose: Godot's ConfigFile rejects unquoted
	# http:// values ("Unexpected identifier"), and the seed is machine-local
	# text the user may edit by hand. Accepts url= with or without quotes.
	var f := FileAccess.open("user://frostbound_report.cfg", FileAccess.READ)
	if f != null:
		while not f.eof_reached():
			var line := f.get_line().strip_edges()
			if line.begins_with("url") and "=" in line:
				_relay_url = line.substr(line.find("=") + 1).strip_edges() \
						.trim_prefix('"').trim_suffix('"')

func toggle() -> void:
	open = not open
	_panel.visible = open
	if open:
		_input.grab_focus()
		if last_status != "":
			_status.text = last_status

func send(text: String) -> void:
	var t := text.strip_edges()
	if t == "":
		_status.text = "type something first"
		return
	if _relay_url == "":
		last_status = "relay not configured (user://frostbound_report.cfg)"
		_status.text = last_status
		return
	_status.text = "sending..."
	var arena := get_parent() as Node3D
	if arena == null or not arena.has_method("telemetry_dump"):
		_status.text = "no arena"
		return
	DirAccess.make_dir_recursive_absolute("user://reports")
	var shot := "user://reports/shot_%d.png" % int(Time.get_unix_time_from_system())
	var img := get_viewport().get_texture().get_image()
	img.save_png(shot)
	# The cfg may carry host-only (the seed does); the endpoint is /report.
	var url := _relay_url
	if not url.ends_with("/report"):
		url += "/report"
	var body := JSON.stringify({
			"text": t,
			"source": "playtest",
			"image_b64": _b64_file(shot),
			"telemetry": arena.telemetry_dump()})
	_http.request(url, PackedStringArray(), HTTPClient.METHOD_POST, body)

func _cancel() -> void:
	var arena := get_parent() as Node3D
	if arena != null and arena.has_method("_set_report_open"):
		arena._set_report_open(false)
	else:
		open = false
		_panel.visible = false

func _on_sent(result: int, code: int, _headers: PackedStringArray,
		_body: PackedByteArray) -> void:
	if code == 200:
		last_status = "sent — dev chat woken"
		# The moment is captured; resume and get the player back into the game.
		_cancel()
	else:
		last_status = "relay error %d" % code
		_status.text = last_status
	print("REPORT_SENT code=", code)

func _b64_file(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	# Godot 4.8: Marshalls.base64_encode does NOT exist (Godot-3 holdover) —
	# the 4.x API is raw_to_base64 (probe-verified on 4.8-stable).
	return Marshalls.raw_to_base64(f.get_buffer(f.get_length()))