extends Control
## Shared 2D atmosphere for the opening screen and the main menu: night-sky
## gradient, twinkling stars, a haloed moon, two mountain silhouette ranges
## with a moonlit rim, a pine line, drifting valley mist and two layers of
## snowfall. Everything is generated in code (no external art) with built-in
## 2D drawing only, so it is safe on gl_compatibility and headless.
##
## Set `intensity` (0..1) BEFORE adding to the tree — it scales snow count,
## star alpha and mist alpha. The opening screen uses 1.0; the menu dims to
## ~0.55 so panels stay readable.

class Star:
	var p := Vector2.ZERO
	var sz := 2.0
	var a := 0.5
	var ph := 0.0
	var spd := 1.0

class Flake:
	var p := Vector2.ZERO
	var fall := 40.0
	var sway := 10.0
	var ph := 0.0
	var fq := 1.0
	var r := 2.0
	var a := 0.5
	var near := false

class MistBand:
	var x := 0.0
	var y := 0.0
	var bw := 400.0
	var bh := 120.0
	var spd := 6.0
	var a := 0.05

class TreeProp:
	var x := 0.0
	var y := 0.0
	var h := 20.0
	var w := 8.0

const SKY_STOPS := [
	[0.00, Color(0.006, 0.010, 0.038)],   # zenith: near-black indigo
	[0.42, Color(0.028, 0.062, 0.148)],   # mid sky
	[0.68, Color(0.105, 0.185, 0.315)],   # horizon glow (icy)
	[0.78, Color(0.055, 0.090, 0.155)],   # below-horizon haze
	[1.00, Color(0.020, 0.035, 0.070)],   # ground fade
]
const FAR_BODY := Color(0.055, 0.085, 0.160)
const FAR_RIM := Color(0.300, 0.380, 0.540, 0.50)
const NEAR_BODY := Color(0.028, 0.045, 0.095)
const PINE_COLOR := Color(0.012, 0.020, 0.042)
const MIST_COLOR := Color(0.62, 0.72, 0.88)

var intensity := 1.0

var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _last_size := Vector2.ZERO
var _sky_tex: ImageTexture
var _soft_tex: ImageTexture
var _stars: Array[Star] = []
var _far_ridge := PackedVector2Array()
var _far_rim := PackedVector2Array()
var _near_ridge := PackedVector2Array()
var _trees: Array[TreeProp] = []
var _mist: Array[MistBand] = []
var _snow: Array[Flake] = []
var _moon := Vector2.ZERO
var _moon_r := 26.0

func _ready() -> void:
	_rng.seed = 20261226
	mouse_filter = MOUSE_FILTER_IGNORE
	_sky_tex = ImageTexture.create_from_image(_sky_image())
	_soft_tex = ImageTexture.create_from_image(_soft_image())
	_last_size = size
	_rebuild()

func _process(delta: float) -> void:
	if size.x < 2.0 or size.y < 2.0:
		return
	if size != _last_size:
		_last_size = size
		_rebuild()
	_t += delta
	var w := size.x
	var h := size.y
	# Mist drifts across the valley and wraps.
	for m in _mist:
		m.x += m.spd * delta
		if m.x > w + m.bw * 0.5:
			m.x = -m.bw * 0.5
	# Snow falls, sways, wraps to the top.
	for f in _snow:
		f.p.y += f.fall * delta
		f.p.x += (sin(_t * f.fq + f.ph) * f.sway + 7.0) * delta
		if f.p.y > h + 6.0:
			f.p.y = -6.0
			f.p.x = fmod(f.p.x + 137.5, w)
		elif f.p.x > w + 6.0:
			f.p.x = fmod(f.p.x, w)
		elif f.p.x < -6.0:
			f.p.x = w + fmod(f.p.x, w)
	queue_redraw()

func _rebuild() -> void:
	var w := size.x
	var h := size.y
	if w < 2.0 or h < 2.0:
		return
	_rng.seed = 20261226
	# Stars in the upper sky.
	_stars.clear()
	var n_stars := 130
	for i in n_stars:
		var s := Star.new()
		s.p = Vector2(_rng.randf() * w, _rng.randf() * h * 0.55)
		s.sz = 1.0 if _rng.randf() < 0.65 else 2.4
		s.a = (0.25 + _rng.randf() * 0.60) * clampf(intensity + 0.25, 0.0, 1.0)
		s.ph = _rng.randf() * TAU
		s.spd = 0.6 + _rng.randf() * 1.8
		_stars.append(s)
	# Moon (upper right), radius scaled to the window.
	_moon = Vector2(w * 0.77, h * 0.17)
	_moon_r = maxf(13.0, h * 0.032)
	# Mountain ranges: far (higher, lighter) + near (lower, darker).
	_far_ridge = _ridge(h * 0.60, h * 0.17, w, 52)
	_near_ridge = _ridge(h * 0.76, h * 0.12, w, 44)
	var rim_px := maxf(3.0, h * 0.007)
	_far_rim = PackedVector2Array()
	for p in _far_ridge:
		_far_rim.append(p + Vector2(0.0, -rim_px))
	# Pine line on the near slope.
	_trees.clear()
	var n_trees := 34
	for i in n_trees:
		var tr := TreeProp.new()
		tr.x = _rng.randf() * w
		tr.y = h * (0.845 + _rng.randf() * 0.03)
		tr.h = h * (0.018 + _rng.randf() * 0.024)
		tr.w = tr.h * 0.38
		_trees.append(tr)
	# Mist bands (drawn between the two ranges).
	_mist.clear()
	_mist.append(_band(w * 1.05, h * 0.50, h * 0.20, 4.0, 0.040))
	_mist.append(_band(w * 0.85, h * 0.585, h * 0.16, 7.0, 0.055))
	_mist.append(_band(w * 0.65, h * 0.70, h * 0.13, 11.0, 0.070))
	for m in _mist:
		m.a *= clampf(intensity, 0.0, 1.0)
		m.x = _rng.randf() * w
	# Snowfall: far layer (small, slow, dim) + near layer (bigger, faster).
	_snow.clear()
	var n_far := 24 + int(64.0 * intensity)
	var n_near := 12 + int(40.0 * intensity)
	for i in n_far:
		_snow.append(_flake(false, w, h))
	for i in n_near:
		_snow.append(_flake(true, w, h))

