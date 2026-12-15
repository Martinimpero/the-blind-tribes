extends Node
## DEV audio test room: a round with everybody a hider, no hunter, no predator, no timer, nobody caught.
## Run: godot --headless --path . res://tests/audio_room_test.tscn
var failed := 0
var t := 0.0
var done := false
func ok(c: bool, m: String) -> void:
	print("AUDIOROOM %s: %s" % ["ok  " if c else "FAIL", m])
	if not c:
		failed += 1

func _ready() -> void:
	NetSession.audio_room = true
	NetSession.round_flag = true
	NetSession.terrain_seed = 1000
	add_child(load("res://scenes/main.tscn").instantiate())

func _physics_process(delta: float) -> void:
	t += delta
	var rm := get_tree().get_first_node_in_group("round")
	if rm == null or done or t < 3.0:
		return
	done = true
	var players := get_tree().get_nodes_in_group("players")
	var all_hiders := true
	for p in players:
		if p.role != "hider":
			all_hiders = false
	ok(players.size() >= 1 and all_hiders, "every player is a hider")
	ok(get_tree().get_first_node_in_group("predator") == null or get_tree().get_first_node_in_group("predator").is_queued_for_deletion(), "there is no AI hunter")
	ok(rm.state == rm.S.HUNT and rm.t_left > 3000.0, "the round is live with no timer running down")
	var me: Node = players[0]
	var cave := get_tree().get_first_node_in_group("cave")
	me.global_position = (me.global_position * 0.0) + (cave.marker_positions("player_spawn")[0] if cave != null else Vector3.ZERO)
	await get_tree().create_timer(10.0).timeout      # standing in the nest for 10 s would get a hider caught in a normal round
	ok(not me.dead and rm.state == rm.S.HUNT, "nobody is caught in the nest and the round does not end")
	# a hider's chitter is audible to the other hiders in this room (to the speaker it is not)
	print("AUDIOROOM DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
