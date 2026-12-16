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

const BRONZE := Color(0.72, 0.52, 0.30)

## The carved-title face: a serif system font where one exists (Windows ships Palatino, Georgia and Cambria), bold.
static func title_font() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Cinzel", "Trajan Pro", "Palatino Linotype", "Book Antiqua", "Georgia", "Cambria", "serif"])
	f.font_weight = 700
	f.antialiasing = TextServer.FONT_ANTIALIASING_LCD
	return f

## A heading with the title face, a warm shadow and the ornament divider under it. Returns the VBox that holds both.
static func heading(text: String, size: int = 30, emblem: bool = false) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	if emblem:
		v.add_child(UiOrnament.new(true))
	var l := Label.new()
	l.text = text.to_upper()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", title_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.93, 0.80, 0.60))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.add_theme_color_override("font_outline_color", Color(0.25, 0.15, 0.07))
	l.add_theme_constant_override("outline_size", 3)
	v.add_child(l)
	v.add_child(UiOrnament.new(false))
	return v

## A carved-stone slab: dark warm fill, double bronze edge (inner line from the border, outer from the shadow), soft drop shadow.
static func slab(fill: Color, edge: Color, width: int = 2, shadow: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = edge
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(2)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = shadow
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

static func panel_box() -> StyleBoxFlat:
	var sb := slab(Color(0.045, 0.036, 0.034, 0.86), BRONZE * 0.8, 2, 14)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 20
	sb.content_margin_bottom = 22
	sb.set_corner_radius_all(4)
	return sb

static func make() -> Theme:
	var t := Theme.new()
	for cls in ["Button", "CheckButton", "CheckBox", "OptionButton"]:
		t.set_stylebox("normal", cls, slab(Color(0.075, 0.062, 0.055, 0.92), BRONZE * 0.55, 1, 4))
		t.set_stylebox("hover", cls, slab(Color(0.19, 0.135, 0.085, 0.96), ACCENT * 0.9, 2, 7))
		t.set_stylebox("pressed", cls, slab(Color(0.28, 0.19, 0.10), ACCENT, 2, 2))
		t.set_stylebox("disabled", cls, _box(Color(0.055, 0.05, 0.05), Color(0.25, 0.22, 0.2)))
		t.set_stylebox("focus", cls, _box(Color(0, 0, 0, 0), ACCENT))
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, Color(1.0, 0.95, 0.85))
		t.set_color("font_pressed_color", cls, ACCENT)
		t.set_color("font_disabled_color", cls, Color(0.45, 0.42, 0.4))
	t.set_stylebox("panel", "PanelContainer", panel_box())
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_stylebox("normal", "LineEdit", _box(Color(0.06, 0.05, 0.05), EARTH * 0.55))
	return t
