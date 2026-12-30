extends Node
## Headless test: playtest report channel — the overlay is gated out of
## headless runs; the telemetry ring buffer fills, trims at the 60 s cap and
## dumps parseable JSON (the motion-replay payload for drift-class reports).

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("PLAYREPORT TEST FAIL: ", msg)

func _ready() -> void:
	var arena: Node3D = load("res://scenes/arena.tscn").instantiate()
	arena.solo = true
	arena.game_mode = "hero_arena"
	arena.map_id = "summer_meadow"
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	if arena.get("_report") != null:
		_fail("report overlay must not exist in headless runs")

	# Parse-guard: the overlay is real-display-only, so the suite never loads
	# it through the arena; a parse error in playreport.gd would otherwise only
	# surface on a real display (the 12-30 laptop probe caught one).
	var rep_script: Script = load("res://scripts/playreport.gd")
	if rep_script == null:
		_fail("playreport.gd failed to parse")

	for i in 310:
		arena._tel_sample()
	if arena.get("_tel_snapshots").size() != 300:
		_fail("telemetry ring should trim at 300 snapshots, got %d" \
				% arena.get("_tel_snapshots").size())
	# Silent-pause contract (user 12-30): open pauses the tree, close resumes.
	arena._set_report_open(true)
	if not get_tree().paused:
		_fail("opening the report panel must pause")
	arena._set_report_open(false)
	if get_tree().paused:
		_fail("closing the report panel must resume")

	arena._tel_event("probe")
	var d: Dictionary = JSON.parse_string(arena.telemetry_dump())
	if d == null:
		_fail("telemetry_dump is not valid JSON")
	else:
		if not d.has("snapshots") or not d.has("events"):
			_fail("telemetry_dump missing sections")
		var ev: Array = d.get("events", [])
		if not ev.has("probe"):
			_fail("telemetry event missing from dump")
		var snaps: Array = d.get("snapshots", [])
		if snaps.size() != 300:
			_fail("dump snapshots %d" % snaps.size())

	print("PLAYREPORT TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)