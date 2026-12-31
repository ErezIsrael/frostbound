extends RefCounted
## Terrain: the map's ground. One shared height function builds the visual
## mesh AND answers gameplay queries (units/props sample `height_at` so they
## sit on the surface). Gentle value-noise hills, rock on steep slopes, a
## ridge wall at the map border, and flat pads around each base.

const SIZE := 200.0
const DIV := 100  # quads per axis

# ---------------------------------------------------------------- noise

static func _hash2(ix: int, iz: int, seed: int) -> float:
	var n: int = ix * 73856093 ^ iz * 19349663 ^ seed * 83492791
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0x7FFFFFFF) / float(0x7FFFFFFF)

static func _smooth(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)

static func _vn(x: float, z: float, seed: int) -> float:
	var ix := floori(x)
	var iz := floori(z)
	var fx := _smooth(x - float(ix))
	var fz := _smooth(z - float(iz))
	var a := _hash2(ix, iz, seed)
	var b := _hash2(ix + 1, iz, seed)
	var c := _hash2(ix, iz + 1, seed)
	var d := _hash2(ix + 1, iz + 1, seed)
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fz)

## Raw hills in [-amp, ~amp]; border ridge and base pads applied here so
## mesh and gameplay always agree.
# River-valley dip params (set by arena before the ground is built).
static var _riv_n := Vector2(1.0, 1.0).normalized()
static var _riv_off := 0.0
static var _riv_w := 0.0
static var _riv_depth := 0.0

# Elevation features (12-31 intake): deliberate ridges/hills the sight
# mechanism rides on — noise relief alone never occludes at unit-vision
# range (probed: 0 blocked pairs <=18 m at amp 2.4-5.0). Each feature is a
# capsule: segment a-b, radius r, peak height h; smooth (1-t^2)^2 dome so
# mesh, units, ribbons and LOS all agree and slopes stay walkable.
static var _features: Array = []

static func set_features(features: Array) -> void:
	_features = features

static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 <= 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)

static func set_river_dip(n: Vector2, off: float, width: float,
		depth: float) -> void:
	_riv_n = n
	_riv_off = off
	_riv_w = width
	_riv_depth = depth

static func height_at(x: float, z: float, seed: int, amp: float,
		bases: Array = [], pad_r := 20.0) -> float:
	var h := 0.0
	h += (_vn(x * 0.02, z * 0.02, seed) - 0.5) * 2.0 * amp
	h += (_vn(x * 0.05, z * 0.05, seed + 7) - 0.5) * 2.0 * amp * 0.4
	h += (_vn(x * 0.11, z * 0.11, seed + 13) - 0.5) * 2.0 * amp * 0.15
	# River valley: carve a smooth dip along the river line so the ground and
	# the ribbon (both sample height_at) agree and the river reads as a
	# channel spanning the map instead of being buried by hills.
	if _riv_w > 0.0:
		var rd: float = abs(_riv_n.dot(Vector2(x, z)) - _riv_off)
		if rd < _riv_w:
			var rt := 1.0 - (rd / _riv_w)
			h -= _riv_depth * rt * rt
	# Elevation features (ridges/hills): smooth capsule domes on top of the
	# noise. Applied BEFORE the base pads so pads still flatten them near
	# the bases (features are placed clear of pads anyway).
	for ft in _features:
		var fd := _seg_dist(Vector2(x, z), ft["a"], ft["b"])
		var fr := float(ft["r"])
		if fd < fr:
			var ft_t := fd / fr
			var fall := 1.0 - ft_t * ft_t
			h += float(ft["h"]) * fall * fall
	# Border ridge removed (12-25): the ArrayMesh ground broke on the test
	# machine's GPU driver; the border is now rock props in arena.gd. Height
	# stays a pure gentle-hills function so mesh and gameplay still agree.
	# Flat pads around bases so buildings sit level.
	for bp in bases:
		var d: float = Vector2(x - float(bp.x), z - float(bp.z)).length()
		if d < pad_r:
			var f := 1.0 - d / pad_r
			h *= 1.0 - f * f
	return h

