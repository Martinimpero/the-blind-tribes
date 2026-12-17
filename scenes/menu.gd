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
var _controls_panel: ControlsPanel

func _ready() -> void:
	VideoPrefs.apply(VideoPrefs.load_cfg(), get_tree().root)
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
	MusicPlayer.ensure(get_tree()).set_mode("menu")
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
var _nav_box: VBoxContainer
var _frame: PanelContainer
var _settings_box: VBoxContainer
var _credits_box: VBoxContainer
var _quit_box: VBoxContainer

## A big, flat navigation entry (the main menu column of the design sketches); the first one is lit.
func _nav_button(parent: Control, text: String, lit: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(340, 54)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_override("font", UiTheme.title_font())
	b.add_theme_font_size_override("font_size", 22)
	if lit:
		b.add_theme_stylebox_override("normal", UiTheme.slab(Color(0.26, 0.18, 0.11, 0.95), UiTheme.ACCENT * 0.85, 2, 8))
		b.add_theme_color_override("font_color", Color(1.0, 0.92, 0.76))
	parent.add_child(b)
	return b

func _nav_to(page: String) -> void:
	_frame.add_theme_stylebox_override("panel", StyleBoxEmpty.new() if page == "main" else UiTheme.panel_box())
	_nav_box.visible = page == "main"
	_main_box.visible = page == "play"
	_settings_box.visible = page == "settings"
	_credits_box.visible = page == "credits"
	_quit_box.visible = page == "quit"
	_help_box.visible = false
	_join_box.visible = false
	_status.text = ""

func _build() -> void:
	theme = UiTheme.make()
	var cfg := ConfigFile.new()
	cfg.load(SAVE)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	get_window().min_size = Vector2i(800, 450)
	move_child(_make_backdrop(), 1)
	# everything sits in a scroll area: when the window is too short for the page it scrolls instead of being cut off,
	# and when there is room the page stays centred (the CenterContainer fills the scroll area)
	var scroll_root := ScrollContainer.new()
	scroll_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll_root.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll_root)
	var center := CenterContainer.new()              # centred when there is room, scrolls when the window is short
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_root.add_child(center)
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 28)
	center.add_child(pad)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.custom_minimum_size.x = 520
	pad.add_child(column)
	# the title block: emblem, small THE, big carved name, divider, tagline
	column.add_child(UiOrnament.new(true))
	var the := Label.new()
	the.text = "THE"
	the.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	the.add_theme_font_override("font", UiTheme.title_font())
	the.add_theme_font_size_override("font_size", 26)
	the.add_theme_color_override("font_color", Color(0.80, 0.66, 0.46))
	column.add_child(the)
	var title := Label.new()
	title.text = "BLIND TRIBES"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UiTheme.title_font())
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(0.93, 0.80, 0.60))
	title.add_theme_color_override("font_outline_color", Color(0.22, 0.13, 0.06))
	title.add_theme_constant_override("outline_size", 6)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 5)
	column.add_child(title)
	column.add_child(UiOrnament.new(false))
	var tagline := Label.new()
	tagline.text = "Hide. Hunt. Survive."
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tagline.add_theme_color_override("font_color", Color(0.70, 0.66, 0.60))
	tagline.add_theme_font_size_override("font_size", 17)
	column.add_child(tagline)
	_frame = PanelContainer.new()                    # the pages live on a carved slab (see _nav_to); the top level has none
	_frame.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	column.add_child(_frame)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_frame.add_child(box)
	var status_holder := column

	# --- top level: Play / Settings / Credits / Quit ---
	_nav_box = VBoxContainer.new()
	_nav_box.add_theme_constant_override("separation", 10)
	box.add_child(_nav_box)
	var sp := Control.new()
	sp.custom_minimum_size.y = 24
	_nav_box.add_child(sp)
	for entry in [["Play", "play"], ["Settings", "settings"], ["Credits", "credits"], ["Quit", "quit"]]:
		var nb := _nav_button(_nav_box, entry[0], entry[0] == "Play")
		nb.pressed.connect(_nav_to.bind(entry[1]))
	# --- Play page ---
	_main_box = VBoxContainer.new()
	_main_box.visible = false
	_main_box.add_theme_constant_override("separation", 10)
	box.add_child(_main_box)
	_button(_main_box, "Host a game", func() -> void: _go("host"), true)
	_note(_main_box, "You open a lobby and get an address to give your friends.")
	_button(_main_box, "Join a game", func() -> void: _show_join(true), true)
	_note(_main_box, "Your friend gives you their address.")
	_button(_main_box, "Play solo against the AI hunter", func() -> void: _go("solo"), true)
	_button(_main_box, "Tutorial: learn the game (solo, no hunter)", func() -> void: _go("tutorial"), true)
	var loadout := LoadoutPanel.new()
	loadout.visible = false
	var audio := preload("res://scripts/audio_panel.gd").new()
	audio.visible = false
	var grid := GridContainer.new()                  # the secondary buttons sit two to a row, so the page stays short
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_main_box.add_child(grid)
	var half := func(text: String, cb: Callable) -> void:
		var b := _button(grid, text, cb)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	half.call("How to play", func() -> void:
		_main_box.visible = false
		_help_box.visible = true)
	half.call("Abilities (2 per role)", func() -> void: loadout.visible = not loadout.visible)
	half.call("Audio settings", func() -> void:
		if audio.visible:
			audio.close_panel()
		else:
			audio.visible = true)
	half.call("Test your microphone", func() -> void: get_tree().change_scene_to_file("res://scenes/voice_lab.tscn"))
	_main_box.add_child(loadout)
	_button(_main_box, "Back", func() -> void: _nav_to("main"))
	# --- Settings page ---
	_settings_box = VBoxContainer.new()
	_settings_box.visible = false
	_settings_box.add_theme_constant_override("separation", 10)
	box.add_child(_settings_box)
	_settings_box.add_child(UiTheme.heading("Settings", 28))
	audio.visible = true
	_settings_box.add_child(audio)
	_settings_box.add_child(UiTheme.heading("Controls and video", 22))
	_controls_panel = ControlsPanel.new()
	_settings_box.add_child(_controls_panel)
	_button(_settings_box, "Back", func() -> void: _nav_to("main"))
	var adv_toggle := CheckButton.new()
	adv_toggle.text = "Advanced options"
	adv_toggle.toggled.connect(func(on: bool) -> void: _advanced_box.visible = on)
	_settings_box.add_child(adv_toggle)
	_advanced_box = VBoxContainer.new()
	_advanced_box.visible = false
	_advanced_box.add_theme_constant_override("separation", 8)
	_settings_box.add_child(_advanced_box)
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
	_button(_advanced_box, "Audio test room (everyone is a hider; join it with a second copy)", func() -> void:
		NetSession.audio_room = true
		_go("host"))
	_button(_advanced_box, "Material lab (textured sonar prototype)", func() -> void: get_tree().change_scene_to_file("res://scenes/material_lab.tscn"))
	_button(_advanced_box, "Demo level: every cave style, outlined, no creatures", func() -> void: _go("demo"))
	_button(_advanced_box, "Art prototype: models next to what a creature perceives", func() -> void:
		get_tree().change_scene_to_file("res://scenes/art_prototype.tscn"))

	# --- credits page ---
	_credits_box = VBoxContainer.new()
	_credits_box.visible = false
	_credits_box.add_theme_constant_override("separation", 8)
	box.add_child(_credits_box)
	_credits_box.add_child(UiTheme.heading("Credits", 28))
	_note(_credits_box, "THE BLIND TRIBES is a prototype by the development team.\nSound recordings: see assets/audio/real/CREDITS.txt (CC0).\nThanks to our playtesters.")
	_button(_credits_box, "Back", func() -> void: _nav_to("main"))
	# --- quit confirmation ---
	_quit_box = VBoxContainer.new()
	_quit_box.visible = false
	_quit_box.add_theme_constant_override("separation", 10)
	box.add_child(_quit_box)
	_quit_box.add_child(UiTheme.heading("Quit Game", 28))
	_note(_quit_box, "Are you sure you want to quit?")
	_button(_quit_box, "Yes, quit", func() -> void: get_tree().quit())
	_button(_quit_box, "Cancel", func() -> void: _nav_to("main"))

	# --- how to play page ---
	_help_box = VBoxContainer.new()
	_help_box.visible = false
	_help_box.add_theme_constant_override("separation", 10)
	box.add_child(_help_box)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 380)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_help_box.add_child(scroll)
	var help := Label.new()
	help.text = UiText.HELP
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size.x = 500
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
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)

