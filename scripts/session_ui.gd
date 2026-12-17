extends CanvasLayer
## Session flow overlays (M2): pause/settings menu (Esc), end-of-session screen, and the
## disconnect messages. Solo play really pauses; with two players the world keeps running
## because the host is authoritative (the menu says so).

const AudioPanel = preload("res://scripts/audio_panel.gd")

var chamber: CanvasLayer

var _pause_root: Control
var _pause_title: Label
var _help_scroll: ScrollContainer
var _help_text: RichTextLabel
var _help_btn: Button
var _audio_panel: Control
var _end_root: Control
var _end_title: Label
var _end_stats: Label
var _end_table: RichTextLabel
var _end_buttons: VBoxContainer
var _score_hiders: Label
var _score_hunter: Label
var _card_hiders: PanelContainer
var _card_hunter: PanelContainer
var _next_btn: Button
var _ready_btn: Button
var _lost_root: Control
var _toast: Label
var _toast_left := 0.0
var _elapsed := 0.0
var _ended := false
var _automated := false

func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_automated = NetSession.sim_mode or NetSession.test_mode or NetSession.bot_mode
	_build_pause()
	_build_end()
	_build_lost()
	_toast = Label.new()
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_top = 60
	_toast.add_theme_font_size_override("font_size", 22)
	_toast.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 6)
	_toast.visible = false
	add_child(_toast)
	NetSession.peer_left.connect(_on_peer_left)
	NetSession.host_lost.connect(_on_host_lost)

# ---- building ----------------------------------------------------------------------------------

func _modal(parent: Node) -> VBoxContainer:
	var root := Control.new()
	root.theme = UiTheme.make()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var sc := ScrollContainer.new()                    # a short window scrolls the panel instead of cutting it off
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(sc)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.add_child(center)
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 20)
	center.add_child(pad)
	var panel := PanelContainer.new()
	pad.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 640
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	parent.add_child(root)
	box.set_meta("root", root)
	return box

func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 40
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _title(parent: Control, size: int = 28) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	if size >= 28:
		l.add_theme_font_override("font", UiTheme.title_font())         # the big headings use the carved face
		l.add_theme_color_override("font_color", Color(0.93, 0.80, 0.60))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

func _build_pause() -> void:
	var box := _modal(self)
	_pause_root = box.get_meta("root")
	_pause_title = _title(box)
	_button(box, "Resume", _resume)

	var help_btn := _button(box, "Controls and abilities", func() -> void:
		_help_scroll.visible = not _help_scroll.visible
		_audio_panel.visible = not _help_scroll.visible          # the page and the sliders take turns: both do not fit on screen
		(_help_btn.get_meta("self") as Button).text = "Back to audio settings" if _help_scroll.visible else "Controls and abilities")
	help_btn.set_meta("self", help_btn)
	_help_btn = help_btn
	_help_scroll = ScrollContainer.new()
	_help_scroll.custom_minimum_size = Vector2(0, 430)
	_help_scroll.visible = false
	_help_text = RichTextLabel.new()
	_help_text.bbcode_enabled = true
	_help_text.fit_content = true
	_help_text.scroll_active = false
	_help_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_help_text.add_theme_font_size_override("normal_font_size", 14)
	_help_text.add_theme_stylebox_override("normal", UiTheme.hud_box())
	_help_scroll.add_child(_help_text)
	box.add_child(_help_scroll)
	var panel := AudioPanel.new()
	_audio_panel = panel
	box.add_child(panel)
	_button(box, "Quit to menu", func() -> void: NetSession.leave_to_menu())
	var esc_hint := Label.new()
	esc_hint.text = "Press Esc to resume"
	esc_hint.modulate = Color(0.7, 0.68, 0.62)
	esc_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(esc_hint)

func _build_end() -> void:
	var box := _modal(self)
	_end_root = box.get_meta("root")
	box.add_child(UiOrnament.new(true))
	_end_title = _title(box, 40)
	box.add_child(UiOrnament.new(false))
	var cards := HBoxContainer.new()                 # the two sides' scores, the winner's card lit
	cards.add_theme_constant_override("separation", 16)
	box.add_child(cards)
	for side in ["hiders", "hunter"]:
		var blue: bool = side == "hiders"
		var tone := Color(0.42, 0.55, 0.85) if blue else Color(0.92, 0.55, 0.25)
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", UiTheme.slab(Color(0.05, 0.05, 0.08, 0.9) if blue else Color(0.08, 0.05, 0.035, 0.9), tone * 0.6, 2, 4))
		var cv := VBoxContainer.new()
		card.add_child(cv)
		var cn := Label.new()
		cn.text = side.to_upper()
		cn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cn.add_theme_font_override("font", UiTheme.title_font())
		cn.add_theme_color_override("font_color", tone)
		cv.add_child(cn)
		var sc := Label.new()
		sc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sc.add_theme_font_override("font", UiTheme.title_font())
		sc.add_theme_font_size_override("font_size", 34)
		cv.add_child(sc)
		cards.add_child(card)
		if blue:
			_score_hiders = sc
			_card_hiders = card
		else:
			_score_hunter = sc
			_card_hunter = card
	_end_stats = _title(box, 16)
	_end_title.add_theme_color_override("font_color", UiTheme.ACCENT)
	_end_stats.add_theme_stylebox_override("normal", UiTheme.hud_box())
	_end_stats.add_theme_constant_override("line_spacing", 4)
	_end_table = RichTextLabel.new()
	_end_table.bbcode_enabled = true
	_end_table.fit_content = true
	_end_table.scroll_active = false
	_end_table.custom_minimum_size = Vector2(760, 0)
	_end_table.add_theme_font_size_override("normal_font_size", 16)
	_end_table.add_theme_stylebox_override("normal", UiTheme.hud_box())
	box.add_child(_end_table)
	_end_buttons = VBoxContainer.new()
	_end_buttons.add_theme_constant_override("separation", 10)
	box.add_child(_end_buttons)

