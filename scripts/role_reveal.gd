class_name RoleReveal
extends PanelContainer
## The round-start card: map, role, what the round asks of you, and the two abilities you brought with their keys.
## Shown at the start of the hiding phase, fades after a few seconds, and never blocks input (the hiders' clock is already running).

const SHOW_S := 6.0
var _t := 0.0
var _role := Label.new()
var _map := Label.new()
var _goal := Label.new()
var _picks := Label.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiTheme.slab(Color(0.04, 0.034, 0.04, 0.9), UiTheme.BRONZE, 2, 12))
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	custom_minimum_size = Vector2(560, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	for l in [_map, _role, _goal, _picks]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l)
	_map.add_theme_color_override("font_color", Color(0.70, 0.66, 0.60))
	_map.add_theme_font_size_override("font_size", 16)
	_role.add_theme_font_override("font", UiTheme.title_font())
	_role.add_theme_font_size_override("font_size", 40)
	_role.add_theme_color_override("font_color", Color(0.93, 0.80, 0.60))
	_goal.add_theme_font_size_override("font_size", 17)
	_picks.add_theme_font_size_override("font_size", 17)
	_picks.add_theme_color_override("font_color", UiTheme.ACCENT)
	visible = false

static func goal_text(role: String) -> String:
	if role == "hunter":
		return "Find the hiders by sound and catch them all before time runs out. You are held back and deaf while they hide."
	return "Run and hide while the hunter is held back. Stay free until the clock ends. Everything you do makes a sound."

static func picks_text(role: String, abilities: Array) -> String:
	var keys: Array = SensoryBus.ABILITY_KEYS["hunter" if role == "hunter" else "hider"]
	var parts: Array[String] = []
	for i in abilities.size():
		var key := ControlPrefs.key_text("key%s" % keys[i])
		parts.append("[%s] %s" % [key, SensoryBus.ABILITY_LABELS[abilities[i]]])
	if parts.is_empty():
		return ""
	return "Your abilities:   " + "   ".join(parts)

func show_for(role: String, map_name: String, abilities: Array) -> void:
	_map.text = map_name.to_upper()
	_role.text = "YOU ARE THE HUNTER" if role == "hunter" else "YOU ARE A HIDER"
	_goal.text = goal_text(role)
	_picks.text = picks_text(role, abilities)
	_t = 0.0
	modulate.a = 1.0
	visible = true

func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	if _t > SHOW_S - 1.0:
		modulate.a = clampf(SHOW_S - _t, 0.0, 1.0)
	if _t >= SHOW_S:
		visible = false
