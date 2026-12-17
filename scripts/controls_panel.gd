class_name ControlsPanel
extends VBoxContainer
## Settings page for controls and video: every action with its current key (click it, press the new key or mouse button; Esc
## cancels), a reset button, then window mode, vsync and interface scale. Reads and writes ControlPrefs and VideoPrefs.
const PlayerCtl = preload("res://scripts/player_controller.gd")

var _buttons: Dictionary = {}       # action -> Button
var _listening := ""
var _video: Dictionary = VideoPrefs.load_cfg()
var _status := Label.new()

func _ready() -> void:
	add_theme_constant_override("separation", 6)
	PlayerCtl.ensure_input_actions()
	var group := ""
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 260)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	for entry in ControlPrefs.ACTIONS:
		if entry[2] != group:
			group = entry[2]
			var h := Label.new()
			h.text = group.to_upper()
			h.add_theme_color_override("font_color", UiTheme.ACCENT)
			list.add_child(h)
		var row := HBoxContainer.new()
		var l := Label.new()
		l.text = entry[1]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var b := Button.new()
		b.custom_minimum_size = Vector2(150, 0)
		b.text = ControlPrefs.key_text(entry[0])
		b.pressed.connect(_listen.bind(entry[0]))
		_buttons[entry[0]] = b
		row.add_child(b)
		list.add_child(row)
	var reset := Button.new()
	reset.text = "Reset controls to default"
	reset.pressed.connect(func() -> void:
		ControlPrefs.reset_defaults()
		_refresh()
		_say("Controls reset."))
	add_child(reset)
	var vh := Label.new()
	vh.text = "VIDEO"
	vh.add_theme_color_override("font_color", UiTheme.ACCENT)
	add_child(vh)
	var fs := CheckButton.new()
	fs.text = "Fullscreen"
	fs.button_pressed = _video["fullscreen"]
	fs.toggled.connect(func(on: bool) -> void: _set_video("fullscreen", on))
	add_child(fs)
	var vs := CheckButton.new()
	vs.text = "Vertical sync"
	vs.button_pressed = _video["vsync"]
	vs.toggled.connect(func(on: bool) -> void: _set_video("vsync", on))
	add_child(vs)
	var srow := HBoxContainer.new()
	var sl := Label.new()
	sl.text = "Interface size"
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	srow.add_child(sl)
	var opt := OptionButton.new()
	for i in VideoPrefs.SCALES.size():
		opt.add_item("%d%%" % roundi(VideoPrefs.SCALES[i] * 100.0), i)
		if is_equal_approx(VideoPrefs.SCALES[i], float(_video["ui_scale"])):
			opt.select(i)
	opt.item_selected.connect(func(i: int) -> void: _set_video("ui_scale", VideoPrefs.SCALES[i]))
	srow.add_child(opt)
	add_child(srow)
	_status.add_theme_color_override("font_color", UiTheme.ACCENT)
	add_child(_status)

func _say(t: String) -> void:
	_status.text = t

func _set_video(key: String, v: Variant) -> void:
	_video[key] = v
	VideoPrefs.save_cfg(_video)
	VideoPrefs.apply(_video, get_tree().root)

func _refresh() -> void:
	for a in _buttons:
		(_buttons[a] as Button).text = ControlPrefs.key_text(a)

func _listen(action: String) -> void:
	_listening = action
	(_buttons[action] as Button).text = "press a key..."
	_say("Press the new key or mouse button. Esc cancels.")

func bind_event(ev: InputEvent) -> bool:
	if _listening == "":
		return false
	var action := _listening
	_listening = ""
	if ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_ESCAPE:
		_refresh()
		_say("Cancelled.")
		return true
	ControlPrefs.bind(action, ev)
	ControlPrefs.save()
	_refresh()
	_say("Saved.")
	return true

func _input(event: InputEvent) -> void:
	if _listening == "":
		return
	if (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed):
		if event is InputEventKey:
			var k := ControlPrefs.make_key(int((event as InputEventKey).physical_keycode))
			bind_event(k if k.physical_keycode != KEY_ESCAPE else event)
		else:
			bind_event(ControlPrefs.make_mouse(int((event as InputEventMouseButton).button_index)))
		get_viewport().set_input_as_handled()
