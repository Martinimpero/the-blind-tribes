class_name TutorialGuide
extends CanvasLayer
## The tutorial: a solo run in the Cathedral with no hunter and no clock. A card at the top asks for one action at a time and moves on
## when the player has done it (walk, quiet sonar, loud sonar, read the outlines, glide, dig, both abilities), then explains the round.
## Esc opens the normal pause menu, which can leave at any time.

## Each step: id, title, instruction (keys are read from the current bindings), and how it is done.
static func steps() -> Array:
	var k := func(a: String) -> String: return ControlPrefs.key_text(a)
	return [
		{"id": "move", "title": "MOVE", "text": "Walk with %s %s %s %s. Hold %s to run (louder), %s to creep (quieter). Walk a few steps." % [k.call("move_forward"), k.call("move_left"), k.call("move_back"), k.call("move_right"), k.call("sprint"), k.call("creep")]},
		{"id": "quiet", "title": "QUIET SONAR", "text": "You cannot see. Press %s: a short-range sonar that nobody hears. It outlines the rock around you and fades." % k.call("click")},
		{"id": "loud", "title": "LOUD SONAR", "text": "Press %s: it shows far more, but everyone within earshot hears it. Seeing is a risk." % k.call("call")},
		{"id": "read", "title": "READ THE OUTLINES", "text": "Brown is earth, yellow sediment, grey rock, purple ancient masonry (cannot be dug), blue water. Each also has its own pattern. White rings are sounds. Scan again, then press Enter.", "confirm": true},
		{"id": "glide", "title": "JUMP AND GLIDE", "text": "Press %s to jump, then hold it in the air to glide. Press it twice next to a wall to cling." % k.call("jump")},
		{"id": "dig", "title": "DIG", "text": "Face earth or soft rock and hold %s. Digging is loud and shakes the ground, but hiders dig tunnels the hunter does not fit in." % k.call("dig")},
		{"id": "abilities", "title": "YOUR TWO ABILITIES", "text": "Press %s and %s to use the two abilities you brought. Choose them in the menu or the lobby before a round." % [k.call("key2"), k.call("key3")]},
		{"id": "round", "title": "A ROUND", "text": "One player is the hunter and the rest hide for 20 s while the hunter is held back and deaf. Then the hunter has 4 minutes to catch every hider with two hits. Stay free to the end and the hiders win. Press Enter to finish.", "confirm": true},
	]

var _steps: Array = steps()
var _i := 0
var _done := false
var _card := PanelContainer.new()
var _title := Label.new()
var _text := Label.new()
var _count := Label.new()
var _start_pos := Vector3.ZERO
var _have_start := false
var _held := {"glide": 0.0, "dig": 0.0}
var _pressed := {}
var _scan := 0
var _flash := 0.0

func _ready() -> void:
	layer = 5
	_card.add_theme_stylebox_override("panel", UiTheme.slab(Color(0.04, 0.034, 0.04, 0.92), UiTheme.BRONZE, 2, 10))
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.offset_top = 70
	_card.custom_minimum_size = Vector2(620, 0)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_card.add_child(box)
	_count.add_theme_color_override("font_color", Color(0.70, 0.66, 0.60))
	_title.add_theme_font_override("font", UiTheme.title_font())
	_title.add_theme_font_size_override("font_size", 26)
	_title.add_theme_color_override("font_color", UiTheme.ACCENT)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 16)
	for l in [_count, _title, _text]:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l)
	add_child(_card)
	_show()

func _show() -> void:
	var s: Dictionary = _steps[_i]
	_count.text = "TUTORIAL   step %d of %d" % [_i + 1, _steps.size()]
	_title.text = s["title"]
	_text.text = s["text"]
	_have_start = false
	_held = {"glide": 0.0, "dig": 0.0}
	_pressed = {}
	_scan = 0

func _advance() -> void:
	_i += 1
	if _i >= _steps.size():
		_done = true
		_count.text = "TUTORIAL COMPLETE"
		_title.text = "READY"
		_text.text = "Esc, then Quit to menu, returns to the menu. Host a game or play solo when you are ready."
		return
	_show()

## What counts as having done the step; `d` is the time since the last call. Separate from _process so the test can drive it.
func step_done(id: String, d: float, me: Node) -> bool:
	match id:
		"move":
			if not _have_start:
				_start_pos = me.global_position
				_have_start = true
			return me.global_position.distance_to(_start_pos) > 4.0
		"quiet":
			return Input.is_action_just_pressed("click")
		"loud":
			return Input.is_action_just_pressed("call")
		"read":
			if Input.is_action_just_pressed("click") or Input.is_action_just_pressed("call"):
				_scan += 1
			return _scan >= 1 and Input.is_key_pressed(KEY_ENTER)
		"glide":
			if Input.is_action_pressed("jump") and not me.is_on_floor():
				_held["glide"] += d
			return _held["glide"] > 0.5
		"dig":
			if Input.is_action_pressed("dig"):
				_held["dig"] += d
			return _held["dig"] > 1.0
		"abilities":
			if Input.is_action_just_pressed("key2"):
				_pressed["key2"] = true
			if Input.is_action_just_pressed("key3"):
				_pressed["key3"] = true
			return _pressed.size() >= 2
		"round":
			return Input.is_key_pressed(KEY_ENTER)
	return false

func _process(delta: float) -> void:
	if _done:
		return
	var me := NetSync._local_player()
	if me == null or get_tree().paused:
		return
	if step_done(String(_steps[_i]["id"]), delta, me):
		_advance()
