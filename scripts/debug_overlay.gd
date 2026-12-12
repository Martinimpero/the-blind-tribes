extends CanvasLayer
## Developer overlay: player state, ground sensitivity and the strengths (s) of the most
## recent perceived events, so Propagation can be checked against the formula (tests 1-4).
## F1 = full-bright (debug builds only), F2 = hide the overlay, F3 = dev labels.

const DevLabels = preload("res://scripts/dev_labels.gd")

var player: Node3D
var perception: Node
var cave: Node3D
var env: Environment

var _label := Label.new()
var _fullbright := false

func _ready() -> void:
	layer = 100
	_label.position = Vector2(12, 8)
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_color", Color(1, 1, 0.5))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_label.add_theme_constant_override("outline_size", 4)
	add_child(_label)
	# The overlay names the faction of every sound it hears: in a round that would tell a hider what is coming. It stays
	# hidden there (F2 brings it back in debug builds only).
	_label.visible = not NetSession.is_round()

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_F3 and (OS.is_debug_build() or not NetSession.is_round()):      # dev labels show true positions: never in a played round
		DevLabels.toggle(get_tree())
	elif event.keycode == KEY_F4:
		_toggle_audio_panel()
	elif event.keycode == KEY_F2 and (OS.is_debug_build() or not NetSession.is_round()):
		_label.visible = not _label.visible
	elif event.keycode == KEY_F1 and OS.is_debug_build():
		_fullbright = not _fullbright
		cave.set_fullbright(_fullbright)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color.WHITE
		env.ambient_light_energy = 1.0 if _fullbright else 0.0

var _audio_panel: Control

## F4: audio sliders in game (works in release builds too).
func _toggle_audio_panel() -> void:
	if _audio_panel == null:
		_audio_panel = preload("res://scripts/audio_panel.gd").new()
		_audio_panel.position = Vector2(12, 60)
		_audio_panel.visible = false
		add_child(_audio_panel)
	if _audio_panel.visible:
		_audio_panel.close_panel()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		_audio_panel.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

var _worst_ms := 0.0
var _worst_shown := 0.0
var _worst_clock := 0.0

func _process(delta: float) -> void:
	# worst frame in the last 5 s: a hitch shows here even when the FPS average looks fine
	_worst_ms = maxf(_worst_ms, delta * 1000.0)
	_worst_clock += delta
	if _worst_clock >= 5.0:
		_worst_shown = _worst_ms
		_worst_ms = 0.0
		_worst_clock = 0.0
	if not _label.visible or player == null:
		return
	var lines: Array[String] = []
	lines.append("FPS %d (worst frame %.0f ms)   mode %s   moving %s   still %.1fs   k_ground %.2f" % [
		Engine.get_frames_per_second(), _worst_shown, player.current_mode, player.is_moving,
		player.still_time, player.get_k_ground()])
	lines.append("tremor node: %s    pos (%.1f, %.1f)" % [
		cave.tremor_node_at(player.global_position), player.global_position.x, player.global_position.z])
	lines.append("recent events (newest first): s_air / s_ground")
	if perception != null:
		for r in perception.last_results:
			lines.append("  %-10s %-8s air %.2f%s   ground %.2f" % [
				r["name"], r["faction"], r["s_air"], " (occluded)" if r["occluded"] else "", r["s_ground"]])
	_label.text = "\n".join(lines)
