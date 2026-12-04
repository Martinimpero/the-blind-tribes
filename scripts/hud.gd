extends Control
## 2D feedback (Spec F): screen-edge sound indicators, tremor ripples, teammate ticks.
## Everything is white: colour would label creatures, and identifying signatures
## by ear and rhythm has to stay the player's skill.

const Tuning = preload("res://resources/tuning.gd")

var T := Tuning.get_default() as Tuning
var camera: Camera3D

var _indicators: Array = []  # {dir, s, size, born}
var _ripples: Array = []     # {dir, s, size, thick, born}
var _ticks: Array = []       # {pos, born}

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _clock() -> float:
	return Time.get_ticks_msec() / 1000.0

func add_indicator(dir: Vector3, s: float, size_class: int) -> void:
	_indicators.append({"dir": dir, "s": s, "size": size_class, "born": _clock()})

func add_ripple(dir: Vector3, s: float, size_class: int, thick: bool) -> void:
	_ripples.append({"dir": dir, "s": s, "size": size_class, "thick": thick, "born": _clock()})

func add_teammate(pos: Vector3) -> void:
	_ticks.append({"pos": pos, "born": _clock()})

## Angle on screen (canvas radians) for a world direction, relative to where the camera faces.
func _screen_angle(dir: Vector3) -> float:
	var local := camera.global_transform.basis.inverse() * dir
	return atan2(local.x, -local.z) - PI * 0.5

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if camera == null:
		return
	var now := _clock()
	var center := size * 0.5
	var edge_r := minf(size.x, size.y) * 0.5 - 18.0
	for e in _indicators.duplicate():
		var t: float = (now - e["born"]) / T.indicator_life
		if t >= 1.0:
			_indicators.erase(e)
			continue
		var a: float = _screen_angle(e["dir"])
		var half: float = lerpf(0.08, 0.5, e["s"])
		draw_arc(center, edge_r, a - half, a + half, 24, Color(1, 1, 1, 1.0 - t), 3.0 + e["size"] * 2.0, true)
	for r in _ripples.duplicate():
		var t: float = (now - r["born"]) / T.ripple_life
		if t >= 1.0:
			_ripples.erase(r)
			continue
		var a: float = _screen_angle(r["dir"])
		var half: float = 0.35 + (1.0 - r["s"]) * 0.4  # more blur when weak
		var width := 2.0
		if r["thick"]:
			width = 2.0 + r["size"] * 3.0
		# Arcs flow inward from the source direction toward the player.
		for k in 3:
			var rad := edge_r * 0.6 * (1.0 - fposmod(t + k / 3.0, 1.0)) + 24.0
			draw_arc(center, rad, a - half, a + half, 20, Color(1, 1, 1, (1.0 - t) * 0.6), width, true)
	for k in _ticks.duplicate():
		var t: float = (now - k["born"]) / T.teammate_marker_life
		if t >= 1.0:
			_ticks.erase(k)
			continue
		if camera.is_position_behind(k["pos"]):
			continue
		var p := camera.unproject_position(k["pos"])
		var c := Color(1, 1, 1, 1.0 - t)
		draw_line(p + Vector2(-5, -8), p + Vector2(-5, 8), c, 2.0)
		draw_line(p + Vector2(5, -8), p + Vector2(5, 8), c, 2.0)
