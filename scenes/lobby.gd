extends Control
## Lobby (M2): both players see who is here, press Ready, and the host starts the session.
## The host also chooses the cave; the guest just follows. Leaving goes back to the menu.

var _status: Label
var _rows: Array = []
var _glyphs: Array = []        # per player card: the ability icons (the two they bring as hider, then as hunter)
var _map_pic: TextureRect
var _ready_btn: Button
var _start_btn: Button
var _seed: SpinBox
var _cave_label: Label
var _name_edit: LineEdit
var _theme_pick: OptionButton
var _dev_cave: CheckBox
var _addr: Label
var _copy_btn: Button
var _am_ready := false
var _role_note: Label

func _ready() -> void:
	MusicPlayer.ensure(get_tree()).set_mode("menu")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	NetSession.in_game = false
	theme = UiTheme.make()
	NetSession.lobby_changed.connect(_refresh)
	NetSession.host_lost.connect(_on_host_lost)
	NetSession.peer_left.connect(_on_peer_left)
	_build()
	_refresh()
	if NetSession.autoplay != "":
		_autoplay()

## Unattended smoke run: everybody readies up, the host starts as soon as a second player is present.
func _autoplay() -> void:
	print("SMOKE: lobby autoplay, %d players" % NetSession.slots().size())
	await get_tree().create_timer(0.8).timeout
	NetSession.set_ready(true)
	while is_inside_tree():
		await get_tree().create_timer(0.5).timeout
		NetSession.set_ready(true)             # somebody joining resets everyone's flag: say it again
		if multiplayer.is_server() and NetSession.slots().size() >= 2 and NetSession.can_start():
			print("SMOKE: host starts the match with %d players" % NetSession.slots().size())
			NetSession.host_start()
			return

func _on_host_lost() -> void:
	NetSession.leave_to_menu("The host closed the lobby. Ask them to host again and join with the same address.")