func _show_join(on: bool) -> void:
	_nav_box.visible = false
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
	NetSession.tutorial = kind == "tutorial"
	if kind != "host":
		NetSession.audio_room = kind == "tutorial"      # (the developer audio room sets it, then hosts)
	NetSession.terrain_seed = int(_seed.value) if _terrain.button_pressed else -1
	NetSession.simulated_latency_ms = int(_latency.value)
	NetSession.from_menu = true
	NetSession.round_flag = true
	if kind == "tutorial":
		NetSession.terrain_seed = 1000                  # the Cathedral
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
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 uv = UV;
	float asp = 16.0 / 9.0;
	vec2 p = vec2((uv.x - 0.5) * asp, uv.y - 0.5);
	// ancient masonry wall: courses of blocks with dark mortar, broken up by noise
	vec2 bp = vec2(p.x * 5.0, p.y * 9.0);
	float row = floor(bp.y);
	bp.x += mod(row, 2.0) * 0.5 + h21(vec2(row, 1.0)) * 3.0;
	vec2 bf = fract(bp);
	float mortar = 1.0 - smoothstep(0.02, 0.07, min(min(bf.x, 1.0 - bf.x) * 0.5, min(bf.y, 1.0 - bf.y) * 0.45));
	float tone = 0.5 + 0.5 * h21(floor(bp));
	float wall = (0.10 + 0.07 * tone) * (1.0 - 0.7 * mortar) * (0.7 + 0.5 * vn(p * 9.0));
	// a great arched opening behind the menu, with light falling in from the upper right
	vec2 q = p - vec2(0.0, 0.0);
	float ad = length(vec2(q.x, max(-q.y - 0.10, 0.0)));          // distance from the arch's spine: a round top, straight sides
	float inside = (1.0 - smoothstep(0.335, 0.345, ad)) * step(q.y, 0.7);
	float rim = smoothstep(0.30, 0.345, ad) * (1.0 - smoothstep(0.345, 0.37, ad));
	float depth = smoothstep(0.45, -0.45, p.y);
	vec3 haze = mix(vec3(0.03, 0.025, 0.025), vec3(0.30, 0.19, 0.10), depth * (0.45 + 0.55 * vn(p * 3.0 + TIME * 0.02)));
	// light shafts
	float shaft = smoothstep(0.0, 0.5, sin((p.x * 1.0 + p.y * 1.6) * 7.0 + 1.0) * 0.5 + 0.5);
	haze += vec3(0.30, 0.19, 0.09) * shaft * smoothstep(0.1, -0.5, p.y) * 0.35 * smoothstep(-0.4, 0.4, p.x);
	// dust
	vec2 dp = p * 26.0 + vec2(TIME * 0.35, -TIME * 0.2);
	float dust = step(0.9, h21(floor(dp))) * (1.0 - smoothstep(0.05, 0.16, length(fract(dp) - 0.5))) * (0.5 + 0.5 * sin(TIME * 2.0 + h21(floor(dp)) * 20.0));
	vec3 col = mix(vec3(wall) * vec3(1.0, 0.82, 0.65) * 0.8, haze, inside);
	col += vec3(0.8, 0.55, 0.3) * dust * 0.3 * inside;
	col += vec3(0.55, 0.36, 0.18) * rim * 0.5;
	// slow sonar rings from below, as before
	vec2 ru = uv - vec2(0.5, 1.05);
	ru.x *= 1.8;
	float r = length(ru);
	float ring = smoothstep(0.035, 0.0, abs(fract(r * 3.0 - TIME * 0.12) - 0.5) - 0.47);
	col += vec3(0.78, 0.46, 0.2) * ring * smoothstep(1.2, 0.2, r) * 0.12;
	// vignette
	float vig = smoothstep(1.05, 0.25, length((uv - 0.5) * vec2(1.25, 1.0)));
	COLOR = vec4(col * (0.35 + 0.65 * vig), 1.0);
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
