extends RefCounted
## Shared art factory: maps game kinds to sprite visuals built from the
## generated art in res://art/ (see gaming/tools/make_sprites.py).
## Returns null when no art exists for a type, so callers fall back to
## their original procedural mesh.

const UNIT_ART := {
	"worker": {"path": "res://art/units/worker.png", "height": 1.6},
	"soldier": {"path": "res://art/units/footman.png", "height": 1.8},
	"hero": {"path": "res://art/heroes/hero_frostwarden.png", "height": 2.2},
	"creep": {"path": "res://art/units/creep.png", "height": 1.7},
	"tree": {"path": "res://art/units/tree.png", "height": 3.5},
	"mine": {"path": "res://art/units/mine.png", "height": 3.0},
}

# Small non-interactive scatter props (arena._scatter_props).
const DECO_ART := {
	"grass": {"path": "res://art/units/deco_grass.png", "height": 0.8},
	"rock": {"path": "res://art/units/deco_rock.png", "height": 1.3},
	"bird": {"path": "res://art/units/deco_bird.png", "height": 0.7},
	"flowers": {"path": "res://art/units/deco_flowers.png", "height": 0.55},
	"crate": {"path": "res://art/units/deco_crate.png", "height": 0.9},
	"tent": {"path": "res://art/units/deco_tent.png", "height": 1.7},
	"bush": {"path": "res://art/units/deco_bush.png", "height": 1.0},
	"log": {"path": "res://art/units/deco_log.png", "height": 0.55},
	"flower_drift": {"path": "res://art/units/deco_flower_drift.png", "height": 0.5},
	"tall_grass": {"path": "res://art/units/deco_tall_grass.png", "height": 1.5},
}

# Camp-drop / shop item icons (item.gd picks by display name).
const ITEM_ART := {
	"Strength Amulet": {"path": "res://art/units/item_strength.png", "height": 0.9},
	"Guard Jewel": {"path": "res://art/units/item_armor.png", "height": 0.9},
	"Life Amulet": {"path": "res://art/units/item_hp.png", "height": 0.9},
	"Swift Boots": {"path": "res://art/units/item_speed.png", "height": 0.9},
	"Vitality Chip": {"path": "res://art/units/item_vitality.png", "height": 0.9},
	"War Talisman": {"path": "res://art/units/item_war.png", "height": 0.9},
}

const BUILDING_ART := {
	"townhall": {"path": "res://art/buildings/town_hall.png", "height": 4.6},
	"farm": {"path": "res://art/buildings/farm.png", "height": 2.7},
	"barracks": {"path": "res://art/buildings/barracks.png", "height": 3.4},
	"tower": {"path": "res://art/buildings/tower.png", "height": 5.6},
	"blacksmith": {"path": "res://art/buildings/blacksmith.png", "height": 3.4},
	"altar": {"path": "res://art/buildings/altar.png", "height": 4.0},
}

# 3D pivot (12-24): generated GLB models replace billboards when present.
# Keys are the anim/asset model keys; missing files fall back to sprites.
const MODELS_3D_DIR := "res://art/models3d/"
const BUILDING_3D_KEYS := {
	"townhall": "town_hall", "farm": "farm", "barracks": "barracks",
	"tower": "tower", "blacksmith": "blacksmith", "altar": "altar",
}

# R3 ornament props (12-28): TRELLIS2 GLBs generated from
# art_source/ornaments_ref/ (Z-Image refs -> TRELLIS2 -> Blender decimate).
# Static scenery keyed by asset name; missing files fall back to nothing
# (arena keeps its procedural framing set as the baseline).
const ORNAMENT_3D_KEYS := {
	"statue": "statue", "fountain": "fountain",
	"ruin_fragment": "ruin_fragment", "warden_crystal": "warden_crystal",
	"banner_pole": "banner_pole",
}

static func ornament_model3d(key: String) -> Node3D:
	var k: String = ORNAMENT_3D_KEYS.get(key, key)
	var path := MODELS_3D_DIR + k + ".glb"
	if not ResourceLoader.exists(path):
		return null
	var packed: Variant = load(path)
	if packed is PackedScene:
		return (packed as PackedScene).instantiate()
	return null

