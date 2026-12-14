extends Node
## Solo headless test (M4.1): the lead's control map is bound, and the left mouse button (melee)
## never digs. Run: godot --headless --path . res://tests/controls_test.tscn
var t := 0.0
var step := 0
var failed := 0
var pl: Node
var cave: Node
var prey: Node
var ts: TerrainSync

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("CTRLTEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _key(action: String) -> int:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return e.physical_keycode
	return -1

func _has_key(code: int) -> bool:
	for a in InputMap.get_actions():
		for e in InputMap.action_get_events(a):
			if e is InputEventKey and e.physical_keycode == code and not String(a).begins_with("ui_"):
				return true
	return false

func _mouse(action: String) -> int:
	for e in InputMap.action_get_events(action):
		if e is InputEventMouseButton:
			return e.button_index
	return -1

func _ready() -> void:
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())

func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		cave = get_tree().get_first_node_in_group("cave")
		ts = get_tree().get_first_node_in_group("terrain_sync")
		return
	match step:
		0:
			if t < 1.5:
				return
			ok(_key("click") == KEY_1 and _mouse("click") == -1, "1 = quiet sonar (no mouse button)")
			ok(_mouse("call") == MOUSE_BUTTON_LEFT and _key("call") == -1, "left mouse = loud sonar, no key")
			ok(_mouse("dig") == MOUSE_BUTTON_RIGHT and _key("dig") == -1, "right mouse (hold) = dig, no key")
			ok(not _has_key(KEY_Q) and not _has_key(KEY_E), "Q and E are not bound to anything")
			ok(_key("melee") == KEY_2, "2 = hunter strike")
			ok(not InputMap.has_action("pounce") and not InputMap.has_action("cling") and not InputMap.has_action("glide"), "no separate lunge, cling or glide keys")
			ok(_key("jump") == KEY_SPACE, "Space = jump (also cling, let go, glide)")
			ok(_key("interact") == KEY_F, "F = interact")
			ok(_key("dodge") == KEY_ALT, "Alt = dodge")
			ok(_key("tribe_here") == KEY_Z and _key("tribe_danger") == KEY_X, "Z / X tribe calls kept")
			ok(_key("jump") != _key("dodge") and _key("click") != _key("jump"), "no two actions share a key")
			# melee against the wall: face the rock, strike, no edit may result
			pl.test_drive = true
			pl.global_position = cave.get_node("deposit").global_position + Vector3(0, 0.05, 0)
			pl.test_dir = Vector2(0, -1)
			step = 1
			t = 0.0
		1:
			if t > 4.0:
				pl.test_dir = Vector2.ZERO
				step = 2
				t = 0.0
		2:
			if t > 0.4:
				var before := ts.edit_log.size()
				pl.test_melee = true
				step = 3
				t = 0.0
				set_meta("before", before)
		3:
			if t > 1.5:
				ok(ts.edit_log.size() == int(get_meta("before")), "melee against a wall does not dig (%d edits)" % ts.edit_log.size())
				var preys := get_tree().get_nodes_in_group("prey")
				if preys.is_empty():
					ok(false, "a prey exists to strike")
					_done()
					return
				prey = preys[0]
				var fwd: Vector3 = -pl.global_transform.basis.z
				prey.global_position = pl.global_position + fwd * 0.8
				pl.test_melee = true
				step = 4
				t = 0.0
		4:
			if t > 0.5:
				ok(not is_instance_valid(prey) or prey.is_queued_for_deletion(), "melee strike hit the prey in front")
				_done()

func _done() -> void:
	print("CTRLTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
