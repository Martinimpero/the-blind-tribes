extends Control
## Makeshift start menu: play on the generated cave (F3 reveals the developer switch for the handcrafted reference cave), then solo,
## host or join, without the command line. Any game command-line flag skips the menu, so
## the test scripts and play_coop.ps1 behave as before.

const MAIN := "res://scenes/main.tscn"
const GAME_FLAGS := ["--host", "--join", "--terrain", "--sim", "--bot", "--net-test", "--solo"]

var _terrain: CheckBox
var _seed: SpinBox
var _ip: LineEdit
var _port: SpinBox
var _latency: SpinBox
var _status: Label

func _ready() -> void:
	for a in ([] if NetSession.from_menu else OS.get_cmdline_user_args()):
		for f in GAME_FLAGS:
			if a == f or a.begins_with(f + "="):
				_start.call_deferred()
				return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build()
	_status.text = NetSession.last_message
	NetSession.last_message = ""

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

func _button(parent: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 40
	b.pressed.connect(cb)
	parent.add_child(b)

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 440
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)
	var title := Label.new()
	title.text = "THE BLIND TRIBES  -  test menu"
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)

	_terrain = CheckBox.new()
	_terrain.text = "Generated cave (untick = handcrafted reference cave)"
	_terrain.button_pressed = true
	_terrain.visible = false  # handcrafted cave is a developer test map: F3 reveals this switch
	box.add_child(_terrain)
	_seed = SpinBox.new()
	_seed.min_value = 0
	_seed.max_value = 9999
	_seed.value = 1
	_row(box, "Terrain seed", _seed)
	_button(box, "Play solo", func() -> void: _go("solo"))
	_button(box, "Demo level: every cave style, outlined, no creatures", func() -> void: _go("demo"))

	box.add_child(HSeparator.new())
	_port = SpinBox.new()
	_port.min_value = 1024
	_port.max_value = 65535
	_port.value = NetSession.DEFAULT_PORT
	_row(box, "Port", _port)
	_latency = SpinBox.new()
	_latency.min_value = 0
	_latency.max_value = 500
	_latency.value = 0
	_row(box, "Simulated latency ms", _latency)
	_button(box, "Host a session (friend joins)", func() -> void: _go("host"))
	_ip = LineEdit.new()
	_ip.text = "127.0.0.1"
	_row(box, "Host address", _ip)
	_button(box, "Join a friend's session (the host chooses the cave)", func() -> void: _go("join"))
	var audio := preload("res://scripts/audio_panel.gd").new()
	audio.visible = false
	_button(box, "Audio settings", func() -> void:
		if audio.visible:
			audio.close_panel()
		else:
			audio.visible = true)
	box.add_child(audio)
	_button(box, "Quit", func() -> void: get_tree().quit())
	_status = Label.new()
	_status.modulate = Color(1, 0.6, 0.5)
	box.add_child(_status)

func _go(kind: String) -> void:
	NetSession.demo_level = kind == "demo"
	NetSession.terrain_seed = int(_seed.value) if _terrain.button_pressed else -1
	NetSession.simulated_latency_ms = int(_latency.value)
	NetSession.from_menu = true
	NetSession.round_flag = true
	_status.text = ""
	var err := OK
	match kind:
		"host":
			err = NetSession.host_game(int(_port.value))
			if err != OK:
				_status.text = "Could not start (error %d). Is the port already in use?" % err
				return
			get_tree().change_scene_to_file(NetSession.LOBBY_SCENE)
		"join":
			err = NetSession.join_game(_ip.text.strip_edges(), int(_port.value))
			if err != OK:
				_status.text = "Could not start (error %d)." % err
				return
			_status.text = "Connecting..."
			if not NetSession.joined.is_connected(_on_joined):
				NetSession.joined.connect(_on_joined)
				NetSession.connect_failed.connect(_on_connect_failed)
		_:
			_start()

func _on_joined() -> void:
	get_tree().change_scene_to_file(NetSession.LOBBY_SCENE)

func _on_connect_failed() -> void:
	NetSession.leave_to_menu("Could not reach the host. Check the address and that the host is waiting in the lobby.")

func _start() -> void:
	get_tree().change_scene_to_file(MAIN)
