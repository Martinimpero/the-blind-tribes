extends Node
## Headless solo test of the hide-and-seek round (stage 1): states, hunter held back during the hiding period, hiders placed
## outside the nest, capture = one hunter hit, hunter wins when everyone is caught, hiders win on the timer, nest hiding is
## not allowed. Run: godot --headless --path . res://tests/round_test.tscn
var failed := 0
var world: Node
var rm: Node
var pl: Node
var hunter: Node
var step := 0
var t := 0.0
var phase := "A"

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("ROUNDTEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	_start_world(3.0, 6.0)

func _start_world(hide_s: float, hunt_s: float) -> void:
	world = load("res://scenes/main.tscn").instantiate()
	add_child(world)
	rm = get_tree().get_first_node_in_group("round")
	if rm != null:
		rm.hide_s = hide_s
		rm.hunt_s = hunt_s
	step = 0
	t = 0.0

func _physics_process(delta: float) -> void:
	t += delta
	if phase == "wait":
		return
	if rm == null:
		ok(false, "a round manager exists in round mode")
		get_tree().quit(1)
		return
	pl = get_tree().get_first_node_in_group("players")
	hunter = get_tree().get_first_node_in_group("predator")
	if pl == null or hunter == null:
		return
	if phase == "A":
		_phase_a()
	elif phase == "B":
		_phase_b()
	elif phase == "C":
		_phase_c()

func _phase_a() -> void:
	match step:
		0:
			if t > 0.5:
				ok(rm.state == rm.S.HIDING, "the round starts with the hiding period")
				ok(hunter.frozen, "the hunter is held back while the hiders hide")
				var cave := get_tree().get_first_node_in_group("cave")
				ok(not cave.in_start_chamber(pl.global_position), "the hider starts outside the nest")
				ok(get_tree().get_nodes_in_group("food").is_empty() and get_tree().get_nodes_in_group("prey").is_empty(), "no food and no prey in round mode")
				ok(get_tree().get_first_node_in_group("chamber") == null, "no start chamber session")
				ok(get_tree().get_nodes_in_group("burrowers").is_empty() and not world.has_node("Burrower"), "no burrower in round mode")
				step = 1
		1:
			if t > 3.8:
				ok(rm.state == rm.S.HUNT, "the hunt starts when the hiding period ends")
				ok(not hunter.frozen, "the hunter is released")
				step = 2
		2:
			# the hunter hits the hider once: caught, and with nobody left the hunter wins
			pl.health.take_hit(hunter)
			ok(pl.hits == 1 and pl.injured and not pl.dead, "the first hit wounds the hider")
			pl.health.take_hit(hunter)
			ok(pl.hits == 1 and not pl.dead, "a second hit right after the first does not count (a moment to get away)")
			step = 20
			t = 0.0
		20:
			if t > 1.7:
				pl.health.take_hit(hunter)
				step = 3
				t = 0.0
		3:
			if t > 0.4:
				ok(pl.dead, "the second hit is a capture")
				ok(rm.state == rm.S.ENDED and rm.hunter_won, "everyone caught: the hunter wins")
				ok(rm.won and not rm.lost and rm.result_title == "YOU WERE CAUGHT", "the result screen says so (%s)" % rm.result_title)
				ok(rm.report.size() == 1 and not rm.report[0]["hunter"] and int(rm.report[0]["pts"]) == 0 and str(rm.report[0]["fate"]).begins_with("caught at"), "summary: the caught hider earns nothing and says when (%s)" % str(rm.report))
				ok(rm.scores_text.contains("hider") and rm.scores_text.contains("+0"), "summary text lists the hider (%s)" % rm.scores_text)
				phase = "wait"
				world.queue_free()
				await get_tree().process_frame
				await get_tree().process_frame
				phase = "B"
				_start_world(1.0, 3.0)

func _phase_b() -> void:
	match step:
		0:
			if t > 4.8:
				ok(rm.state == rm.S.ENDED and not rm.hunter_won, "the timer runs out with a hider alive: the hiders survive")
				ok(rm.result_title == "YOU SURVIVED", "the result says so (%s)" % rm.result_title)
				ok(rm.report.size() == 1 and rm.report[0]["fate"] == "survived" and int(rm.report[0]["pts"]) == 2, "summary: the survivor earns 2 (%s)" % str(rm.report))
				phase = "wait"
				world.queue_free()
				await get_tree().process_frame
				await get_tree().process_frame
				phase = "C"
				_start_world(1.0, 30.0)

func _phase_c() -> void:
	match step:
		0:
			if t > 1.5:
				var cave := get_tree().get_first_node_in_group("cave")
				rm.nest_grace_s = 1.0
				pl.global_position = cave.get_node("deposit").global_position + Vector3(0, 0.05, 0)
				ok(cave.in_start_chamber(pl.global_position), "the test put the hider in the nest")
				step = 1
				t = 0.0
		1:
			if t > 2.5:
				ok(pl.dead, "hiding in the nest counts as caught after the grace time")
				print("ROUNDTEST DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)
