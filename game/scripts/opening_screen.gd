extends Control
## Atmospheric opening screen — the first thing a player sees. Fades in over
## the shared night backdrop, reveals the title and tagline, then hands over
## to the main menu on any key press or click. Shown once per process (static
## flag): returning from a match goes straight to the menu. Skipped entirely
## in headless runs (the test suite drives menus directly).

signal finished

const MenuBackdrop := preload("res://scripts/menu_backdrop.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")

static var _played := false

const TITLE_TEXT := "TRIALGROUND"
const TAGLINE_TEXT := "Win the Trial, or be archived."
const HINT_TEXT := "Click or press any key to begin"

# Reveal windows in seconds. Timing is delta-accumulated (never frame
# counters — headless runs uncapped FPS).
const T_FADE_IN := Vector2(0.25, 1.50)
const T_TITLE := Vector2(1.15, 2.35)
const T_TAG := Vector2(2.35, 3.35)
const T_HINT := Vector2(3.75, 4.55)
const FADE_OUT := 0.80
const INPUT_OPEN := 1.0  # inputs before this are ignored (no accidental skips)

var _t := 0.0
var _fading := false
var _fade_t := 0.0
var _done := false

var _backdrop: Control
var _veil: ColorRect
var _title: Label
var _tag: Label
var _hint: Label

static func has_played() -> bool:
	return _played

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop = MenuBackdrop.new()
	_backdrop.intensity = 1.0
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)
	_title = _make_label(TITLE_TEXT, 64, Color(0.82, 0.90, 1.00))
	_tag = _make_label(TAGLINE_TEXT, 17, Color(0.62, 0.72, 0.86))
	_hint = _make_label(HINT_TEXT, 14, Color(0.55, 0.62, 0.76))
	_veil = ColorRect.new()
	_veil.color = Color(0.0, 0.0, 0.0, 1.0)
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_veil)
	resized.connect(_layout)
	_layout()
	Sound.start_ambience(-16.0)
	Sound.start_music(-14.0)

func _make_label(txt: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = txt
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Labels must not eat clicks: the root's _gui_input is the click target.
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.style_label(lbl, font_size, color)
	lbl.modulate.a = 0.0
	add_child(lbl)
	return lbl

func _layout() -> void:
	var w := size.x
	var h := size.y
	if w < 2.0:
		return
	var t_sz := _title.get_minimum_size()
	_title.position = Vector2((w - t_sz.x) * 0.5, h * 0.36)
	var g_sz := _tag.get_minimum_size()
	_tag.position = Vector2((w - g_sz.x) * 0.5, h * 0.36 + t_sz.y + 16.0)
	var h_sz := _hint.get_minimum_size()
	_hint.position = Vector2((w - h_sz.x) * 0.5, h * 0.84)

func _process(delta: float) -> void:
	if _done:
		return
	# Layout quirk: a Control that self-anchors inside its own _ready never
	# receives a viewport size when its parent is a plain Node (the menu
	# avoids it because the parent anchors the child). Force the size from
	# the viewport until the layout system catches up — otherwise the whole
	# screen renders at 0x0 (flat clear color, labels piled at the corner).
	if size.x < 2.0:
		var vr := get_viewport().get_visible_rect().size
		if vr.x >= 2.0:
			size = vr
	_t += delta
	if _fading:
		_fade_t += delta
		_veil.color.a = clampf(_fade_t / FADE_OUT, 0.0, 1.0)
		if _fade_t >= FADE_OUT:
			_finish()
			return
	else:
		_veil.color.a = 1.0 - _smooth((_t - T_FADE_IN.x) / (T_FADE_IN.y - T_FADE_IN.x))
	# Reveal labels; pulse the title once settled, pulse the hint when ready.
	var title_a := _smooth((_t - T_TITLE.x) / (T_TITLE.y - T_TITLE.x))
	if title_a >= 1.0:
		title_a = 0.93 + 0.07 * sin(_t * 1.3)
	_title.modulate.a = title_a
	_tag.modulate.a = _smooth((_t - T_TAG.x) / (T_TAG.y - T_TAG.x))
	var hint_a := _smooth((_t - T_HINT.x) / (T_HINT.y - T_HINT.x))
	if hint_a >= 1.0 and not _fading:
		hint_a = 0.55 + 0.45 * sin(_t * 2.4)
	_hint.modulate.a = hint_a

static func _smooth(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)

## Any key press or click hands over to the menu. Inputs before INPUT_OPEN
## are ignored so a queued keypress can't skip the reveal; an early input
## snaps the reveals so the fade-out always starts from a full screen.
func advance() -> void:
	if _done or _fading:
		return
	if _t < INPUT_OPEN:
		return
	if _t < T_HINT.y:
		_t = T_HINT.y
	_fading = true

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed:
		advance()
	elif ev is InputEventMouseButton and ev.pressed \
			and ev.button_index == MOUSE_BUTTON_LEFT:
		advance()


## Mouse clicks are consumed in the GUI phase (the root is MOUSE_FILTER_STOP),
## so they never reach _unhandled_input — handle them here instead. Keys are
## unaffected by GUI picking and arrive via _unhandled_input above.
func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed \
			and ev.button_index == MOUSE_BUTTON_LEFT:
		advance()

func _finish() -> void:
	_done = true
	_played = true
	finished.emit()
	queue_free()