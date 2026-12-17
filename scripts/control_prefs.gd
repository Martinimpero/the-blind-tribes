class_name ControlPrefs
extends RefCounted
## Remappable controls. The defaults live in PlayerController.ensure_input_actions; what the player changed is kept in
## user://controls.cfg as one entry per action and applied on top of the defaults the first time the actions exist.
## One binding per action (a key or a mouse button); binding a key that another action uses swaps the two.
const PlayerCtl = preload("res://scripts/player_controller.gd")

static var path := "user://controls.cfg"          # the test points this elsewhere
## action, label, group: the order of the controls page
const ACTIONS := [
	["move_forward", "Move forward", "Movement"], ["move_back", "Move back", "Movement"],
	["move_left", "Move left", "Movement"], ["move_right", "Move right", "Movement"],
	["sprint", "Run (loud)", "Movement"], ["creep", "Creep (quiet)", "Movement"],
	["crawl_toggle", "Crawl", "Movement"], ["jump", "Jump / cling / glide", "Movement"],
	["dodge", "Dodge", "Movement"], ["interact", "Interact", "Movement"],
	["call", "Loud sonar", "Senses"], ["click", "Quiet sonar", "Senses"], ["dig", "Dig (hold)", "Senses"],
	["throw_stone", "Throw a stone", "Senses"], ["tribe_here", "Tribe: here", "Senses"], ["tribe_danger", "Tribe: danger", "Senses"],
	["key2", "Slot 2 (hunter: strike)", "Abilities"], ["key3", "Slot 3 (hunter: ability 1)", "Abilities"],
	["key4", "Slot 4 (hunter: ability 2)", "Abilities"],
]

static var _applied := false

static func events_of(action: String) -> Array:
	var out: Array = []
	if InputMap.has_action(action):
		for ev in InputMap.action_get_events(action):
			if ev is InputEventKey or ev is InputEventMouseButton:
				out.append(ev)
	return out

static func text_of(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		var code: int = k.physical_keycode if k.physical_keycode != 0 else k.keycode
		return OS.get_keycode_string(code)
	if ev is InputEventMouseButton:
		match (ev as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT: return "Left mouse"
			MOUSE_BUTTON_RIGHT: return "Right mouse"
			MOUSE_BUTTON_MIDDLE: return "Middle mouse"
		return "Mouse %d" % (ev as InputEventMouseButton).button_index
	return "?"

static func key_text(action: String) -> String:
	var evs := events_of(action)
	return text_of(evs[0]) if not evs.is_empty() else "unbound"

static func _same(a: InputEvent, b: InputEvent) -> bool:
	if a is InputEventKey and b is InputEventKey:
		return (a as InputEventKey).physical_keycode == (b as InputEventKey).physical_keycode
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return (a as InputEventMouseButton).button_index == (b as InputEventMouseButton).button_index
	return false

## Bind `ev` to `action`. Whoever held that binding gets the old one of `action` (a swap), so nothing is ever left unbound.
static func bind(action: String, ev: InputEvent) -> void:
	var old: Array = events_of(action)
	for entry in ACTIONS:
		var other: String = entry[0]
		if other == action or (action == "key2" and other == "melee"):
			continue
		for e in events_of(other):
			if _same(e, ev):
				InputMap.action_erase_events(other)
				if not old.is_empty():
					InputMap.action_add_event(other, old[0])
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, ev)
	if action == "key2":                        # the hunter's strike shares the 2 key with the first ability slot
		InputMap.action_erase_events("melee")
		InputMap.action_add_event("melee", ev)

static func make_key(code: int) -> InputEventKey:
	var k := InputEventKey.new()
	k.physical_keycode = code as Key
	return k

static func make_mouse(button: int) -> InputEventMouseButton:
	var m := InputEventMouseButton.new()
	m.button_index = button as MouseButton
	return m

static func save() -> void:
	var cf := ConfigFile.new()
	for entry in ACTIONS:
		var evs := events_of(entry[0])
		if evs.is_empty():
			continue
		var e: InputEvent = evs[0]
		if e is InputEventKey:
			cf.set_value("keys", entry[0], int((e as InputEventKey).physical_keycode))
		else:
			cf.set_value("mouse", entry[0], int((e as InputEventMouseButton).button_index))
	cf.save(path)

## Put the saved bindings on top of the defaults (once per run; the defaults must exist already).
static func apply_saved() -> void:
	if _applied:
		return
	_applied = true
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return
	for entry in ACTIONS:
		var a: String = entry[0]
		if not InputMap.has_action(a):
			continue
		if cf.has_section_key("keys", a):
			bind(a, make_key(int(cf.get_value("keys", a))))
		elif cf.has_section_key("mouse", a):
			bind(a, make_mouse(int(cf.get_value("mouse", a))))

static func reset_defaults() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for entry in ACTIONS:
		if InputMap.has_action(entry[0]):
			InputMap.erase_action(entry[0])          # ensure_input_actions only fills actions that do not exist
	if InputMap.has_action("melee"):
		InputMap.erase_action("melee")
	_applied = true
	PlayerCtl.ensure_input_actions()
