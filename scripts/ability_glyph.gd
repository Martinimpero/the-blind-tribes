class_name AbilityGlyph
extends AbilityBar
## One ability's drawn icon in a small square (lobby player rows, line-up), reusing the numbered bar's icon drawing.

var action := ""
var lit := true

func setup(act: String, px: float = 30.0) -> AbilityGlyph:
	action = act
	custom_minimum_size = Vector2(px, px)
	mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_text = String(SensoryBus.ABILITY_LABELS.get(act, act.to_upper()))
	return self

func _draw() -> void:
	var col := UiTheme.ACCENT if lit else Color(0.5, 0.46, 0.42)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.04, 0.04, 0.9))
	draw_rect(Rect2(Vector2.ZERO, size), col * 0.7, false, 1.0)
	_icon(String(RoundManager.ICONS.get(action, action)), size * 0.5, size.x * 0.28, col)
