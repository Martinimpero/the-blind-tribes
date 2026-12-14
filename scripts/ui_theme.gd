class_name UiTheme
extends RefCounted
## The look of the menus, lobby and result screens: dark earth, warm outlines, soft light text. Applied as a Theme on the root of
## each screen, so a single place decides what buttons and checkboxes look like. (The sensory view itself is not touched.)

const BG := Color(0.035, 0.03, 0.04)
const EARTH := Color(0.62, 0.43, 0.25)
const TEXT := Color(0.86, 0.88, 0.92)
const ACCENT := Color(0.95, 0.80, 0.55)

static func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

## A dark, warm-edged panel behind the in-round text (top status, role line, warnings), so it reads over the sonar picture.
static func hud_box(border: Color = EARTH * 0.55) -> StyleBoxFlat:
	var sb := _box(Color(0.045, 0.038, 0.04, 0.78), border)
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb

static func make() -> Theme:
	var t := Theme.new()
	for cls in ["Button", "CheckButton", "CheckBox", "OptionButton"]:
		t.set_stylebox("normal", cls, _box(Color(0.085, 0.07, 0.06), EARTH * 0.55))
		t.set_stylebox("hover", cls, _box(Color(0.15, 0.115, 0.085), EARTH))
		t.set_stylebox("pressed", cls, _box(Color(0.24, 0.17, 0.10), ACCENT))
		t.set_stylebox("disabled", cls, _box(Color(0.055, 0.05, 0.05), Color(0.25, 0.22, 0.2)))
		t.set_stylebox("focus", cls, _box(Color(0, 0, 0, 0), ACCENT))
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, Color(1.0, 0.95, 0.85))
		t.set_color("font_pressed_color", cls, ACCENT)
		t.set_color("font_disabled_color", cls, Color(0.45, 0.42, 0.4))
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_stylebox("normal", "LineEdit", _box(Color(0.06, 0.05, 0.05), EARTH * 0.55))
	return t
