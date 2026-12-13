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
var _copy_btn: Button
var _am_ready := false
var _role_btn: Button
var _rotate: CheckBox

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
	box.add_theme_constant_override("separation", 6)
	center.add_child(box)
	var title := Label.new()
	title.text = "THE BLIND TRIBES  -  lobby"
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)
	_addr = Label.new()
	_addr.modulate = Color(0.7, 0.8, 0.9)
	_addr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_addr)
	if NetSession.is_host():
		_copy_btn = Button.new()
		_copy_btn.text = "Copy the address"
		_copy_btn.pressed.connect(func() -> void:
			var ips := NetSession.local_addresses()
			if not ips.is_empty():
				var txt := _best_address(ips) + ("" if NetSession.session_port == NetSession.DEFAULT_PORT else ":%d" % NetSession.session_port)
				DisplayServer.clipboard_set(txt)
				_copy_btn.text = "Copied: " + txt)
		box.add_child(_copy_btn)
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
		_rotate = CheckBox.new()
		_rotate.text = "The chaser role passes to the next player after each round"
		_rotate.button_pressed = NetSession.rotate_chaser
		_rotate.toggled.connect(func(on: bool) -> void: NetSession.host_set_rotate(on))
		box.add_child(_rotate)
	_role_btn = Button.new()
	_role_btn.custom_minimum_size.y = 40
	_role_btn.pressed.connect(func() -> void:
		var mine_slot := 1 if NetSession.is_host() else NetSession.my_slot()
		var err := NetSession.set_chaser(NetSession.chaser_slot != mine_slot)
		if err != "":
			_status.text = err
		_refresh())
	box.add_child(_role_btn)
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

func _is_vpn(a: String) -> bool:
	if not a.begins_with("100."):
		return false
	var second := int(a.split(".")[1])
	return second >= 64 and second <= 127      # the carrier-grade range Tailscale uses

func _is_virtual(a: String) -> bool:
	return a.begins_with("192.168.137.") or a.begins_with("192.168.56.") or a.begins_with("172.")   # hotspot sharing, VirtualBox, WSL / Docker

## The address to copy: a real home-network address first (virtual adapters last), a VPN one if that is all there is.
func _best_address(ips: Array[String]) -> String:
	for a in ips:
		if (a.begins_with("192.168.") or a.begins_with("10.")) and not _is_virtual(a):
			return a
	for a in ips:
		if _is_vpn(a):
			return a
	return ips[0]

func _flag(r: bool) -> String:
	return "READY" if r else "not ready"

func _refresh() -> void:
	if _rows.is_empty():
		return
	var host := NetSession.is_host()
	var mine := 1 if host else NetSession.my_slot()
	_am_ready = NetSession.ready_flags.get(mine, false)
	_ready_btn.text = "Not ready" if _am_ready else "I am ready"
	var i_chase: bool = NetSession.chaser_slot == mine
	_role_btn.text = "I am the chaser (click to become a hider)" if i_chase else "I want to be the chaser"
	_role_btn.visible = NetSession.slots().size() > 1
	if _rotate != null and _rotate.button_pressed != NetSession.rotate_chaser:
		_rotate.set_pressed_no_signal(NetSession.rotate_chaser)
	for i in NetSession.MAX_PLAYERS:
		var slot := i + 1
		var who := "Player %d" % slot
		if slot == 1:
			who += " (host" + (", you)" if host else ")")
		elif slot == mine:
			who += " (you)"
		var role := "the CHASER" if slot == NetSession.chaser_slot else "a hider"
		if NetSession.slots().size() < 2:
			role = "a hider against the AI hunter"
		if slot in NetSession.slots():
			who += ", " + role
		var present: bool = slot in NetSession.slots()
		(_rows[i] as Label).text = "%s:  %s" % [who, _flag(NetSession.ready_flags.get(slot, false)) if present else "waiting for someone to join"]
		(_rows[i] as Label).modulate = Color(1, 1, 1, 1.0 if present else 0.45)
	if host:
		var ips := NetSession.local_addresses()
		if ips.is_empty():
			_addr.text = "Your address is unknown (no network found)."
		else:
			var port_txt := "" if NetSession.session_port == NetSession.DEFAULT_PORT else ":%d" % NetSession.session_port
			var lines: Array[String] = []
			var vpn := ""
			for x in ips:
				if _is_vpn(x):
					vpn = x
			lines.append("Friends in the same home or house: Join with  %s%s" % [_best_address(ips) if not _is_vpn(_best_address(ips)) else ips[0], port_txt])
			if vpn != "":
				lines.append("Friends far away, with the same VPN (Tailscale): Join with  %s%s" % [vpn, port_txt])
			else:
				lines.append("Friends far away: see the setup guide (a VPN such as Tailscale is the easy way).")
			_addr.text = "\n".join(lines)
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
		if NetSession.slots().size() > 1 and NetSession.chaser_slot not in NetSession.slots():
			_status.text = "Somebody has to be the chaser: press \"I want to be the chaser\"."
		elif not NetSession.can_start():
			_status.text = "The host can start when everyone present is ready."
		else:
			_status.text = ""
	else:
		_status.text = "Waiting for the host to start."
