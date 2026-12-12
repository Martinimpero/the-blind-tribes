extends Node
## Optional stillness rule: with the lobby option on, a hider who stays still gives itself away with a call; moving restarts the
## clock; with the option off nothing happens. Run: godot --headless --path . res://tests/round_still_test.tscn
const SE = preload("res://scripts/sensory_event.gd")
var failed := 0
var world: Node
var rm: Node
var pl: Node3D
var t := 0.0
var step := 0
var calls := 0
var early_done := false

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("STILLTEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	NetSession.still_call = false
	world = load("res://scenes/main.tscn").instantiate()
	add_child(world)
	rm = get_tree().get_first_node_in_group("round")
	rm.hide_s = 0.5
	rm.hunt_s = 100.0
	rm.still_s = 1.5
	rm.still_period_s = 1.0
	SensoryBus.event_received.connect(func(ev):
		if ev.type == SE.Type.TRIBE_CALL and ev.source_id == 1:
			calls += 1)

func _physics_process(delta: float) -> void:
	t += delta
	pl = get_tree().get_first_node_in_group("players")
	if pl == null or rm.state == rm.S.ENDED and step < 9:
		return
	match step:
		0:
			if rm.state == rm.S.HUNT:
				step = 1
				t = 0.0
		1:
			if t > 3.5:
				ok(calls == 0, "option off: a hider who stays still makes no sound")
				NetSession.still_call = true
				step = 2
				t = 0.0
				calls = 0
		2:
			if t > 1.0 and not early_done:
				early_done = true
				ok(calls == 0, "option on: nothing before the stillness limit")
			if t > 3.4:
				ok(calls >= 1, "option on: a hider still for longer than the limit calls out (%d calls)" % calls)
				step = 3
				t = 0.0
		3:
			pl.global_position += Vector3(1.0, 0, 0)    # moving restarts the clock
			calls = 0
			step = 4
			t = 0.0
		4:
			if t > 1.0:
				ok(calls == 0, "moving restarts the stillness clock")
				print("STILLTEST DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)