# ---------------------------------------------------------------- sight

## Elevation-aware visibility (12-31 intake: "height difference with a
## visibility mechanism"). The heightfield occludes sight lines: a segment
## from an observer's eye to a target's eye is blocked when the terrain
## rises above the interpolated sight line anywhere between them — ridges
## hide, valleys conceal, high ground sees over. Eyes sit above the ground
## so flat open ground never self-blocks.
const SIGHT_EYE_OBS := 2.2    # observer eye height above its ground
const SIGHT_EYE_TGT := 1.4    # target eye height above its ground
const SIGHT_STEP := 2.0       # march resolution (m)
const VIS_BONUS_PER_M := 0.18 # vision-radius bonus per m of height advantage
const VIS_BONUS_MAX_ADV := 8.0  # advantage the bonus counts (cap: +144%)
# (12-31 report 2: at 0.10/m the high-ground effect was too subtle to feel —
# "I think you should be able to see ferther when high". A hill now nearly
# doubles vision; the cap keeps it bounded.)

## True when the heightfield between (ax,az,ah) and (bx,bz,bh) rises above
## the interpolated sight line. ah/bh are ABSOLUTE eye heights (ground +
## eye offset) — the caller resolves them with height_at.
static func sight_blocked(ax: float, az: float, ah: float,
		bx: float, bz: float, bh: float, seed: int, amp: float,
		bases: Array = []) -> bool:
	var dist := Vector2(bx - ax, bz - az).length()
	if dist < 0.5:
		return false
	var steps := int(ceil(dist / SIGHT_STEP))
	for i in range(1, steps):
		var t := float(i) / float(steps)
		var sight_y := ah + (bh - ah) * t
		if height_at(ax + (bx - ax) * t, az + (bz - az) * t,
				seed, amp, bases) > sight_y:
			return true
	return false

## Effective vision radius: an observer standing higher than its target
## sees proportionally farther (capped). Height advantage <= 0 keeps the
## base radius — low ground is never punished beyond what LOS blocks.
static func vision_radius(base: float, height_adv: float) -> float:
	var adv := clampf(height_adv, 0.0, VIS_BONUS_MAX_ADV)
	return base * (1.0 + VIS_BONUS_PER_M * adv)

# ---------------------------------------------------------------- mesh

## Flat ground quad with baked tiling UVs (uv_scale repeats across the map).
## Used by the arena instead of a shader material: custom shaders failed to
## compile on the target machine's OpenGL 3.3 compatibility context, while
## StandardMaterial meshes always rendered.
static func flat_quad_mesh(uv_scale: float) -> ArrayMesh:
	var h := SIZE * 0.5
	var verts := PackedVector3Array([
		Vector3(-h, 0, -h), Vector3(h, 0, -h),
		Vector3(-h, 0, h), Vector3(h, 0, h),
	])
	var norms := PackedVector3Array([
		Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP,
	])
	var uvs := PackedVector2Array([
		Vector2.ZERO, Vector2(uv_scale, 0),
		Vector2(0, uv_scale), Vector2(uv_scale, uv_scale),
	])
	var idx := PackedInt32Array([0, 1, 2, 1, 3, 2])  # wound so +Y is the front face (verified on target GL)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## Subdivided ground quad with macro mottle baked into VERTEX COLORS:
