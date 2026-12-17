extends Node
## The tutorial: the guide advances only when the asked action is done, in order, and finishes; in a real solo run in the Cathedral
## it exists, there is no hunter, and nobody can be caught.
## Run: godot --headless --path . res://tests/tutorial_test.tscn
var failed := 0

func ok(c: bool, what: String) -> void:
	if not c:
		failed += 1
	print("TUTTEST %s: %s" % ["ok  " if c else "FAIL", what])

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _ready() -> void:
	NetSession.round_flag = true
	NetSession.tutorial = true
	NetSession.audio_room = true
	NetSession.terrain_seed = 1000
	var world: Node = load("res://scenes/main.tscn").instantiate()
	add_child(world)
	await _frames(30)
	var g: TutorialGuide = get_tree().get_first_node_in_group("never") as TutorialGuide
	for c in world.get_children():
		if c is TutorialGuide:
			g = c
	ok(g != null, "the guide exists in the tutorial")
	ok(get_tree().get_nodes_in_group("predator").is_empty(), "there is no hunter")
	var me := NetSync._local_player()
	ok(me != null and me.role == "hider", "the player is a hider")
	var rm: RoundManager = get_tree().get_first_node_in_group("round")
	await _frames(60)
	ok(rm != null and rm.state == RoundManager.S.HUNT and rm.t_left > 1000.0, "no clock runs out (audio-room round)")
	var order: Array[String] = []
	for s in g._steps:
		order.append(s["id"])
	ok(order == ["move", "quiet", "loud", "read", "glide", "dig", "abilities", "round"], "the steps run in the intended order")
	ok(g._i == 0, "starts on step 1")
	await _frames(5)
	ok(g._i == 0, "idle time does not advance it")
	me.global_position += Vector3(5, 0, 0)
	await _frames(3)
	ok(g._i == 1, "walking away completes MOVE")
	Input.action_press("click")
	await _frames(2)
	Input.action_release("click")
	await _frames(2)
	ok(g._i == 2, "quiet sonar completes step 2")
	Input.action_press("call")
	await _frames(2)
	Input.action_release("call")
	await _frames(2)
	ok(g._i == 3, "loud sonar completes step 3")
	# the remaining steps through the checker directly (the held-key ones need real frames in the air)
	g._i = 3
	g._show()
	ok(not g.step_done("round", 0.1, me), "ENTER is required to finish the round card")
	var d := 0.0
	g._held["dig"] = 0.0
	Input.action_press("dig")
	await _frames(1)
	var done := false
	for i in 20:
		done = g.step_done("dig", 0.1, me)
	Input.action_release("dig")
	ok(done, "holding dig for a second completes DIG")
	g._i = 6
	g._show()
	Input.action_press("key2")
	var a: bool = g.step_done("abilities", 0.1, me)
	Input.action_release("key2")
	await _frames(1)
	Input.action_press("key3")
	var b: bool = g.step_done("abilities", 0.1, me)
	Input.action_release("key3")
	ok(not a and b, "abilities need both keys")
	g._i = 7
	g._advance()
	ok(g._done and g._title.text == "READY", "the last step ends the tutorial")
	NetSession.tutorial = false
	NetSession.audio_room = false
	print("TUTTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
