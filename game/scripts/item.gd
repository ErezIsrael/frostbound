extends Node3D
## A ground item dropped by a cleared creep camp. Heroes pick it up by
## walking near it; effects are applied to the hero's stats.

const Visuals := preload("res://scripts/visuals.gd")

var item_name := "Item"
var effects := {}   # e.g. {"damage": 2} | {"armor": 2} | {"max_hp": 100} | {"speed": 0.8}

func setup(i_name: String, i_effects: Dictionary) -> void:
	item_name = i_name
	effects = i_effects
	var spr := Visuals.item_sprite(item_name)
	if spr != null:
		add_child(spr)
		spr.position.y += 0.25  # float slightly above the ground
		return
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.4
	sphere.height = 0.8
	mesh.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.8, 0.15)
	mat.metallic = 0.7
	mat.roughness = 0.3
	mesh.material_override = mat
	mesh.position = Vector3(0, 0.7, 0)
	add_child(mesh)