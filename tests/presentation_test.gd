extends Node
## Phase 1 presentation: remappable controls (rebind, swap, save, reload, reset), video settings round trip, the round-start card text,
## and the settings page holding the controls panel.
## Run: godot --headless --path . res://tests/presentation_test.tscn
const PlayerCtl = preload("res://scripts/player_controller.gd")
var failed := 0

func ok(c: bool, what: String) -> void:
	if not c:
		failed += 1
	print("PRESTEST %s: %s" % ["ok  " if c else "FAIL", what])

func _ready() -> void:
	ControlPrefs.path = "user://test_controls.cfg"
	VideoPrefs.path = "user://test_video.cfg"
	PlayerCtl.ensure_input_actions()
	ok(ControlPrefs.key_text("move_forward") == "W", "default forward is W")
	ControlPrefs.bind("move_forward", ControlPrefs.make_key(KEY_UP))
	ok(ControlPrefs.key_text("move_forward") == "Up", "forward rebound to Up")
	ControlPrefs.bind("move_back", ControlPrefs.make_key(KEY_UP))
	ok(ControlPrefs.key_text("move_back") == "Up" and ControlPrefs.key_text("move_forward") == "S", "binding a used key swaps (forward gets back's old key S)")
	ControlPrefs.bind("dig", ControlPrefs.make_mouse(MOUSE_BUTTON_MIDDLE))
	ok(ControlPrefs.key_text("dig") == "Middle mouse", "dig on a mouse button")
	ControlPrefs.bind("key2", ControlPrefs.make_key(KEY_Q))
	ok(ControlPrefs.key_text("melee") == "Q", "the strike follows slot 2")
	ControlPrefs.save()
	var saved := FileAccess.get_file_as_string("user://test_controls.cfg")
	ControlPrefs.reset_defaults()
	ok(ControlPrefs.key_text("move_back") == "S" and ControlPrefs.key_text("dig") == "Right mouse" and ControlPrefs.key_text("key2") == "2", "reset restores the defaults")
	var f := FileAccess.open("user://test_controls.cfg", FileAccess.WRITE)
	f.store_string(saved)
	f.close()
	ControlPrefs._applied = false
	ControlPrefs.apply_saved()
	ok(ControlPrefs.key_text("move_back") == "Up" and ControlPrefs.key_text("dig") == "Middle mouse", "saved bindings reload from the file")
	var seen := {}
	var dup := false
	for entry in ControlPrefs.ACTIONS:
		var t := ControlPrefs.key_text(entry[0])
		if seen.has(t):
			dup = true
		seen[t] = true
	ok(not dup, "no two actions share a key")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_controls.cfg"))
	ControlPrefs.reset_defaults()
	# video
	VideoPrefs.save_cfg({"fullscreen": true, "vsync": false, "ui_scale": 1.3})
	var v := VideoPrefs.load_cfg()
	ok(v["fullscreen"] == true and v["vsync"] == false and is_equal_approx(v["ui_scale"], 1.3), "video settings round trip")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_video.cfg"))
	# round-start card
	ok(RoleReveal.goal_text("hunter").contains("catch") and RoleReveal.goal_text("hider").contains("hide"), "role goal lines")
	var pt := RoleReveal.picks_text("hider", ["screech", "hush"])
	ok(pt.contains("[2] SCREECH") and pt.contains("[3] HUSH"), "ability line shows the keys: " + pt)
	var card := RoleReveal.new()
	add_child(card)
	card.show_for("hunter", "The Cathedral", ["stomp", "roar"])
	ok(card.visible and card._role.text == "YOU ARE THE HUNTER" and card._picks.text.contains("STOMP"), "the card shows role and abilities")
	card._process(RoleReveal.SHOW_S + 0.1)
	ok(not card.visible, "the card goes away on its own")
	# settings page
	var menu: Control = load("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame
	ok(menu._controls_panel != null and menu._controls_panel.is_inside_tree(), "the settings page has the controls panel")
	var panel: ControlsPanel = menu._controls_panel
	panel._listen("jump")
	var consumed := panel.bind_event(ControlPrefs.make_key(KEY_J))
	ok(consumed and ControlPrefs.key_text("jump") == "J", "the panel binds the next key pressed")
	panel._listen("jump")
	panel.bind_event(ControlPrefs.make_key(KEY_ESCAPE))
	ok(ControlPrefs.key_text("jump") == "J", "Esc cancels a rebind")
	ControlPrefs.path = "user://test_controls.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_controls.cfg"))
	ControlPrefs.reset_defaults()
	print("PRESTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
