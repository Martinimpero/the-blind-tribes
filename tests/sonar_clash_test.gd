extends Node
## Sonar clash: two players whose clicks go off within two seconds of each other, inside each other's reach and in line of sight,
## see each other for a moment. A click alone, a click too late, or a click too far away show nothing.
## Run: godot --headless --path . res://tests/sonar_clash_test.tscn
var failed := 0
var world: Node
var p1: Node3D
var p2: Node3D
var renderer: Node
var perception: Node
var step := 0
var t := 0.0

func ok(c: bool, what: String) -> void:
	if not c:
		failed += 1
	print("CLASHTEST %s: %s" % ["ok  " if c else "FAIL", what])

func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	world = load("res://scenes/main.tscn").instantiate()
	add_child(world)

func _markers_of(id: int) -> int:
	var n := 0
	for e in renderer._silhouettes:
		if int(e["id"]) == id:
			n += 1
	return n

func _click(p: Node3D) -> void:
	SensoryBus.request_action(p.entity_id, "click")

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
			if c.get_script() == load("res://scripts/player_perception.gd"):
				perception = c
		return
	match step:
		0:
			if t > 1.0:
				p1.set_role("hunter")
				p1.held = false
				p2.global_position = p1.global_position + Vector3(2.5, 0, 0)
				renderer.clear_marks()
				_click(p1)
				step = 1
				t = 0.0
		1:
			if t > 0.4:
				ok(_markers_of(2) == 0, "my click alone shows nothing")
				_click(p2)
				step = 2
				t = 0.0
		2:
			if t > 0.4:
				ok(_markers_of(2) >= 1, "both clicked close together: I see the other player")
				step = 3
				t = 0.0
		3:
			if t > 3.0:
				renderer.clear_marks()
				perception._clashed.clear()
				_click(p1)
				step = 4
				t = 0.0
		4:
			if t > 2.4:
				_click(p2)         # more than two seconds after mine: no clash
				step = 5
				t = 0.0
		5:
			if t > 0.4:
				ok(_markers_of(2) == 0, "a click too long after mine is no clash")
				renderer.clear_marks()
				perception._clashed.clear()
				perception._pulse_log.clear()
				p2.global_position = p1.global_position + Vector3(30, 0, 0)
				_click(p1)
				step = 6
				t = 0.0
		6:
			if t > 1.2:
				_click(p2)
				step = 7
				t = 0.0
		7:
			if t > 0.4:
				ok(_markers_of(2) == 0, "two clicks far apart are no clash")
				print("CLASHTEST DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)