## breaks the tile repeat at map scale without transparency/shaders (the
## transparent overlay quad never rendered on the target GL driver).
## Winding matches flat_quad_mesh (verified on target GL).
static func ground_grid_mesh(cells: int, uv_scale: float, seed: int) -> ArrayMesh:
	var h := SIZE * 0.5
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var step := SIZE / float(cells)
	for i in cells + 1:
		for j in cells + 1:
			var x := -h + i * step
			var z := -h + j * step
			verts.append(Vector3(x, 0, z))
			norms.append(Vector3.UP)
			uvs.append(Vector2(
					(x + h) / SIZE * uv_scale + uv_scale * 0.5,
					(z + h) / SIZE * uv_scale + uv_scale * 0.5))
			var n := _macro_noise(x, z, seed)
			cols.append(patch_tint(x, z, seed).lerp(Color.WHITE, n * 0.36) * zone_tint(x, z))
	var idx := PackedInt32Array()
	var row := cells + 1
	for i in cells:
		for j in cells:
			var a := i * row + j
			var b := a + 1
			var c := a + row
			var d := c + 1
			idx.append_array([a, b, c, b, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## Smooth periodic value noise in [0,1] (~3 octaves), used for the ground's
## vertex-color macro mottle.
static func _macro_noise(x: float, z: float, seed: int) -> float:
	var v := 0.0
	var amp := 1.0
	var tot := 0.0
	for oct in 3:
		var cells := 4 << oct
		var fx := (x + SIZE * 0.5) / SIZE * float(cells)
		var fz := (z + SIZE * 0.5) / SIZE * float(cells)
		var i0 := int(floorf(fx))
		var j0 := int(floorf(fz))
		var tx := fx - floorf(fx)
		var tz := fz - floorf(fz)
		tx = tx * tx * (3.0 - 2.0 * tx)
		tz = tz * tz * (3.0 - 2.0 * tz)
		var g00 := _hash2(i0 % cells, j0 % cells, seed + oct)
		var g10 := _hash2((i0 + 1) % cells, j0 % cells, seed + oct)
		var g01 := _hash2(i0 % cells, (j0 + 1) % cells, seed + oct)
		var g11 := _hash2((i0 + 1) % cells, (j0 + 1) % cells, seed + oct)
		v += (g00 * (1.0 - tx) * (1.0 - tz) + g10 * tx * (1.0 - tz)
				+ g01 * (1.0 - tx) * tz + g11 * tx * tz) * amp
		tot += amp
		amp *= 0.5
	return v / tot

static func build_mesh(seed: int, amp: float, bases: Array = [], uv_scale := 32.0) -> ArrayMesh:
	var n := DIV + 1
	var step := SIZE / float(DIV)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	verts.resize(n * n)
	norms.resize(n * n)
	uvs.resize(n * n)
	cols.resize(n * n)
	var e := 0.6
	for iz in n:
		for ix in n:
			var x := -SIZE * 0.5 + float(ix) * step
			var z := -SIZE * 0.5 + float(iz) * step
			var i := iz * n + ix
			var h := height_at(x, z, seed, amp, bases)
			verts[i] = Vector3(x, h, z)
			uvs[i] = Vector2((x + SIZE * 0.5) / SIZE * uv_scale,
					(z + SIZE * 0.5) / SIZE * uv_scale)
			cols[i] = patch_tint(x, z, seed).lerp(Color.WHITE,
					_macro_noise(x, z, seed) * 0.36) * zone_tint(x, z)
			# Analytic normal from central differences.
			var hx := height_at(x + e, z, seed, amp, bases) - height_at(x - e, z, seed, amp, bases)
			var hz := height_at(x, z + e, seed, amp, bases) - height_at(x, z - e, seed, amp, bases)
			norms[i] = Vector3(-hx, 2.0 * e, -hz).normalized()
	var idx := PackedInt32Array()
	for iz in DIV:
		for ix in DIV:
			var a := iz * n + ix
			var b := a + 1
			var c := a + n
			var d := c + 1
			idx.append(a)
			idx.append(b)
			idx.append(c)
			idx.append(b)
			idx.append(d)
			idx.append(c)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# ---------------------------------------------------------------- P7 ground painter

## Distance from point p to segment a-b in the XZ plane.
static func dist_to_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return (p - (a + ab * t)).length()


## Opaque worn-path ribbon: a triangle strip along a->b that follows the
## heightfield, with noise-wobbled edges and three columns across the width so
## vertex colors can wear the edges darker than the center. Opaque geometry is
## the proven channel on the target GL driver (transparent overlay quads never
## rendered there). UVs tile the path texture along the length; the width maps
## to one tile span (v 0..1). Cull is disabled by the caller's material, so
## winding does not matter here.
## Macro HUE-shift patch tint (chunk 1 ground narration): a large-scale noise
## picks between three regional tints so adjacent ground patches differ in
## hue, not just brightness — the single-material "uniform green" tell.
## Per-zone (quadrant) biome tint — R1 environmental richness. The Trial
## ground reads as four constructed biome samples blended smoothly (no
## seams): cool-deep NW, warm-gold NE, lush-teal SW, ashen-olive SE, neutral
## at the centre where river and lanes meet. Subtle channel multipliers
## (~±10%) over the base ground/prop colour.
static func zone_tint(x: float, z: float) -> Color:
	var u := clampf(x / 60.0, -1.0, 1.0) * 0.5 + 0.5
	var v := clampf(z / 60.0, -1.0, 1.0) * 0.5 + 0.5
	var nw := Color(0.86, 1.00, 1.14, 1.0)
	var ne := Color(1.14, 1.05, 0.84, 1.0)
	var sw := Color(0.89, 1.12, 0.94, 1.0)
	var se := Color(1.11, 0.93, 0.84, 1.0)
	return nw.lerp(ne, u).lerp(sw.lerp(se, u), v)

static func patch_tint(x: float, z: float, seed: int) -> Color:
	var n := _vn(x * 0.022, z * 0.022, seed + 31)
	if n < 0.38:
		return Color(1.06, 0.93, 0.72, 1.0)   # dry warm golden
	if n < 0.72:
		return Color(0.90, 1.05, 0.84, 1.0)   # lush green
	return Color(0.85, 0.96, 1.08, 1.0)       # cool teal moss


static func path_ribbon_mesh(a: Vector2, b: Vector2, half_w: float,
		seed: int, amp: float, bases: Array, tint: Color,
		uv_tile_m := 6.0, segs := 48, edge_tint: Color = Color(0, 0, 0, 0),
		lift := 0.22, taper := 0.0, sink := 0.0) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var dir := b - a
	var len := dir.length()
	if len < 0.01:
		return mesh
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var nrm := dir / len
	var side := Vector2(-nrm.y, nrm.x)
	var edge := edge_tint if edge_tint != Color(0, 0, 0, 0) else Color(tint.r * 0.78, tint.g * 0.78, tint.b * 0.78, 1.0)
	for s in segs + 1:
		var t := float(s) / float(segs)
		var c := a + dir * t
		# R4 irregularity: macro wobble + a fine high-frequency octave so road
		# edges never read as clean straight ribbons.
		# End taper + sink (advisor 12-29): ribbons that must not read as a
		# straight tube (the river) narrow and dive into the terrain at both
		# ends so they emerge from the ground instead of ending in a cap.
		var ef := 1.0
		if taper > 0.0:
			ef = clampf(minf(t, 1.0 - t) / taper, 0.0, 1.0)
		var wob_l := half_w * ef * (0.66 + 0.60 * _macro_noise(
				c.x * 4.0 + 13.1, c.y * 4.0, seed + 3)
				+ 0.16 * _vn(c.x * 11.0 + 3.3, c.y * 11.0, seed + 13))
		var wob_r := half_w * ef * (0.66 + 0.60 * _macro_noise(
				c.x * 4.0 - 7.7, c.y * 4.0 + 5.3, seed + 4)
				+ 0.16 * _vn(c.x * 11.0 - 5.1, c.y * 11.0 + 2.2, seed + 14))
		var u := (len * t) / uv_tile_m
		var pts: Array = [c + side * wob_l, c, c - side * wob_r]
		var vv: Array = [0.0, 0.5, 1.0]
		var cc: Array = [edge, tint, edge]
		for k in 3:
			var p: Vector2 = pts[k]
			# lift must clear the ground-grid interpolation error on slopes
			# (point-sampled height_at != bilinear mesh between vertices);
			# callers scale it with amp (12-29: grass poked over the roads).
			var y := height_at(p.x, p.y, seed, amp, bases) + lift \
					- sink * (1.0 - ef) * (1.0 - ef)
			verts.append(Vector3(p.x, y, p.y))
			norms.append(Vector3.UP)
			uvs.append(Vector2(u, vv[k]))
			cols.append(cc[k])
	var idx := PackedInt32Array()
	for s in segs:
		for k in 2:
			var i0 := s * 3 + k
			var i1 := i0 + 1
			var i2 := i0 + 3
			var i3 := i2 + 1
			idx.append_array([i0, i2, i1, i1, i2, i3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Opaque worn-plaza disc (fan) at a base or wild site: wobbled radius,
## planar UVs so the cobble tile keeps its world scale, heightfield-following.
## Flat opaque light-pool disc (chunk 3): center vertex carries the warm
## tint, the ring fades to the local ground tint. Vertex colors only —
## transparent ground overlays never rendered on the target GL driver.
## R4 irregularity: an irregular flat blob decal (leaf-litter / dirt patch).
## Noise-perturbed radial polygon, triangle fan, vertex color, built around
## the LOCAL origin (the caller positions the node just above the ground).
## Opaque — target-driver safe (no alpha blends).
static func patch_blob_mesh(radius: float, seed: int, color: Color,
		points := 9) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	verts.append(Vector3.ZERO)
	norms.append(Vector3.UP)
	uvs.append(Vector2(0.5, 0.5))
	cols.append(color)
	for i in points:
		var a := 2.0 * PI * float(i) / float(points)
		var rad := radius * (0.62 + 0.66 * _vn(cos(a) * 2.0 + 5.0,
				sin(a) * 2.0, seed + i))
		verts.append(Vector3(cos(a) * rad, 0.0, sin(a) * rad))
		norms.append(Vector3.UP)
		uvs.append(Vector2(0.5, 0.5))
		cols.append(color)
	var idx := PackedInt32Array()
	for i in points:
		idx.append_array([0, 1 + i, 1 + ((i + 1) % points)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## R6 base insignia: an OPAQUE vertex-colour roundel with a centre crystal
## diamond (the Warden mark). Opaque on purpose — the target GL driver drops
## transparent world-space overlay quads (12-25 trap). TERRAIN-FOLLOWING:
## samples height_at per vertex (like plaza_disc_mesh) and lifts each above
## the ground, so it sits over the plaza on sloped ground instead of burying
## under it (gate defect: a flat decal intersected the terrain-following plaza).
## Built at ABSOLUTE world coords around `center`; the caller adds it with no
## node position.
static func insignia_mesh(center: Vector2, radius: float, side_col: Color,
		accent: Color, seed: int, amp: float, bases: Array,
		lift := 0.26, segs := 18) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	# Roundel: centre vertex + ring, triangle fan (side colour).
	verts.append(Vector3(center.x,
			height_at(center.x, center.y, seed, amp, bases) + lift, center.y))
	norms.append(Vector3.UP)
	uvs.append(Vector2(0.5, 0.5))
	cols.append(side_col)
	var ring := verts.size()
	for i in segs:
		var a := 2.0 * PI * float(i) / float(segs)
		var wx := center.x + cos(a) * radius
		var wz := center.y + sin(a) * radius
		verts.append(Vector3(wx,
				height_at(wx, wz, seed, amp, bases) + lift, wz))
		norms.append(Vector3.UP)
		uvs.append(Vector2(0.5, 0.5))
		cols.append(side_col)
	for i in segs:
		idx.append_array([0, ring + i, ring + ((i + 1) % segs)])
	# Centre crystal diamond (accent), 0.02 over the roundel.
	var d := radius * 0.44
	var bi := verts.size()
	var diamond: Array[Vector2] = [Vector2(0.0, -d), Vector2(d, 0.0),
			Vector2(0.0, d), Vector2(-d, 0.0)]
	for dv in diamond:
		var wx := center.x + dv.x
		var wz := center.y + dv.y
		verts.append(Vector3(wx,
				height_at(wx, wz, seed, amp, bases) + lift + 0.02, wz))
		norms.append(Vector3.UP)
		uvs.append(Vector2(0.5, 0.5))
		cols.append(accent)
	idx.append_array([bi, bi + 1, bi + 2])
	idx.append_array([bi, bi + 2, bi + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

static func glow_disc_mesh(radius: float, center_col: Color,
		rim_col: Color, segs := 16) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	verts.append(Vector3.ZERO)
	norms.append(Vector3.UP)
	uvs.append(Vector2(0.5, 0.5))
	cols.append(center_col)
	for i in segs + 1:
		var a := TAU * float(i) / float(segs)
		verts.append(Vector3(cos(a) * radius, 0.0, sin(a) * radius))
		norms.append(Vector3.UP)
		uvs.append(Vector2(0.5 + cos(a) * 0.5, 0.5 + sin(a) * 0.5))
		cols.append(rim_col)
	for i in segs:
		idx.append_array([0, i + 1, i + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func plaza_disc_mesh(center: Vector2, radius: float, seed: int,
		amp: float, bases: Array, tint: Color, uv_tile_m := 4.0,
		segs := 24) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	verts.append(Vector3(center.x,
			height_at(center.x, center.y, seed, amp, bases) + 0.22, center.y))
	norms.append(Vector3.UP)
	uvs.append(center / uv_tile_m)
	cols.append(tint)
	for s in segs:
		var ang := TAU * float(s) / float(segs)
		var rw := radius * (0.86 + 0.28 * _macro_noise(
				(center.x + cos(ang) * 9.0) * 3.0,
				(center.y + sin(ang) * 9.0) * 3.0, seed + 9))
		var p := center + Vector2(cos(ang), sin(ang)) * rw
		verts.append(Vector3(p.x, height_at(p.x, p.y, seed, amp, bases) + 0.22, p.y))
		norms.append(Vector3.UP)
		uvs.append(p / uv_tile_m)
		cols.append(Color(tint.r * 0.82, tint.g * 0.82, tint.b * 0.82, 1.0))
	var idx := PackedInt32Array()
	for s in segs:
		idx.append_array([0, 1 + s, 1 + (s + 1) % segs])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Box mesh (yaw around Y) with per-face vertex colors: side color on the
## walls, top color on the lid. Per-face quads (24 verts) so faces keep
## independent colors and correct normals. Cull is disabled by the callers'
## materials; used by the P8 edge framing (hedges, border band, gates).
static func box_mesh(center: Vector3, size: Vector3, yaw: float,
		side_col: Color, top_col: Color, variance := 0.0,
		vseed := 0) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var cy := cos(yaw)
	var sy := sin(yaw)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var faces: Array = [
		[Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1), false],
		[Vector3(1, -1, 1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(1, 1, 1), false],
		[Vector3(-1, -1, 1), Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(-1, 1, 1), false],
		[Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1), false],
		[Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(-1, 1, 1), true],
		[Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, -1, -1), Vector3(-1, -1, -1), false],
	]
	for fi in faces.size():
		var f: Array = faces[fi]
		var base_i := verts.size()
		var col: Color = top_col if f[4] else side_col
		# Chunk 2 material language: deterministic per-face color jitter so
		# repeated boxes never read as one flat slab.
		if variance > 0.0:
			var j := (_hash2(fi * 13 + 7, vseed, vseed + 3) - 0.5) * 2.0 * variance
			col = Color(clampf(col.r + j, 0.0, 1.0), clampf(col.g + j, 0.0, 1.0),
					clampf(col.b + j, 0.0, 1.0), 1.0)
		var nl: Vector3 = (f[1] - f[0]).cross(f[2] - f[0]).normalized()
		var nr := Vector3(nl.x * cy + nl.z * sy, nl.y, -nl.x * sy + nl.z * cy)
		for v in [f[0], f[1], f[2], f[3]]:
			var lp := Vector3(v.x * hx, v.y * hy, v.z * hz)
			var rp := Vector3(lp.x * cy + lp.z * sy, lp.y, -lp.x * sy + lp.z * cy)
			verts.append(center + rp)
			norms.append(nr)
			uvs.append(Vector2.ZERO)
			cols.append(col)
		idx.append_array([base_i, base_i + 1, base_i + 2, base_i, base_i + 2, base_i + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh