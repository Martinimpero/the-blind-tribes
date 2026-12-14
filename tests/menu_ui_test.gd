extends Node
## Menu and round UI: the "How to play" page exists and lists the moves, the theme is applied, the wounded vignette shows only for a
## wounded hider, the capture sting exists, and the summary lists the moves each player used.
## Run: godot --headless --path . res://tests/menu_ui_test.tscn
const SoundBank = preload("res://scripts/sound_bank.gd")
var failed := 0

func ok(c: bool, what: String) -> void:
	if not c:
		failed += 1
	print("UITEST %s: %s" % ["ok  " if c else "FAIL", what])

func _find_button(n: Node, text: String) -> Button:
	if n is Button and (n as Button).text == text:
		return n
	for c in n.get_children():
		var r := _find_button(c, text)
		if r != null:
			return r
	return null

func _ready() -> void:
	var menu: Control = load("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame
	ok(menu.theme != null, "the menu has the shared theme")
	var how := _find_button(menu, "How to play")
	ok(how != null, "the menu has a How to play button")
	how.pressed.emit()
	await get_tree().process_frame
	ok(menu._help_box.visible and not menu._main_box.visible, "it opens the help page")
	ok(UiText.HELP.contains("screech") and UiText.HELP.contains("stomp") and UiText.HELP.contains("trail") and UiText.HELP.contains("cyan water"), "the help lists the moves and the colours")
	var back := _find_button(menu._help_box, "Back")
	back.pressed.emit()
	ok(menu._main_box.visible and not menu._help_box.visible, "Back returns to the main page")
	menu.queue_free()
	await get_tree().process_frame
	# wounded vignette
	var rm := RoundManager.new()
	add_child(rm)
	var fake := Node.new()
	fake.set_script(load("res://tests/ui_fake_player.gd"))
	add_child(fake)
	ok(rm.wounded_amount(null) == 0.0, "no player: no vignette")
	fake.hits = 0
	ok(rm.wounded_amount(fake) == 0.0, "an unhurt hider: no vignette")
	fake.hits = 1
	ok(rm.wounded_amount(fake) > 0.3, "a wounded hider: red edges")
	fake.dead = true
	ok(rm.wounded_amount(fake) == 0.0, "a caught hider: none")
	fake.dead = false
	fake.role = "hunter"
	ok(rm.wounded_amount(fake) == 0.0, "the hunter: none")
	ok(SoundBank.get_stream("capture") != null, "the capture sting exists")
	rm.report = [{"slot": 1, "hunter": true, "fate": "caught 1 of 1", "pts": 1, "moves": 3}, {"slot": 2, "hunter": false, "fate": "survived", "pts": 2, "moves": 0}]
	ok(rm.summary_text().contains("moves used 3") and rm.summary_text().contains("moves used 0"), "the summary lists the moves each player used")
	# the numbered bar: one card per move, a cooldown card is not ready, every icon kind draws without error
	var bar := AbilityBar.new()
	add_child(bar)
	var cards: Array = [{"key": "1", "name": "DIG", "icon": "dig", "cd": 0.0, "max": 1.0}]
	for k in ["loud", "quiet", "strike", "screech", "decoy", "burst", "stomp", "roar", "listen", "trail"]:
		cards.append({"key": "2", "name": k.to_upper(), "icon": k, "cd": 3.0, "max": 10.0})
	bar.set_slots(cards)
	await get_tree().process_frame
	ok(bar.size.x >= 11 * AbilityBar.CARD.x and bar.slots.size() == 11, "the bar sizes itself to its cards")
	ok(bar.position.x + bar.size.x <= get_viewport().get_visible_rect().size.x, "and sits inside the window")
	bar.set_slots([], false)
	ok(bar.size.x == 0.0, "an empty bar takes no room")
	print("UITEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