## MB (12-28): organic rock prop. One TRELLIS2 rock.glb instanced at varied
## scales/rotations for the border ring + rock scatter, replacing the box-mesh
## "unnatural cubes". Returns null when the art is absent (callers fall back).
static func rock_model3d() -> Node3D:
	var path := MODELS_3D_DIR + "rock.glb"
	if not ResourceLoader.exists(path):
		return null
	var packed: Variant = load(path)
	if packed is PackedScene:
		return (packed as PackedScene).instantiate()
	return null

static func model3d_key(u_type: String, hero_kit := "") -> String:
	# ALL combat units and heroes stay on their verified sprite sheets: the
	# TRELLIS2 unit/hero GLBs render as flat dark slivers (soldier/creep/
	# worker) or shattered blue clumps (hero_frost) on the target GPU (user
	# F12 report, 12-26) although they are upright in Blender and in Godot
	# node space — a driver/material interaction we have not root-caused.
	# Building GLBs DO render fine and stay 3D. Re-enable a type only after
	# its model is verified on the target GPU (laptop selftest shot).
	# 1.2 (12-28): the laptop target-GPU selftest verified the regenerated
	# TRELLIS2 soldier GLB renders as a proper 3D volume (close pose next to
	# the town hall) — the 12-26 sliver/clump report predates the regen and
	# was a stale-file artifact, not a driver/material issue (materials and
	# AABBs were already proven identical to the rendering buildings).
	# Units + heroes are 3D by default; sprites remain the fallback path
	# (missing GLB, or the Visuals.sprites_only test hook).
	if u_type == "hero":
		return "hero_frost"
	if u_type == "soldier" or u_type == "creep" or u_type == "worker":
		return u_type
	return u_type

static var sprites_only := false   # test hook: force sprite bodies (anim sheet tests)

static func model3d(u_type: String, hero_kit := "") -> Node3D:
	if sprites_only:
		return null
	var path := MODELS_3D_DIR + model3d_key(u_type, hero_kit) + ".glb"
	if not ResourceLoader.exists(path):
		return null
	var packed: Variant = load(path)
	if packed is PackedScene:
		return (packed as PackedScene).instantiate()
	return null

static func building_model3d(b_kind: String) -> Node3D:
	var key: String = BUILDING_3D_KEYS.get(b_kind, b_kind)
	var path := MODELS_3D_DIR + key + ".glb"
	if not ResourceLoader.exists(path):
		return null
	var packed: Variant = load(path)
	if packed is PackedScene:
		return (packed as PackedScene).instantiate()
	return null

## Scale + recenter an instantiated model so its feet sit at y=0, x/z
## centered, and total height == target_h. Call once after add_child.
static func normalize_model3d(root: Node3D, target_h: float) -> void:
	var aabb := _model_aabb(root)
	if aabb.size.length_squared() < 0.0001:
		return
	# Skinned models are sized by their SKELETON, not the mesh bind aabb
	# (Mixamo rigs bind small meshes to cm-era bone chains; measuring the
	# bind aabb compounded scales and rendered heroes ~200x too big).
	var sk := root.find_child("*Skeleton3D*", true, false) as Skeleton3D
	var h := aabb.size.y
	var min_y := aabb.position.y
	var cx := aabb.position.x + aabb.size.x * 0.5
	var cz := aabb.position.z + aabb.size.z * 0.5
	if sk != null and sk.get_bone_count() > 0:
		var ri := root.global_transform.affine_inverse()
		var lo := Vector3(1e9, 1e9, 1e9)
		var hi := Vector3(-1e9, -1e9, -1e9)
		for i in sk.get_bone_count():
			var p: Vector3 = (ri * sk.get_bone_global_rest(i)).origin
			lo.x = minf(lo.x, p.x)
			lo.y = minf(lo.y, p.y)
			lo.z = minf(lo.z, p.z)
			hi.x = maxf(hi.x, p.x)
			hi.y = maxf(hi.y, p.y)
			hi.z = maxf(hi.z, p.z)
		if hi.y - lo.y > 0.01:
			h = hi.y - lo.y
			min_y = lo.y
			cx = (lo.x + hi.x) * 0.5
			cz = (lo.z + hi.z) * 0.5
	if h < 0.01:
		return
	var s := target_h / h
	root.scale = Vector3(s, s, s)
	root.position = Vector3(-cx * s, -min_y * s, -cz * s)

