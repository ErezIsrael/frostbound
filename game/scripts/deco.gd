extends Node3D
## Non-interactive scatter prop (grass tuft / rock). Pure decoration: no
## gameplay, no resources — placed by arena._scatter_props.

const Visuals := preload("res://scripts/visuals.gd")

var deco_key := "grass"
var _sway_phase := randf() * TAU

func _process(_delta: float) -> void:
	# Grass tufts shimmer a little in the wind.
	rotation.z = sin(Time.get_ticks_msec() / 1000.0 * 1.6 + _sway_phase) * 0.03

func setup(key: String, scale_var: float, tint := Color.WHITE) -> void:
	deco_key = key
	# Contact blob under chunky props (rocks/logs) — trees get one in tree.gd;
	# grass tufts are too small to need grounding.
	if key == "rock" or key == "log":
		var sh := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 1.0
		sh.mesh = sm
		var shm := StandardMaterial3D.new()
		shm.albedo_color = Color(0, 0, 0, 0.40)
		shm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sh.material_override = shm
		sh.scale = Vector3(1.1, 0.05, 0.9)
		sh.position = Vector3(0, 0.03, 0)
		add_child(sh)
	var spr := Visuals.deco_sprite(key)
	if spr != null:
		add_child(spr)
		spr.scale *= scale_var
		spr.modulate = tint
		return
	# No art: tiny placeholder box so scatter still reads.
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.5, 0.3, 0.5)
	mi.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.42, 0.4)
	mi.material_override = mat
	mi.position = Vector3(0, 0.15, 0)
	add_child(mi)
	scale = Vector3.ONE * scale_var