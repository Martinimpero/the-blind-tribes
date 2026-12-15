extends PanelContainer
## Volume sliders for the audio categories (M0). Used by the start menu and, with F4,
## in game. Changes apply immediately and are saved when the panel is closed.

func _ready() -> void:
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 380
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var t := Label.new()
	t.text = "Audio"
	t.add_theme_font_size_override("font_size", 20)
	box.add_child(t)
	var sliders: Dictionary = {}
	for k in AudioPrefs.CATEGORIES:
		var h := HBoxContainer.new()
		var l := Label.new()
		l.text = AudioPrefs.CATEGORIES[k][0]
		l.custom_minimum_size.x = 190
		h.add_child(l)
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.05
		s.value = AudioPrefs.get_volume(k)
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.custom_minimum_size.x = 150
		s.value_changed.connect(func(v: float) -> void: AudioPrefs.set_volume(k, v))
		h.add_child(s)
		sliders[k] = s
		box.add_child(h)
	var mem := CheckBox.new()
	mem.text = "Remember explored areas (prototype, F6)"
	mem.button_pressed = AudioPrefs.get_flag("memory", true)
	mem.toggled.connect(func(on: bool) -> void: AudioPrefs.set_flag("memory", on))
	box.add_child(mem)
	var tex := CheckBox.new()
	tex.text = "Textured sonar (prototype): materials show their texture"
	tex.button_pressed = AudioPrefs.get_flag("tex_terrain", false)
	tex.toggled.connect(func(on: bool) -> void: AudioPrefs.set_flag("tex_terrain", on))
	box.add_child(tex)
	var row := HBoxContainer.new()
	var reset := Button.new()
	reset.text = "Defaults"
	reset.pressed.connect(func() -> void:
		AudioPrefs.reset_defaults()
		for k in sliders:
			sliders[k].value = AudioPrefs.get_volume(k))
	row.add_child(reset)
	var close := Button.new()
	close.text = "Close"
	close.pressed.connect(close_panel)
	row.add_child(close)
	box.add_child(row)

func close_panel() -> void:
	AudioPrefs.save()
	visible = false
