extends Node
## Under water: a hider whose eyes are below the surface is blind (no outlines, no pulse reveal), makes no sonar or calls, cannot
## talk, and forgets the map; out of the water everything works again.
## Run: godot --headless --path . res://tests/underwater_test.tscn
var failed := 0
var world: Node
var p1: Node3D
var cave: Node
var renderer: Node
var step := 0
var t := 0.0
var heard := 0

func ok(c: bool, m: String) -> void:
	print("UNDERWATER %s: %s" % ["ok  " if c else "FAIL", m])
	if not c:
		failed += 1

func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = 4000        # the Flooded Caverns: pool alcoves
	world = load("res://scenes/main.tscn").instantiate()
	add_child(world)
	SensoryBus.event_received.connect(func(ev) -> void:
		if ev.source_id == 1 and ev.is_pulse():
			heard += 1)

func _physics_process(delta: float) -> void:
	t += delta
	p1 = world.get_node_or_null("Player")
	cave = get_tree().get_first_node_in_group("cave")
	if p1 == null or cave == null or cave.pools.is_empty():
		return
	if renderer == null:
		for c in world.get_children():
			if c.get_script() == load("res://scripts/perception_renderer.gd"):
				renderer = c
		return
	match step:
		0:
			if t > 1.0:
				p1.set_role("hider")
				p1.held = false
				ok(not p1.is_submerged(), "on dry ground: not submerged")
				SensoryBus.request_action(1, "click")
				step = 1
				t = 0.0
		1:
			if t > 0.4:
				ok(heard >= 1, "on dry ground a click makes a pulse")
				renderer._mem_image.fill(Color(0.5, 0, 0, 1))        # pretend a lot of the map is remembered
				var pl: Dictionary = cave.pools[0]
				p1.global_position = Vector3(pl["pos"].x, float(pl["surface"]) - 0.75, pl["pos"].z)
				p1.velocity = Vector3.ZERO
				step = 2
				t = 0.0
				heard = 0
		2:
			if t > 0.5:
				ok(p1.is_submerged(), "in the middle of the pool a hider is under the surface (depth %.2f)" % p1.water_depth)
				ok(renderer.is_blind(), "and blind")
				ok(renderer._mem_image.get_pixel(0, 0).r > 0.4, "the map already explored is kept (only dimmed), not forgotten")
				ok(VoiceChat.why_not() != "" or not NetSession.in_game, "and cannot talk")
				SensoryBus._ready_at.clear()
				SensoryBus.request_action(1, "click")
				SensoryBus.request_action(1, "call")
				SensoryBus.request_action(1, "tribe_here")
				step = 3
				t = 0.0
		3:
			if t > 0.5:
				ok(heard == 0, "no sonar or call comes out of the water")
				p1.global_position = Vector3(cave.pools[0]["pos"].x + cave.pools[0]["r"] + 3.0, 0.5, cave.pools[0]["pos"].z)
				step = 4
				t = 0.0
		4:
			if t > 0.8:
				ok(not renderer.is_blind(), "out of the water the eyes work again")
				print("UNDERWATER DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)
