extends RefCounted
## Shared dark-fantasy UI theme: panels, buttons, labels. Used by the HUD,
## the main menu, and the end screen so the whole game looks like one product.

const PANEL_BG := Color(0.045, 0.06, 0.105, 0.9)
const PANEL_BORDER := Color(0.33, 0.43, 0.62, 0.95)
## Chunk 6 insignia: gold trim on panels (buttons keep the blue border).
const GOLD := Color(0.66, 0.52, 0.20, 0.95)
const BTN_NORMAL := Color(0.13, 0.18, 0.3, 0.96)
const BTN_HOVER := Color(0.21, 0.29, 0.47, 0.98)
const BTN_PRESSED := Color(0.08, 0.12, 0.21, 0.98)
const BTN_DISABLED := Color(0.09, 0.1, 0.13, 0.7)
const FONT_COLOR := Color(0.91, 0.93, 0.96)
const FONT_DIM := Color(0.72, 0.77, 0.86)

static func _sb(bg: Color, border: Color, radius := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(8)
	return s

static func panel_style() -> StyleBoxFlat:
	var s := _sb(PANEL_BG, GOLD, 8)
	s.set_border_width_all(2)
	return s

static func style_panel(panel: Control) -> void:
	panel.add_theme_stylebox_override("panel", panel_style())

static func style_button(btn: Button, font_size := 14) -> void:
	btn.add_theme_stylebox_override("normal", _sb(BTN_NORMAL, PANEL_BORDER))
	btn.add_theme_stylebox_override("hover", _sb(BTN_HOVER, Color(0.5, 0.62, 0.85, 1.0)))
	btn.add_theme_stylebox_override("pressed", _sb(BTN_PRESSED, PANEL_BORDER))
	btn.add_theme_stylebox_override("disabled", _sb(BTN_DISABLED, Color(0.2, 0.22, 0.28, 0.6)))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", FONT_COLOR)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color(0.8, 0.85, 0.95))
	btn.add_theme_color_override("font_disabled_color", Color(0.45, 0.48, 0.55))
	btn.add_theme_font_size_override("font_size", font_size)
	if btn.custom_minimum_size.y < 30.0:
		btn.custom_minimum_size = Vector2(btn.custom_minimum_size.x, 32.0)

static func style_label(lbl: Label, font_size := 14,
		color := FONT_COLOR, outline := true) -> void:
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	if outline:
		lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		lbl.add_theme_constant_override("outline_size", 4)