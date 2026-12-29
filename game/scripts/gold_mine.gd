extends Node3D
## Gold mine: infinite gold source (classic RTS style).

const Visuals := preload("res://scripts/visuals.gd")

var resource_id := -1
var resource_type := "gold"
var amount := 999999  # effectively infinite

func _ready() -> void:
	var spr := Visuals.unit_sprite("mine")
	if spr != null:
		add_child(spr)
		return
	var rock := MeshInstance3D.new()
	var dod := BoxMesh.new()
	dod.size = Vector3(3, 2, 3)
	rock.mesh = dod
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.45, 0.4, 0.35)
	rock.material_override = rmat
	rock.position = Vector3(0, 1.0, 0)
	add_child(rock)

	var vein := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.2, 1.2, 1.2)
	vein.mesh = box
	var vmat := StandardMaterial3D.new()
	vmat.albedo_color = Color(0.9, 0.75, 0.1)
	vmat.metallic = 0.8
	vein.material_override = vmat
	vein.position = Vector3(0, 2.3, 0)
	add_child(vein)

func harvest(max_amount: int) -> int:
	return max_amount