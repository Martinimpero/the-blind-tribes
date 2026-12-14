extends Node
## The AI hunter and the countermeasures: a hider's screech deafens it (it ignores sounds for a while), and when it is in the
## hunt close to where it last heard somebody it stomps (a sensory event, with the same tell as a human hunter).
## Run: godot --headless --path . res://tests/ability_ai_test.tscn
const SE = preload("res://scripts/sensory_event.gd")
var failed := 0
var world: Node
var rm: Node
var step := 0
var t := 0.0
var stomps := 0
var plants := 0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("AIABILITYTEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	world = load("res://scenes/main.tscn").instantiate()
	add_child(world)
	rm = get_tree().get_first_node_in_group("round")
	rm.hide_s = 0.5
	rm.hunt_s = 60.0
	SensoryBus.event_received.connect(func(ev):
		if ev.type == SE.Type.STOMP:
			stomps += 1
		elif ev.type == SE.Type.PLANT:
			plants += 1)

func _physics_process(delta: float) -> void:
	t += delta
	var pl := get_tree().get_first_node_in_group("players")
	var ai := get_tree().get_first_node_in_group("predator")
	if pl == null or ai == null:
		return
	match step:
		0:
			if rm.state == rm.S.HUNT and t > 1.0:
				pl.global_position = ai.global_position + Vector3(5, 0, 0)
				SensoryBus.request_action(pl.entity_id, "screech")
				step = 1
				t = 0.0
		1:
			if t > 0.3:
				ok(ai._deaf_left > 2.0, "the AI hunter that hears a screech is deafened (%.1f s)" % ai._deaf_left)
				step = 2
				t = 0.0
		2:
			if t > 3.6:
				ok(ai._deaf_left <= 0.0, "its hearing comes back")
				# it is hunting a sound a few metres away: it stomps
				pl.global_position = ai.global_position + Vector3(40, 0, 0)
				ai.state = ai.S.HUNT
				ai.has_target = true
				ai.target = ai.global_position + Vector3(3, 0, 0)
				ai._last_perceived = ai._t
				ai._state_t = 0.0
				step = 3
				t = 0.0
		3:
			ai._last_perceived = ai._t
			if stomps >= 1 or t > 3.0:
				ok(plants >= 1 and stomps >= 1, "the AI hunter stomps with a wind-up tell (plants %d, stomps %d)" % [plants, stomps])
				ok(ai._stomp_ready_at > 0.0, "and then has a cooldown")
				print("AIABILITYTEST DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)
