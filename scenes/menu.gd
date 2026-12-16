extends Control
## Start menu: Host a game, Join a game, Play solo. The developer options (cave seed, port, simulated latency, demo level)
## sit behind "Advanced". Any game command-line flag skips the menu, so the test scripts behave as before.

const MAIN := "res://scenes/main.tscn"
const GAME_FLAGS := ["--host", "--join", "--terrain", "--sim", "--bot", "--net-test", "--solo"]
const SAVE := "user://menu.cfg"

var _terrain: CheckBox
var _seed: SpinBox
var _ip: LineEdit
var _port: SpinBox
var _latency: SpinBox
var _status: Label
var _main_box: VBoxContainer
var _join_box: VBoxContainer
var _advanced_box: VBoxContainer
var _join_btn: Button
var _connecting := false

func _ready() -> void:
	if NetSession.autoplay != "" and not NetSession.from_menu:
		_build()
		_autoplay.call_deferred()
		return
	for a in ([] if NetSession.from_menu else OS.get_cmdline_user_args()):
		for f in GAME_FLAGS:
			if a == f or a.begins_with(f + "="):
				_start.call_deferred()
				return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build()
	_status.text = NetSession.last_message
	NetSession.last_message = ""

## Unattended smoke run (--autoplay=host or --autoplay=join:IP): do what the menu buttons do.
func _autoplay() -> void:
	print("SMOKE: menu autoplay %s" % NetSession.autoplay)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			_port.value = int(a.trim_prefix("--port="))
	if NetSession.autoplay == "host":
		_go("host")
	elif NetSession.autoplay.begins_with("join:"):
		_ip.text = NetSession.autoplay.trim_prefix("join:")
		_go("join")

func _unhandled_key_input(event: InputEvent) -> void:
	if _terrain != null and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		_terrain.visible = not _terrain.visible

func _row(parent: Control, label: String, field: Control) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 150
	h.add_child(l)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(field)
	parent.add_child(h)

func _button(parent: Control, text: String, cb: Callable, big := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 56 if big else 40
	if big:
		b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _note(parent: Control, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = Color(0.7, 0.8, 0.9)
	parent.add_child(l)
	return l

var _help_box: VBoxContainer

func _build() -> void:
	theme = UiTheme.make()
	var cfg := ConfigFile.new()
	cfg.load(SAVE)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	move_child(_make_backdrop(), 1)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 460
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)
	var title := Label.new()
	title.text = "THE BLIND TRIBES"
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", UiTheme.ACCENT)
	box.add_child(title)
	var tagline := Label.new()
	tagline.text = "One hunts. The rest hide. Nobody can see.\nListen, dig, and do not make a sound."
	tagline.add_theme_color_override("font_color", Color(0.62, 0.66, 0.74))
	tagline.add_theme_font_size_override("font_size", 15)
	box.add_child(tagline)

	# --- main page ---
	_main_box = VBoxContainer.new()
	_main_box.add_theme_constant_override("separation", 10)
	box.add_child(_main_box)
	_button(_main_box, "Host a game", func() -> void: _go("host"), true)
	_note(_main_box, "You open a lobby and get an address to give your friends.")
	_button(_main_box, "Join a game", func() -> void: _show_join(true), true)
	_note(_main_box, "Your friend gives you their address.")
	_button(_main_box, "Play solo against the AI hunter", func() -> void: _go("solo"))
	_button(_main_box, "How to play", func() -> void:
		_main_box.visible = false
		_help_box.visible = true)
	var loadout := LoadoutPanel.new()
	loadout.visible = false
	_button(_main_box, "Choose your abilities (2 per role)", func() -> void: loadout.visible = not loadout.visible)
	_main_box.add_child(loadout)
	var audio := preload("res://scripts/audio_panel.gd").new()
	audio.visible = false
	_button(_main_box, "Audio settings", func() -> void:
		if audio.visible:
			audio.close_panel()
		else:
			audio.visible = true)
	_main_box.add_child(audio)
	_button(_main_box, "Test your microphone and the voices", func() -> void: get_tree().change_scene_to_file("res://scenes/voice_lab.tscn"))
	_button(_main_box, "Audio test room (dev: everyone is a hider; join it with a second copy)", func() -> void:
		NetSession.audio_room = true
		_go("host"))
	_button(_main_box, "Material lab (textured sonar prototype)", func() -> void: get_tree().change_scene_to_file("res://scenes/material_lab.tscn"))
	var adv_toggle := CheckButton.new()
	adv_toggle.text = "Advanced options"
	adv_toggle.toggled.connect(func(on: bool) -> void: _advanced_box.visible = on)
	_main_box.add_child(adv_toggle)
	_advanced_box = VBoxContainer.new()
	_advanced_box.visible = false
	_advanced_box.add_theme_constant_override("separation", 8)
	_main_box.add_child(_advanced_box)
	_terrain = CheckBox.new()
	_terrain.text = "Generated cave (untick = handcrafted reference cave)"
	_terrain.button_pressed = true
	_terrain.visible = false  # handcrafted cave is a developer test map: F3 reveals this switch
	_advanced_box.add_child(_terrain)
	_seed = SpinBox.new()
	_seed.min_value = 0
	_seed.max_value = 9999
	_seed.value = int(cfg.get_value("menu", "seed", 1))
	_row(_advanced_box, "Cave seed", _seed)
	_port = SpinBox.new()
	_port.min_value = 1024
	_port.max_value = 65535
	_port.value = NetSession.DEFAULT_PORT
	_row(_advanced_box, "Port (host)", _port)
	_latency = SpinBox.new()
	_latency.min_value = 0
	_latency.max_value = 500
	_latency.value = 0
	_row(_advanced_box, "Simulated latency ms", _latency)
	_button(_advanced_box, "Demo level: every cave style, outlined, no creatures", func() -> void: _go("demo"))
	_button(_advanced_box, "Art prototype: models next to what a creature perceives", func() -> void:
		get_tree().change_scene_to_file("res://scenes/art_prototype.tscn"))
	_button(_main_box, "Quit", func() -> void: get_tree().quit())

	# --- how to play page ---
	_help_box = VBoxContainer.new()
	_help_box.visible = false
	_help_box.add_theme_constant_override("separation", 10)
	box.add_child(_help_box)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 430)
	_help_box.add_child(scroll)
	var help := Label.new()
	help.text = UiText.HELP
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size.x = 440
	scroll.add_child(help)
	_button(_help_box, "Back", func() -> void:
		_help_box.visible = false
		_main_box.visible = true)

	# --- join page ---
	_join_box = VBoxContainer.new()
	_join_box.add_theme_constant_override("separation", 10)
	_join_box.visible = false
	box.add_child(_join_box)
	var jt := Label.new()
	jt.text = "Join a game"
	jt.add_theme_font_size_override("font_size", 22)
	_join_box.add_child(jt)
	_note(_join_box, "Paste the address your friend shows in their lobby, for example 192.168.1.20 (the port is optional: 192.168.1.20:24680).")
	_ip = LineEdit.new()
	_ip.placeholder_text = "Host address"
	_ip.text = str(cfg.get_value("menu", "address", ""))
	_ip.custom_minimum_size.y = 44
	_ip.add_theme_font_size_override("font_size", 20)
	_ip.text_submitted.connect(func(_t: String) -> void: _go("join"))
	_join_box.add_child(_ip)
	_join_btn = _button(_join_box, "Join", func() -> void: _go("join"), true)
	_button(_join_box, "Back", func() -> void: _show_join(false))

	_status = Label.new()
	_status.modulate = Color(1, 0.6, 0.5)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)