func _band(bw: float, y: float, bh: float, spd: float, a: float) -> MistBand:
	var m := MistBand.new()
	m.bw = bw
	m.y = y
	m.bh = bh
	m.spd = spd
	m.a = a
	return m

func _flake(near: bool, w: float, h: float) -> Flake:
	var f := Flake.new()
	f.near = near
	f.p = Vector2(_rng.randf() * w, _rng.randf() * h)
	if near:
		f.fall = 55.0 + _rng.randf() * 30.0
		f.sway = 14.0 + _rng.randf() * 10.0
		f.r = 2.2 + _rng.randf() * 1.4
		f.a = 0.50 + _rng.randf() * 0.25
	else:
		f.fall = 28.0 + _rng.randf() * 18.0
		f.sway = 8.0 + _rng.randf() * 8.0
		f.r = 1.2 + _rng.randf() * 1.0
		f.a = 0.28 + _rng.randf() * 0.22
	f.a *= clampf(0.35 + 0.65 * intensity, 0.0, 1.0)
	f.ph = _rng.randf() * TAU
	f.fq = 0.5 + _rng.randf() * 0.9
	return f

func _ridge(base_y: float, amp: float, w: float, steps: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var p1 := _rng.randf() * TAU
	var p2 := _rng.randf() * TAU
	var p3 := _rng.randf() * TAU
	for i in steps + 1:
		var x := w * float(i) / float(steps)
		var u := x / maxf(w, 1.0)
		var y := base_y - amp * (0.5 + 0.5 * (
				0.55 * sin(u * TAU * 2.3 + p1)
				+ 0.30 * sin(u * TAU * 5.7 + p2)
				+ 0.15 * sin(u * TAU * 11.3 + p3)))
		y += (_rng.randf() - 0.5) * amp * 0.12
		pts.append(Vector2(x, y))
	return pts

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 2.0 or h < 2.0:
		return
	# Sky gradient.
	draw_texture_rect(_sky_tex, Rect2(0.0, 0.0, w, h), false)
	# Stars (gentle twinkle).
	for s in _stars:
		var a := s.a * (0.72 + 0.28 * sin(_t * s.spd + s.ph))
		draw_rect(Rect2(s.p, Vector2(s.sz, s.sz)), Color(0.85, 0.90, 1.0, a))
	# Moon: soft halo (concentric alpha circles) + bright disc.
	var pulse := 0.85 + 0.15 * sin(_t * 0.7)
	for i in 9:
		var fr := float(i) / 8.0
		draw_circle(_moon, _moon_r * (1.0 + 4.2 * fr),
				Color(0.75, 0.83, 0.98, 0.05 * (1.0 - fr) * pulse))
	draw_circle(_moon, _moon_r, Color(0.88, 0.92, 1.0, 0.95))
	# Far range: moonlit rim band first, dark body over it.
	draw_colored_polygon(_closed(_far_rim, w, h), FAR_RIM)
	draw_colored_polygon(_closed(_far_ridge, w, h), FAR_BODY)
	# Valley mist between the ranges.
	for m in _mist:
		draw_texture_rect(_soft_tex,
				Rect2(m.x - m.bw * 0.5, m.y - m.bh * 0.5, m.bw, m.bh),
				false, Color(MIST_COLOR.r, MIST_COLOR.g, MIST_COLOR.b, m.a))
	# Near range + pines.
	draw_colored_polygon(_closed(_near_ridge, w, h), NEAR_BODY)
	for tr in _trees:
		draw_colored_polygon(PackedVector2Array([
				Vector2(tr.x - tr.w, tr.y),
				Vector2(tr.x + tr.w, tr.y),
				Vector2(tr.x, tr.y - tr.h)]), PINE_COLOR)
	# Snowfall on top of everything.
	for f in _snow:
		var col := Color(0.92, 0.95, 1.0, f.a) if f.near \
				else Color(0.80, 0.85, 0.95, f.a)
		draw_circle(f.p, f.r, col)

func _closed(ridge: PackedVector2Array, w: float, h: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for p in ridge:
		pts.append(p)
	pts.append(Vector2(w, h))
	pts.append(Vector2(0.0, h))
	return pts

static func _sky_image() -> Image:
	var img := Image.create(2, 256, false, Image.FORMAT_RGBA8)
	for y in 256:
		var u := float(y) / 255.0
		var c := _sample_stops(u)
		img.set_pixel(0, y, c)
		img.set_pixel(1, y, c)
	return img

static func _sample_stops(u: float) -> Color:
	for i in SKY_STOPS.size() - 1:
		var a: Array = SKY_STOPS[i]
		var b: Array = SKY_STOPS[i + 1]
		var oa := float(a[0])
		var ob := float(b[0])
		if u <= ob or i == SKY_STOPS.size() - 2:
			var f := clampf((u - oa) / maxf(ob - oa, 0.0001), 0.0, 1.0)
			return (a[1] as Color).lerp(b[1] as Color, f)
	return SKY_STOPS[SKY_STOPS.size() - 1][1]

static func _soft_image() -> Image:
	# 64x64 radial falloff, reused for every mist band.
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(float(x) - 32.0, float(y) - 32.0).length() / 32.0
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return img