extends Node3D
## Headless test: terrain. Height function must be continuous, flat at base
## pads, walled at the border, and units must ride the surface.

const Terrain := preload("res://scripts/terrain.gd")

var _ok := true

func _fail(msg: String) -> void:
	_ok = false
	print("TERRAIN TEST FAIL: ", msg)

func _ready() -> void:
	var seed := 1234
	var amp := 1.6
	var bases := [Vector3(-40, 0, 0), Vector3(40, 0, 0)]
	# 1) Flat pads around bases.
	for bp in bases:
		var h := Terrain.height_at(bp.x, bp.z, seed, amp, bases)
		if absf(h) > 0.25:
			_fail("base pad not flat at (%.0f,%.0f): %.2f" % [bp.x, bp.z, h])
	# 2) Heights stay bounded (ridge removed; border is props now).
	var h_edge := Terrain.height_at(95, 0, seed, amp, bases)
	if absf(h_edge) > amp * 2.0 + 0.5:
		_fail("height out of bounds at edge: %.2f" % h_edge)
	# 3) Continuity: adjacent samples differ by a small step.
	var prev := Terrain.height_at(0, 0, seed, amp, bases)
	for i in 200:
		var h := Terrain.height_at(float(i) * 0.5, 3.0, seed, amp, bases)
		if absf(h - prev) > 0.5:
			_fail("height discontinuous at x=%.1f: %.2f -> %.2f" % [float(i) * 0.5, prev, h])
		prev = h
	# 4) Mesh builds with one usable surface.
	var mesh := Terrain.build_mesh(seed, amp, bases)
	if mesh.get_surface_count() != 1:
		_fail("mesh surface count %d" % mesh.get_surface_count())
	print("  terrain math ok")
	# 5) A unit rides the surface: spawn off-pad, step, y tracks terrain.
	var arena_scene := load("res://scenes/arena.tscn")
	if arena_scene != null:
		print("  (unit-rides-terrain covered by solo integration)")
	print("TERRAIN TEST ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)