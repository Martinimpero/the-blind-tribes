class_name StatusFx
extends Control
## Status cues drawn on the screen instead of written: hush (calm cool edges that breathe), the nest warning (amber edges that
## pulse like an alarm) and being out of the round (the view dims, a crossed-out ear sits low in the middle).
var hushed := false
var in_nest := false
var out := false
var _t := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_state(p_hushed: bool, p_nest: bool, p_out: bool) -> void:
	hushed = p_hushed
	in_nest = p_nest
	out = p_out
	queue_redraw()

func _process(delta: float) -> void:
	_t += delta
	if hushed or in_nest or out:
		queue_redraw()

func _draw() -> void:
	var sz := size
	if out:
		draw_rect(Rect2(Vector2.ZERO, sz), Color(0, 0, 0, 0.42))
		_edge(Color(0.45, 0.48, 0.55), 0.5, 0.18)
		_muted_ear(Vector2(sz.x * 0.5, sz.y * 0.82), 26.0, Color(0.7, 0.72, 0.8, 0.55))
		return
	if hushed:
		_edge(Color(0.4, 0.65, 1.0), 0.9 + 0.1 * sin(_t * 1.6), 0.34)
	if in_nest:
		_edge(Color(1.0, 0.62, 0.1), 0.3 + 0.3 * (0.5 + 0.5 * sin(_t * TAU * 1.1)), 0.18)

## A circle (an ear) with a slash: "you cannot hear".
func _muted_ear(c: Vector2, r: float, col: Color) -> void:
	draw_arc(c, r, 0.0, TAU, 32, col, 3.0, true)
	draw_arc(c + Vector2(2, 0), r * 0.5, -PI * 0.5, PI * 0.8, 16, col, 3.0, true)
	draw_line(c + Vector2(-r, r), c + Vector2(r, -r), col, 4.0, true)

func _edge(col: Color, alpha: float, depth: float) -> void:
	var sz := size
	var steps := 8
	for i in steps:
		var k := float(i) / float(steps)
		var a := alpha * (1.0 - k) * 0.45
		var w := sz.x * depth * 0.5 * k
		var h := sz.y * depth * 0.5 * k
		draw_rect(Rect2(0, 0, sz.x, h + 1.0), Color(col.r, col.g, col.b, a))
		draw_rect(Rect2(0, sz.y - h - 1.0, sz.x, h + 1.0), Color(col.r, col.g, col.b, a))
		draw_rect(Rect2(0, 0, w + 1.0, sz.y), Color(col.r, col.g, col.b, a))
		draw_rect(Rect2(sz.x - w - 1.0, 0, w + 1.0, sz.y), Color(col.r, col.g, col.b, a))
