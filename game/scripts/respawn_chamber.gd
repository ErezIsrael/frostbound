extends Node3D
## Reconstitution chamber — the Warden's clone-vat pod a hero re-forms in
## (DESIGN-wardens-game: "Respawn = clone-vat gestation"). Materialises at
## the respawn point when the hero dies, gestates (a pulsing glow) while the
## respawn timer runs, then flashes and collapses as the hero re-forms.
##
## Pure local visual: it is spawned/dissolved by the arena's host-side
## respawn flow, so it never desyncs a simulation. Self-frees on dissolve.

const VAT_COLOR := Color(0.34, 0.95, 0.86)   # alien Warden teal
const VAT_HOT := Color(0.72, 1.0, 0.96)

var _vat: MeshInstance3D
var _light: OmniLight3D
var _phase := randf() * TAU
var _t := 0.0
var _dying := false

func _ready() -> void:
	# Dark metal platform base.
	var base := MeshInstance3D.new()
	var bcyl := CylinderMesh.new()
	bcyl.top_radius = 1.55
	bcyl.bottom_radius = 1.85
	bcyl.height = 0.34
	bcyl.radial_segments = 24
	base.mesh = bcyl
	base.material_override = _mat(Color(0.19, 0.21, 0.27), false)
	base.position = Vector3(0, 0.17, 0)
	add_child(base)
	# Glowing gestation vat (opaque emissive column — transparent world quads
	# never rendered on the target GL driver, so the vat stays solid).
	_vat = MeshInstance3D.new()
	var vcyl := CylinderMesh.new()
	vcyl.top_radius = 1.05
	vcyl.bottom_radius = 1.25
	vcyl.height = 3.1
	vcyl.radial_segments = 22
	_vat.mesh = vcyl
	_vat.material_override = _mat(VAT_COLOR, true)
	_vat.position = Vector3(0, 1.9, 0)
	add_child(_vat)
	# Cap + two support pylons so it reads as a chamber, not a bare cylinder.
	var cap := MeshInstance3D.new()
	var ccyl := CylinderMesh.new()
	ccyl.top_radius = 1.25
	ccyl.bottom_radius = 1.05
	ccyl.height = 0.28
	ccyl.radial_segments = 24
	cap.mesh = ccyl
	cap.material_override = _mat(Color(0.19, 0.21, 0.27), false)
	cap.position = Vector3(0, 3.6, 0)
	add_child(cap)
	for i in 3:
		var py := MeshInstance3D.new()
		var pcyl := CylinderMesh.new()
		pcyl.top_radius = 0.09
		pcyl.bottom_radius = 0.09
		pcyl.height = 3.3
		py.mesh = pcyl
		py.material_override = _mat(Color(0.24, 0.26, 0.32), false)
		var a := float(i) / 3.0 * TAU
		py.position = Vector3(cos(a) * 1.35, 1.85, sin(a) * 1.35)
		add_child(py)
	# Inner glow light.
	_light = OmniLight3D.new()
	_light.light_color = VAT_COLOR
	_light.light_energy = 2.0
	_light.omni_range = 9.0
	_light.position = Vector3(0, 2.0, 0)
	add_child(_light)
	# Materialise: bloom up from the ground.
	scale = Vector3.ONE * 0.05
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE, 0.42) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

func _process(delta: float) -> void:
	if _dying:
		return
	_t += delta
	# Gestation pulse: the vat + light breathe while the hero re-forms.
	var pulse := 0.5 + 0.5 * sin(_t * 3.2 + _phase)
	if _vat != null and _vat.material_override is StandardMaterial3D:
		(_vat.material_override as StandardMaterial3D).albedo_color = \
			VAT_COLOR.lerp(VAT_HOT, pulse * 0.6)
	if _light != null:
		_light.light_energy = 1.5 + pulse * 1.6

## Flash bright, overshoot, then collapse + free.
func dissolve() -> void:
	if _dying:
		return
	_dying = true
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "scale", Vector3.ONE * 1.22, 0.16)
	if _light != null:
		tw.tween_property(_light, "light_energy", 7.0, 0.16)
	tw.chain().tween_property(self, "scale", Vector3.ONE * 0.04, 0.3) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.chain().tween_callback(queue_free)

static func _mat(color: Color, emissive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.55
	m.metallic = 0.3
	if emissive:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 1.7
	return m