func _build_lost() -> void:
	var box := _modal(self)
	_lost_root = box.get_meta("root")
	var t := _title(box)
	t.text = "Connection to the host was lost\nThe match cannot continue without the host."
	_button(box, "Return to the menu", func() -> void: NetSession.leave_to_menu("The connection to the host was lost: the host closed the game or the network dropped. You can join again if they are still hosting."))

# ---- pause -------------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _automated or _ended or _lost_root.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _pause_root.visible:
			_resume()
		else:
			_open_pause()

func _open_pause() -> void:
	var online := NetSession.has_remote_peer() or NetSession.mode != "solo"
	_pause_title.text = "Menu\nthe game keeps running for the other player" if online else "Paused"
	var me := NetSync._local_player()
	_help_text.text = UiText.pause_help(String(me.role) if me != null else "hider")
	_pause_root.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not online:
		get_tree().paused = true

func _resume() -> void:
	AudioPrefs.save()
	_pause_root.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ---- end of session ----------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _toast_left > 0.0:
		_toast_left -= delta
		_toast.visible = _toast_left > 0.0
	if _ended or chamber == null:
		return
	if not get_tree().paused:
		_elapsed += delta
	if chamber.won or chamber.lost:
		_show_end()
	if _ended and _next_btn != null and is_instance_valid(_next_btn):
		var ready_n := 0
		var need := 0
		for slot in NetSession.slots():
			if slot == 1:
				continue
			need += 1
			if chamber.next_votes.has(slot):
				ready_n += 1
		_next_btn.text = "Next round (the hunter changes)" + ("   [%d of %d ready]" % [ready_n, need] if need > 0 else "")

func _show_end() -> void:
	_ended = true
	var mp := MusicPlayer.ensure(get_tree())
	mp.set_mode("results")
	var me0 := NetSync._local_player()
	if chamber.get("is_round") == true and me0 != null:
		mp.sting((chamber.hunter_won) == (me0.role == "hunter"))
	_pause_root.visible = false
	get_tree().paused = false
	if chamber.get("is_round") == true:
		_end_title.text = chamber.result_title
		_end_stats.text = chamber.result_stats
		var tot := int(chamber.total)
		var got := int(chamber.caught)
		_score_hiders.text = "%d / %d" % [tot - got, tot]
		_score_hunter.text = "%d / %d" % [got, tot]
		_card_hiders.get_parent().visible = true
		(_card_hunter if chamber.hunter_won else _card_hiders).modulate = Color(1.25, 1.15, 1.0)
		(_card_hiders if chamber.hunter_won else _card_hunter).modulate = Color(0.75, 0.75, 0.75)
		_end_table.visible = true
		_end_table.text = chamber.summary_bbcode()
	else:
		_end_title.text = "SESSION WON" if chamber.won else "SESSION LOST"
		var m := int(_elapsed) / 60
		var s := int(_elapsed) % 60
		_end_stats.text = "Time %d:%02d      Food %d / %d" % [m, s, chamber.count, chamber.T.session_goal_food]
		_card_hiders.get_parent().visible = false
		_end_table.visible = false
	for c in _end_buttons.get_children():
		c.queue_free()
	if multiplayer.is_server():
		if NetSession.has_remote_peer():
			if chamber.get("is_round") == true:
				_next_btn = _button(_end_buttons, "Next round (the hunter changes)", func() -> void: NetSession.host_next_round())
				_button(_end_buttons, "Rematch (scores back to zero)", func() -> void: NetSession.host_rematch())
			_button(_end_buttons, "Back to the lobby (end the match)", func() -> void: NetSession.host_return_to_lobby())
		else:
			_button(_end_buttons, "Play again", func() -> void:
				get_tree().paused = false
				get_tree().reload_current_scene())
	else:
		var l := Label.new()
		l.text = "Waiting for the host to choose what happens next"
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_end_buttons.add_child(l)
		if chamber.get("is_round") == true:
			_ready_btn = _button(_end_buttons, "I am ready for the next round", func() -> void:
				chamber.vote_next()
				_ready_btn.disabled = true
				_ready_btn.text = "Ready: waiting for the host")
	_button(_end_buttons, "Return to the menu", func() -> void: NetSession.leave_to_menu())
	_end_root.visible = not _automated
	if not _automated:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# ---- disconnects -------------------------------------------------------------------------------

func _notify(text: String, secs: float = 5.0) -> void:
	_toast.text = text
	_toast.visible = true
	_toast_left = secs

func _on_peer_left(id: int) -> void:
	if NetSession.test_mode or NetSession.sim_mode:
		return  # scripted runs keep the leaver's puppet so their timelines continue
	var who := NetSession.name_of(NetSession.slot_of(id))
	var world := get_tree().get_first_node_in_group("world")
	if world != null and world.has_method("remove_player_slot"):
		world.remove_player_slot(NetSession.slot_of(id))
	_notify("%s left the session. The round goes on without them." % (who if who != "" else "A player"))

func _on_host_lost() -> void:
	if _automated:
		return
	_pause_root.visible = false
	_end_root.visible = false
	_lost_root.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
