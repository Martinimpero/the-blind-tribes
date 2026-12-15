class_name HitFx
extends Control
## Strike results, shown and heard rather than written. Everything is drawn with primitives over the whole screen:
##   hit_taken     (hider)  three red claw slashes tear across the screen and the edges pulse
##   hit_caught    (hider)  the edges close in red to black, like a door shutting
##   strike_hit    (hunter) a gold impact burst at the centre: spikes and a ring
##   strike_caught (hunter) a bigger double-ring burst in gold and red
##   strike_miss   (hunter) a thin grey swipe that finds nothing
const LEN := {"hit_taken": 0.9, "hit_caught": 1.6, "strike_hit": 0.5, "strike_caught": 0.9, "strike_miss": 0.3}
var kind := ""
var age := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func play(k: String) -> void:
	kind = k
	age = 0.0
	queue_redraw()

func _process(delta: float) -> void:
	if kind == "":
		return
	age += delta
	if age >= float(LEN[kind]):
		kind = ""
	queue_redraw()

func progress() -> float:
	return clampf(age / float(LEN[kind]), 0.0, 1.0) if kind != "" else 1.0

func _draw() -> void:
	if kind == "":
		return
	var sz := size
	var c := sz * 0.5
	var p := progress()
	match kind:
		"hit_taken":
			var a := 1.0 - p
			draw_rect(Rect2(Vector2.ZERO, sz), Color(0.8, 0.05, 0.03, 0.28 * a))
			for i in 3:
				var off := float(i - 1) * sz.x * 0.11
				var s0 := Vector2(sz.x * 0.30 + off, -20.0)
				var s1 := Vector2(sz.x * 0.62 + off, sz.y + 20.0)
				var grow := clampf(p * 3.0 - float(i) * 0.25, 0.0, 1.0)
				var tip := s0.lerp(s1, grow)
				draw_line(s0, tip, Color(1.0, 0.18, 0.1, 0.95 * a), 9.0 * (1.0 - p * 0.5), true)
				draw_line(s0 + Vector2(6, 0), tip + Vector2(6, 0), Color(1.0, 0.75, 0.6, 0.6 * a), 2.5, true)
			_edge(Color(0.9, 0.0, 0.0), 0.6 * a)
		"hit_caught":
			var close := smoothstep(0.0, 0.8, p)
			_edge(Color(0.55, 0.0, 0.0), 1.0, close)
			draw_rect(Rect2(Vector2.ZERO, sz), Color(0, 0, 0, 0.9 * smoothstep(0.35, 1.0, p)))
		"strike_hit":
			var a2 := 1.0 - p
			var r := 30.0 + 120.0 * p
			draw_arc(c, r, 0.0, TAU, 40, Color(1.0, 0.85, 0.35, a2), 5.0 * a2 + 1.0, true)
			for i in 10:
				var ang := TAU * float(i) / 10.0 + 0.2
				var d := Vector2(cos(ang), sin(ang))
				draw_line(c + d * (r * 0.5), c + d * (r * 0.5 + 40.0 * (1.0 - p * 0.6)), Color(1.0, 0.9, 0.5, a2), 3.0, true)
			draw_rect(Rect2(Vector2.ZERO, sz), Color(1.0, 0.9, 0.5, 0.12 * a2))
		"strike_caught":
			var a3 := 1.0 - p
			for k in 2:
				var rr := 30.0 + (160.0 + 90.0 * float(k)) * clampf(p * 1.3 - 0.15 * float(k), 0.0, 1.0)
				draw_arc(c, rr, 0.0, TAU, 48, Color(1.0, 0.55 + 0.3 * float(k), 0.25, a3), 6.0 * a3 + 1.0, true)
			for i in 16:
				var ang2 := TAU * float(i) / 16.0
				var d2 := Vector2(cos(ang2), sin(ang2))
				draw_line(c + d2 * (50.0 + 140.0 * p), c + d2 * (90.0 + 190.0 * p), Color(1.0, 0.8, 0.4, a3), 4.0, true)
			draw_rect(Rect2(Vector2.ZERO, sz), Color(1.0, 0.7, 0.3, 0.22 * a3))
		"strike_miss":
			var a4 := 1.0 - p
			var sweep := c + Vector2(-140.0 + 280.0 * p, 0.0)
			draw_line(sweep + Vector2(-60, -50), sweep + Vector2(60, 50), Color(0.8, 0.82, 0.9, 0.5 * a4), 3.0, true)
			draw_line(sweep + Vector2(-76, -50), sweep + Vector2(44, 50), Color(0.8, 0.82, 0.9, 0.25 * a4), 2.0, true)

## Soft red-black edges, `amount` 0..1 of the way in from the border to the centre.
func _edge(col: Color, alpha: float, amount: float = 0.0) -> void:
	var sz := size
	var depth := lerpf(0.10, 0.62, amount)
	var steps := 8
	for i in steps:
		var k := float(i) / float(steps)
		var a := alpha * (1.0 - k) * 0.5
		var inset := Vector2(sz.x * depth * 0.5, sz.y * depth * 0.5) * k
		var w := inset.x
		var h := inset.y
		draw_rect(Rect2(0, 0, sz.x, h + 1.0), Color(col.r, col.g, col.b, a))
		draw_rect(Rect2(0, sz.y - h - 1.0, sz.x, h + 1.0), Color(col.r, col.g, col.b, a))
		draw_rect(Rect2(0, 0, w + 1.0, sz.y), Color(col.r, col.g, col.b, a))
		draw_rect(Rect2(sz.x - w - 1.0, 0, w + 1.0, sz.y), Color(col.r, col.g, col.b, a))
