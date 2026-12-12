extends Control
## Lobby (M2): both players see who is here, press Ready, and the host starts the session.
## The host also chooses the cave; the guest just follows. Leaving goes back to the menu.

var _status: Label
var _rows: Array = []
var _ready_btn: Button
var _start_btn: Button
var _seed: SpinBox
var _cave_label: Label
var _dev_cave: CheckBox
var _addr: Label
var _am_ready := false

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	NetSession.in_game = false
	NetSession.lobby_changed.connect(_refresh)
	NetSession.host_lost.connect(_on_host_lost)
	NetSession.peer_left.connect(_on_peer_left)
	_build()
	_refresh()

func _on_host_lost() -> void:
	NetSession.leave_to_menu("The host left the lobby.")

func _on_peer_left(_id: int) -> void:
	_refresh()

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 460
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)
	var title := Label.new()
	title.text = "THE BLIND TRIBES  -  lobby"
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)
	_addr = Label.new()
	_addr.modulate = Color(0.7, 0.8, 0.9)
	box.add_child(_addr)
	box.add_child(HSeparator.new())
	for i in NetSession.MAX_PLAYERS:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 18)
		box.add_child(l)
		_rows.append(l)
	box.add_child(HSeparator.new())
	_cave_label = Label.new()
	box.add_child(_cave_label)
	if NetSession.is_host():
		_seed = SpinBox.new()
		_seed.min_value = 0
		_seed.max_value = 9999
		_seed.value = maxi(NetSession.terrain_seed, 1)
		_seed.value_changed.connect(func(v: float) -> void: NetSession.host_set_cave(int(v)))
		var h := HBoxContainer.new()
		var l := Label.new()
		l.text = "Cave seed"
		l.custom_minimum_size.x = 150
		h.add_child(l)
		_seed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(_seed)
		box.add_child(h)
		_dev_cave = CheckBox.new()
		_dev_cave.text = "Developer: handcrafted reference cave"
		_dev_cave.visible = false  # F3 reveals it, like in the menu
		_dev_cave.button_pressed = NetSession.terrain_seed < 0
		_dev_cave.toggled.connect(func(on: bool) -> void:
			NetSession.host_set_cave(-1 if on else int(_seed.value)))
		box.add_child(_dev_cave)
		var still := CheckBox.new()
		still.text = "A hider who stays still for 30 s calls out by itself"
		still.button_pressed = NetSession.still_call
		still.toggled.connect(func(on: bool) -> void: NetSession.still_call = on)
		box.add_child(still)
	_ready_btn = Button.new()
	_ready_btn.custom_minimum_size.y = 44
	_ready_btn.pressed.connect(func() -> void:
		_am_ready = not _am_ready
		NetSession.set_ready(_am_ready)
		_refresh())
	box.add_child(_ready_btn)
	if NetSession.is_host():
		_start_btn = Button.new()
		_start_btn.text = "Start the session"
		_start_btn.custom_minimum_size.y = 44
		_start_btn.pressed.connect(func() -> void: NetSession.host_start())
		box.add_child(_start_btn)
	var leave := Button.new()
	leave.text = "Leave (back to the menu)"
	leave.custom_minimum_size.y = 40
	leave.pressed.connect(func() -> void: NetSession.leave_to_menu())
	box.add_child(leave)
	_status = Label.new()
	_status.modulate = Color(1, 0.8, 0.5)
	box.add_child(_status)

func _unhandled_key_input(event: InputEvent) -> void:
	if _dev_cave != null and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		_dev_cave.visible = not _dev_cave.visible

func _flag(r: bool) -> String:
	return "READY" if r else "not ready"

func _refresh() -> void:
	if _rows.is_empty():
		return
	var host := NetSession.is_host()
	var mine := 1 if host else NetSession.my_slot()
	_am_ready = NetSession.ready_flags.get(mine, false)
	_ready_btn.text = "Not ready" if _am_ready else "I am ready"
	for i in NetSession.MAX_PLAYERS:
		var slot := i + 1
		var who := "Player %d" % slot
		if slot == 1:
			who += " (host, the HUNTER)" if NetSession.slots().size() > 1 else " (host, a hider against the AI hunter)"
		elif slot == mine:
			who += " (you, a hider)"
		else:
			who += " (a hider)"
		var present: bool = slot in NetSession.slots()
		(_rows[i] as Label).text = "%s:  %s" % [who, _flag(NetSession.ready_flags.get(slot, false)) if present else "waiting for someone to join"]
		(_rows[i] as Label).modulate = Color(1, 1, 1, 1.0 if present else 0.45)
	if host:
		var ips: Array[String] = []
		for a in IP.get_local_addresses():
			if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
				ips.append(a)
		_addr.text = "Your friends join at: %s   port %d" % [", ".join(ips) if not ips.is_empty() else "(address unknown)", NetSession.DEFAULT_PORT]
	else:
		_addr.text = "Connected to the host"
	if NetSession.terrain_seed >= 0:
		_cave_label.text = "Cave: generated, seed %d" % NetSession.terrain_seed
	else:
		_cave_label.text = "Cave: handcrafted reference cave (developer map)"
	if _start_btn != null:
		_start_btn.disabled = not NetSession.can_start()
		if _seed != null and int(_seed.value) != NetSession.terrain_seed and NetSession.terrain_seed >= 0:
			_seed.set_value_no_signal(NetSession.terrain_seed)
	if host:
		if not NetSession.can_start():
			_status.text = "The host can start when everyone present is ready."
		else:
			_status.text = ""
	else:
		_status.text = "Waiting for the host to start."
