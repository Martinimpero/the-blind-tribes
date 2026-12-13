extends Node
## The hunter's committed strike: a wind-up with an audible tell, a catch that resolves at the end of the wind-up (a hider who
## steps away in time is safe), slower movement while winding up, and a recovery before the next strike.
## Run: godot --headless --path . res://tests/strike_test.tscn
const SE = preload("res://scripts/sensory_event.gd")
var failed := 0
var world: Node
var h: Node3D
var v: Node3D
var step := 0
var t := 0.0
var tells := 0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("STRIKETEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	world = load("res://scenes/main.tscn").instantiate()
	add_child(world)
	SensoryBus.event_received.connect(func(ev):
		if ev.type == SE.Type.PLANT and ev.source_id == 1:
			tells += 1)

func _aim_at_victim(gap: float) -> void:
	v.global_position = h.global_position + Vector3(gap, 0, 0)
	h.look_at(Vector3(v.global_position.x, h.global_position.y, v.global_position.z), Vector3.UP)

func _physics_process(delta: float) -> void:
	t += delta
	h = get_node_or_null("Player") if get_node_or_null("Player") != null else world.get_node_or_null("Player")
	if h == null:
		return
	if not world.has_node("Player2"):
		world.spawn_player_for_slot(2)
		return
	v = world.get_node("Player2")
	match step:
		0:
			if t > 1.0:
				h.set_role("hunter")
				h.test_drive = true
				h.held = false
				_aim_at_victim(0.8)
				h.test_melee = true
				step = 1
				t = 0.0
		1:
			if t > 0.12:
				ok(not v.dead, "a strike does not catch at once: there is a wind-up")
				ok(h._windup > 0.0, "the hunter is winding up")
				ok(tells >= 1, "the wind-up is audible (the planting thud)")
				# the hider steps out of the way before the wind-up ends
				v.global_position = h.global_position + Vector3(6, 0, 0)
				step = 2
				t = 0.0
		2:
			if t > 0.5:
				ok(not v.dead, "a hider who moved away during the wind-up is not caught")
				h.test_melee = true       # inside the recovery: ignored
				step = 3
				t = 0.0
		3:
			if t > 0.3:
				ok(h._windup <= 0.0 and tells == 1, "a second strike inside the recovery does not start")
				step = 4
				t = 0.0
		4:
			if t > 1.4:
				_aim_at_victim(0.8)
				h.test_melee = true
				step = 5
				t = 0.0
		5:
			if t > 0.7:
				ok(not v.dead and v.hits == 1 and v.injured, "the first hit wounds the hider, it is not caught")
				step = 6
				t = 0.0
		6:
			if t > 1.6:
				_aim_at_victim(0.8)
				h.test_melee = true
				step = 7
				t = 0.0
		7:
			if t > 0.7:
				ok(v.dead, "a second hit catches the hider")
				print("STRIKETEST DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)
