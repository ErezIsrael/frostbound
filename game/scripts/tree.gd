extends Node3D
## Harvestable tree: gives lumber until depleted, then disappears.

const Visuals := preload("res://scripts/visuals.gd")

var resource_id := -1
var resource_type := "lumber"
var amount := 100
var _sway_phase := randf() * TAU
var theme_tint := Color.WHITE   # P12: summer foliage tint (set before add_child)

func _process(_delta: float) -> void:
	# Gentle wind sway so foliage never reads as a static card.
	rotation.z = sin(Time.get_ticks_msec() / 1000.0 * 1.1 + _sway_phase) * 0.02

func _ready() -> void:
	var spr := Visuals.unit_sprite("tree")
	if spr != null:
		if theme_tint != Color.WHITE:
			spr.modulate = theme_tint
		add_child(spr)
		_add_contact_blob()   # after the sprite: tests pin child(0) = sprite
		return
	var trunk := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.25
	cyl.bottom_radius = 0.35
	cyl.height = 2.0
	trunk.mesh = cyl
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(0.35, 0.22, 0.1)
	trunk.material_override = tmat
	trunk.position = Vector3(0, 1.0, 0)
	add_child(trunk)

	var leaves := MeshInstance3D.new()
	var ico := SphereMesh.new()
	ico.radius = 1.4
	ico.height = 2.4
	leaves.mesh = ico
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(0.1, 0.4, 0.12)
	leaves.material_override = lmat
	leaves.position = Vector3(0, 2.8, 0)
	add_child(leaves)
	_add_contact_blob()

## Contact shadow (in-game report 12-30: "the shadow of the woods is weird,
## should be the shape of the wood"): the tree's own sprite silhouette laid
## flat on the ground, tinted dark — the old generic ellipse read as a stray
## blob. Procedural fallback trees keep the ellipse blob.
func _add_contact_blob() -> void:
	var spr := get_child(0) as Sprite3D
	if spr != null and spr.texture != null:
		var sh := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(2.6, 2.6)
		sh.mesh = q
		var shm := StandardMaterial3D.new()
		shm.albedo_texture = spr.texture
		shm.albedo_color = Color(0, 0, 0, 0.42)
		shm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		shm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sh.material_override = shm
		sh.rotation = Vector3(-PI / 2.0, 0, 0)
		sh.position = Vector3(0, 0.03, 0)
		add_child(sh)
		return
	var sh2 := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sh2.mesh = sm
	var shm2 := StandardMaterial3D.new()
	shm2.albedo_color = Color(0, 0, 0, 0.45)
	shm2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shm2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sh2.material_override = shm2
	sh2.scale = Vector3(2.1, 0.05, 1.7)
	sh2.position = Vector3(0, 0.03, 0)
	add_child(sh2)

func harvest(max_amount: int) -> int:
	var take := mini(amount, max_amount)
	amount -= take
	if amount <= 0:
		queue_free()
	return take