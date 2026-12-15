extends Node
## Close-range sight: another player within close_see_range, in line of sight and making noise is seen as a model (any role);
## silent, too far, or behind rock it is not seen, and the model goes when the noise stops.
## Run: godot --headless --path . res://tests/close_sight_test.tscn
const Propagation = preload("res://scripts/propagation.gd")
var failed := 0
var world: Node
var p1: Node3D
var p2: Node3D
var renderer: Node
var step := 0
var t := 0.0

func ok(c: bool, what: String) -> void:
	if not c:
		failed += 1
	print("CLOSESIGHT %s: %s" % ["ok  " if c else "FAIL", what])

func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	world = load("res://scenes/main.tscn").instantiate()
	add_child(world)

func _physics_process(delta: float) -> void:
	t += delta
	p1 = world.get_node_or_null("Player")
	if p1 == null:
		return
	if not world.has_node("Player2"):
		world.spawn_player_for_slot(2)
		return
	p2 = world.get_node("Player2")
	if renderer == null:
		for c in world.get_children():
			if c.get_script() == load("res://scripts/perception_renderer.gd"):
				renderer = c
		return
	if step >= 4:
		p1.held = false                 # the round's hiding period would keep a hunter held
	match step:
		0:
			if t > 1.0:
				p1.set_role("hider")
				p2.set_role("hider")
				p1.held = false
				p2.held = false
				p2.global_position = p1.global_position + Vector3(2.5, 0, 0)
				renderer._noise_t.clear()
				step = 1
				t = 0.0
		1:
			if t > 0.5:
				ok(not renderer._close.has(2), "silent and still: not seen")
				SensoryBus.request_action(p2.entity_id, "click")
				step = 2
				t = 0.0
		2:
			if t > 0.4:
				ok(renderer._close.has(2), "close, in line of sight and making noise: seen (hider sees hider)")
				step = 3
				t = 0.0
		3:
			if t > 2.0:
				ok(not renderer._close.has(2), "the model goes shortly after the noise stops")
				p1.set_role("hunter")
				p1.held = false
				step = 4
				t = 0.0
		4:
			if t > 7.0:                    # the click has a cooldown
				SensoryBus.request_action(p2.entity_id, "click")
				step = 5
				t = 0.0
		5:
			if t > 0.4:
				ok(renderer._close.has(2), "the hunter sees the noisy hider too")
				p2.global_position = p1.global_position + Vector3(14, 0, 0)
				renderer._noise_t[2] = Time.get_ticks_msec() / 1000.0
				step = 6
				t = 0.0
		6:
			if t > 0.3:
				ok(not renderer._close.has(2), "too far: not seen even while noisy")
				print("CLOSESIGHT DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)