static func _model_aabb(root: Node3D) -> AABB:
	var acc := AABB()
	var first := true
	for m in _mesh_instances(root):
		var mi: MeshInstance3D = m
		var la: AABB = mi.get_aabb()
		var gt: Transform3D = root.global_transform.affine_inverse() * mi.global_transform
		var a := AABB()
		var corners := [
			la.position,
			Vector3(la.end.x, la.position.y, la.position.z),
			Vector3(la.position.x, la.end.y, la.position.z),
			Vector3(la.position.x, la.position.y, la.end.z),
			la.end,
			Vector3(la.end.x, la.end.y, la.position.z),
			Vector3(la.end.x, la.position.y, la.end.z),
			Vector3(la.position.x, la.end.y, la.end.z),
		]
		for c in corners:
			var wp: Vector3 = gt * c
			a = a.merge(AABB(wp, Vector3.ZERO))
		acc = a if first else acc.merge(a)
		first = false
	return acc

static func _mesh_instances(node: Node) -> Array:
	var out: Array = []
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		out.append_array(_mesh_instances(c))
	return out

static func unit_sprite(u_type: String) -> Sprite3D:
	return _make_sprite(UNIT_ART.get(u_type, {}))

static func item_sprite(item_name: String) -> Sprite3D:
	return _make_sprite(ITEM_ART.get(item_name, {}))

static func deco_sprite(deco_key: String) -> Sprite3D:
	return _make_sprite(DECO_ART.get(deco_key, {}))

## Tint every mesh material of an instantiated model toward `color`
## (team readability). Materials are duplicated per instance so shared
## GLB materials never bleed between teams.
static func tint_model(root: Node, color: Color, strength: float,
		gain := 1.0, emit := 0.0) -> void:
	var tint := Color(1, 1, 1).lerp(color, strength)
	for mi in _mesh_instances(root):
		var src := mi.material_override as BaseMaterial3D
		if src == null:
			src = mi.get_active_material(0) as BaseMaterial3D
		if src == null:
			continue
		mi.material_override = src.duplicate()
		# gain > 1 is the brighten-a-dark-texture lever (albedo_color is an
		# HDR multiplier); emit lifts mud without a full glow.
		(mi.material_override as BaseMaterial3D).albedo_color = tint * gain
		if emit > 0.0:
			(mi.material_override as BaseMaterial3D).emission_enabled = true
			(mi.material_override as BaseMaterial3D).emission = tint
			(mi.material_override as BaseMaterial3D).emission_energy_multiplier = emit

# Build a sprite from an arbitrary texture path + world height (hero kits).
static func sprite_at(path: String, world_h: float) -> Sprite3D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return _make_sprite({"path": path, "height": world_h})

static func building_sprite(b_kind: String) -> Sprite3D:
	return _make_sprite(BUILDING_ART.get(b_kind, {}))

static func building_height(b_kind: String) -> float:
	var info: Dictionary = BUILDING_ART.get(b_kind, {})
	return float(info.get("height", 3.0))

static func _make_sprite(info: Dictionary) -> Sprite3D:
	if info.is_empty():
		return null
	var path: String = info.path
	if not ResourceLoader.exists(path):
		return null
	var tex := load(path) as Texture2D
	if tex == null:
		return null
	var world_h: float = float(info.height)
	var s := Sprite3D.new()
	s.texture = tex
	s.set_meta("world_h", world_h)
	# pixel_size converts texture pixels to world units; width follows aspect.
	s.pixel_size = world_h / float(tex.get_height())
	# Full camera-facing billboard: the RTS camera is near-top-down, and a
	# FIXED_Y (vertical) card gets foreshortened into a horizontal sliver at
	# that pitch (user F12 report, 12-26: units read as black smears). An
	# enabled billboard shows the full sprite face at any camera pitch.
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.double_sided = true
	s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.position = Vector3(0, world_h / 2.0, 0)  # bottom edge on the ground
	return s