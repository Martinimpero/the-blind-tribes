class_name UiOrnament
extends Control
## A decorative divider in the menus' carved-stone style: a thin bronze line that fades at both ends with a diamond (or the tribes'
## eye emblem) in the middle. Pure drawing, no input.

@export var emblem: bool = false          # true: the eye emblem instead of a diamond
@export var tint: Color = Color(0.72, 0.52, 0.30)

func _init(with_emblem: bool = false) -> void:
	emblem = with_emblem
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(120, 30 if with_emblem else 18)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _draw() -> void:
	var c := size * 0.5
	var gap := 26.0 if emblem else 10.0
	var half := maxf(c.x - gap, 0.0)
	var steps := 24
	for side in [-1.0, 1.0]:
		for i in steps:
			var a := float(i) / steps
			var b := float(i + 1) / steps
			var col := tint
			col.a = 0.85 * (1.0 - a) * (1.0 - a * 0.3)
			var x0: float = c.x + side * (gap + half * a)
			var x1: float = c.x + side * (gap + half * b)
			draw_line(Vector2(x0, c.y), Vector2(x1, c.y), col, 1.5)
	if emblem:
		var pts := PackedVector2Array()
		for i in 25:
			var t := TAU * float(i) / 24.0
			pts.append(c + Vector2(cos(t) * 17.0, sin(t) * 8.0))
		draw_polyline(pts, tint, 1.6, true)
		draw_arc(c, 5.0, 0.0, TAU, 20, tint, 1.6, true)
		draw_circle(c, 2.0, tint)
	else:
		var d := 4.5
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0)]), tint)
