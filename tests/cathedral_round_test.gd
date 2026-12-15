extends Node
## A real round on an authored map (the scene sets map_seed; the Cathedral is 1000): the AI hunter leaves the den and travels the halls on the authored terrain, stays on
## the floor, and the round can be won. Run: godot --headless --path . res://tests/cathedral_round_test.tscn
@export var map_seed := 1000
var failed := 0
var t := 0.0
var step := 0
var pl: Node
var pred: Node
var start_pos := Vector3.ZERO
var far := 0.0
var min_y := 99.0
func ok(c: bool, m: String) -> void:
	print("CATHROUND %s: %s" % ["ok  " if c else "FAIL", m])
	if not c:
		failed += 1

func _ready() -> void:
	Telemetry.path = "user://telemetry/_cathedral_test.jsonl"
	NetSession.round_flag = true
	NetSession.terrain_seed = map_seed
	add_child(load("res://scenes/main.tscn").instantiate())

func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		return
	var rm := get_tree().get_first_node_in_group("round")
	if rm == null or t < 2.5:
		return
	if step == 0:
		rm.hide_s = 0.1
		rm.t_left = 0.1
		step = 1
		t = 2.5
	elif step == 1 and rm.state == rm.S.HUNT:
		pred = get_tree().get_first_node_in_group("predator")
		start_pos = pred.global_position
		var nest: Node3D = get_tree().get_nodes_in_group("player_spawn")[0]
		pl.global_position = nest.global_position + Vector3(0, 0.3, 0)          # the nest: the hunter has to come and look
		step = 2
		t = 0.0
	elif step == 2:
		far = maxf(far, pred.global_position.distance_to(start_pos))
		min_y = minf(min_y, pred.global_position.y)
		if t > 25.0:
			ok(far > 8.0, "the hunter travelled through the halls (%.1f m from where it started)" % far)
			ok(min_y > -1.0, "and stayed on the floor (lowest y %.2f)" % min_y)
			pl.health.catch_now()
			step = 3
	elif step == 3 and rm.state == rm.S.ENDED:
		ok(true, "the round ends on the authored map")
		Telemetry.path = "user://telemetry/rounds.jsonl"
		print("CATHROUND DONE failed=%d" % failed)
		get_tree().quit(1 if failed > 0 else 0)