func _show_join(on: bool) -> void:
	_main_box.visible = not on
	_join_box.visible = on
	_status.text = ""
	if on:
		_ip.grab_focus()
		_ip.caret_column = _ip.text.length()

func _remember(address: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE)
	if address != "":
		cfg.set_value("menu", "address", address)
	cfg.set_value("menu", "seed", int(_seed.value))
	cfg.save(SAVE)

func _go(kind: String) -> void:
	if _connecting:
		return
	NetSession.demo_level = kind == "demo"
	NetSession.terrain_seed = int(_seed.value) if _terrain.button_pressed else -1
	NetSession.simulated_latency_ms = int(_latency.value)
	NetSession.from_menu = true
	NetSession.round_flag = true
	_status.text = ""
	var err := OK
	match kind:
		"host":
			_remember("")
			err = NetSession.host_game(int(_port.value))
			if err != OK:
				_status.text = "Could not open the lobby (error %d). Is the game already running on this computer, using the same port?" % err
				return
			get_tree().change_scene_to_file(NetSession.LOBBY_SCENE)
		"join":
			var parsed := NetSession.parse_address(_ip.text)
			if str(parsed[0]) == "":
				_status.text = "Type the host's address first."
				return
			_remember(_ip.text.strip_edges())
			err = NetSession.join_game(str(parsed[0]), int(parsed[1]))
			if err != OK:
				_status.text = "That address does not look right (error %d)." % err
				return
			_connecting = true
			_join_btn.disabled = true
			_status.text = "Connecting to %s ..." % parsed[0]
			if not NetSession.joined.is_connected(_on_joined):
				NetSession.joined.connect(_on_joined)
				NetSession.connect_failed.connect(_on_connect_failed)
		_:
			_start()

func _on_joined() -> void:
	get_tree().change_scene_to_file(NetSession.LOBBY_SCENE)

func _on_connect_failed() -> void:
	NetSession.leave_to_menu("Could not reach the host. Check the address, that the host is already in the lobby, and that the same port is open (see the setup guide).")

func _start() -> void:
	get_tree().change_scene_to_file(MAIN)

## A slow sonar backdrop: faint rings spreading from a point below the menu, like the game's own pulses.
const BACKDROP_SHADER := """shader_type canvas_item;
void fragment() {
	vec2 uv = UV - vec2(0.5, 1.05);
	uv.x *= 1.8;
	float r = length(uv);
	float ring = smoothstep(0.035, 0.0, abs(fract(r * 3.0 - TIME * 0.12) - 0.5) - 0.47);
	float fade = smoothstep(1.2, 0.2, r);
	COLOR = vec4(0.78, 0.46, 0.2, ring * fade * 0.16);
}"""
func _make_backdrop() -> ColorRect:
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = BACKDROP_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	rect.material = m
	rect.color = Color(1, 1, 1, 1)
	add_child(rect)
	return rect