func _on_peer_left(_id: int) -> void:
	_refresh()

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var back := ColorRect.new()                        # the same masonry-and-arch backdrop as the main menu
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bsh := Shader.new()
	bsh.code = preload("res://scenes/menu.gd").BACKDROP_SHADER
	var bmat := ShaderMaterial.new()
	bmat.shader = bsh
	back.material = bmat
	add_child(back)
	get_window().min_size = Vector2i(800, 450)
	var scroll_root := ScrollContainer.new()          # a short window scrolls the lobby instead of cutting it off
	scroll_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll_root.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll_root)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_root.add_child(center)
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 20)
	center.add_child(pad)
	var panel := PanelContainer.new()
	pad.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	box.custom_minimum_size.x = 520
	box.add_theme_constant_override("separation", 6)
	box.add_child(UiTheme.heading("Lobby", 32, true))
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
	box.add_child(UiOrnament.new(false))
	var outer := box                                   # two columns like the design sketch: the players on the left, the match settings on the right
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 28)
	outer.add_child(cols)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 470
	left.add_theme_constant_override("separation", 6)
	cols.add_child(left)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 380
	right.add_theme_constant_override("separation", 6)
	cols.add_child(right)
	box = left
	var name_row := HBoxContainer.new()
	var name_l := Label.new()
	name_l.text = "Your name"
	name_l.custom_minimum_size.x = 100
	name_row.add_child(name_l)
	_name_edit = LineEdit.new()
	_name_edit.max_length = 14
	_name_edit.placeholder_text = "type a name (kept for next time)"
	_name_edit.text = NetSession.my_name
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.text_changed.connect(func(t: String) -> void: NetSession.set_my_name(t))
	name_row.add_child(_name_edit)
	box.add_child(name_row)
	if NetSession.my_name != "":
		NetSession.set_my_name(NetSession.my_name)
	for i in NetSession.MAX_PLAYERS:                   # one card per player: name and ready state, then the abilities they bring
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiTheme.slab(Color(0.07, 0.058, 0.052, 0.9), UiTheme.BRONZE * 0.5, 1, 3))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 15)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		row.add_child(l)
		var gl := HBoxContainer.new()
		gl.add_theme_constant_override("separation", 4)
		row.add_child(gl)
		_glyphs.append(gl)
		box.add_child(card)
		_rows.append(l)
	var loadout_btn := Button.new()
	loadout_btn.text = "Your abilities (2 per role)"
	var loadout_panel := LoadoutPanel.new()
	loadout_panel.visible = false
	loadout_btn.pressed.connect(func() -> void: loadout_panel.visible = not loadout_panel.visible)
	box.add_child(loadout_btn)
	box.add_child(loadout_panel)
	_role_note = Label.new()
	_role_note.modulate = Color(0.7, 0.8, 0.9)
	_role_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_role_note)
	box = right
	var map_title := Label.new()
	map_title.text = "Map"
	map_title.add_theme_font_override("font", UiTheme.title_font())
	map_title.add_theme_font_size_override("font_size", 18)
	map_title.add_theme_color_override("font_color", UiTheme.ACCENT)
	box.add_child(map_title)
	var pic_frame := PanelContainer.new()
	pic_frame.add_theme_stylebox_override("panel", UiTheme.slab(Color(0.03, 0.025, 0.025), UiTheme.BRONZE * 0.8, 2, 4))
	_map_pic = TextureRect.new()
	_map_pic.custom_minimum_size = Vector2(0, 150)
	_map_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic_frame.add_child(_map_pic)
	box.add_child(pic_frame)
	_cave_label = Label.new()
	_cave_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART           # the map blurb is long: wrap it, or the whole lobby grows wider than the window
	_cave_label.custom_minimum_size.x = 340
	box.add_child(_cave_label)
	if NetSession.is_host():
		var theme_row := HBoxContainer.new()
		var theme_l := Label.new()
		theme_l.text = "Map"
		theme_l.custom_minimum_size.x = 150
		theme_row.add_child(theme_l)
		_theme_pick = OptionButton.new()
		_theme_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for id in AuthoredMap.CATALOG:                   # the four authored maps first: the default set
			_theme_pick.add_item(String(TerrainGenerator.THEMES[AuthoredMap.CATALOG[id]["theme"]]["theme"]), 49 + id)
		for k in TerrainGenerator.PROFILES.size():
			_theme_pick.add_item("Generated: " + String(TerrainGenerator.THEMES[TerrainGenerator.PROFILES[k]]["theme"]), k)
		_theme_pick.add_item("Surprise me", 99)
		_theme_pick.item_selected.connect(func(i: int) -> void:
			var n := TerrainGenerator.PROFILES.size()
			var cur := maxi(NetSession.terrain_seed, 1)
			var pick := _theme_pick.get_item_id(i)
			var s := (randi() % 500) + 1 if pick == 99 else ((((pick - 49) * AuthoredMap.SEED_BASE) + (cur % AuthoredMap.SEED_BASE if AuthoredMap.is_authored(cur) else 0)) if pick >= 50 and pick < 99 else (cur % AuthoredMap.SEED_BASE - 1) / n * n + pick + 1)
			NetSession.host_set_cave(s))
		theme_row.add_child(_theme_pick)
		box.add_child(theme_row)
		_seed = SpinBox.new()
		_seed.min_value = 0
		_seed.max_value = 9999
		_seed.value = maxi(NetSession.terrain_seed, 1)
		_seed.value_changed.connect(func(v: float) -> void: NetSession.host_set_cave(int(v)))
		var h := HBoxContainer.new()
		var l := Label.new()
		l.text = "Variant (seed number)"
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
	box = outer
	box.add_child(UiOrnament.new(false))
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
	for i in NetSession.MAX_PLAYERS:
		var slot := i + 1
		var who := NetSession.name_of(slot)
		if slot == 1:
			who += " (host)" + (" - you" if host else "")
		elif slot == mine:
			who += " (you)"
		var present: bool = slot in NetSession.slots()
		(_rows[i] as Label).text = "%s:  %s" % [who, _flag(NetSession.ready_flags.get(slot, false)) if present else "waiting for someone to join"]
		(_rows[i] as Label).modulate = Color(1, 1, 1, 1.0 if present else 0.45)
		var gl: HBoxContainer = _glyphs[i]
		for c in gl.get_children():
			c.queue_free()
		if present:
			for role in ["hider", "hunter"]:
				for act in NetSession.loadout_for(slot, role):
					gl.add_child(AbilityGlyph.new().setup(act, 28.0))
				if role == "hider":
					var sep := VSeparator.new()
					gl.add_child(sep)
	_role_note.text = "Each round one player is picked at random to be the hunter; everybody else hides." if NetSession.slots().size() > 1 else "Waiting for friends. If you start alone, an AI hunter hunts you."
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
		var th: Dictionary = TerrainGenerator.theme_of(NetSession.terrain_seed)
		_cave_label.text = "Map: %s (seed %d)\n%s" % [th["theme"], NetSession.terrain_seed, th["gimmick"]]
	else:
		_cave_label.text = "Cave: handcrafted reference cave (developer map)"
	if _map_pic != null:
		var mid := AuthoredMap.map_id(NetSession.terrain_seed) if AuthoredMap.is_authored(NetSession.terrain_seed) else 0
		var tp := "res://assets/ui/map_%d.png" % mid
		_map_pic.texture = load(tp) if mid > 0 and ResourceLoader.exists(tp) else null
		_map_pic.visible = _map_pic.texture != null
	if _theme_pick != null and NetSession.terrain_seed >= 0:
		_theme_pick.select(_theme_pick.get_item_index(49 + AuthoredMap.map_id(NetSession.terrain_seed)) if AuthoredMap.is_authored(NetSession.terrain_seed) else _theme_pick.get_item_index(posmod(NetSession.terrain_seed - 1, TerrainGenerator.PROFILES.size())))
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
