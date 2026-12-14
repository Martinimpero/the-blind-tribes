extends Node
## Sensory map clean-up: rings that would start on top of each other are merged (a run of footsteps does not pile circles up),
## a stronger sound from the same place still gets its ring, and the map has its material colours and a water colour.
## Run: godot --headless --path . res://tests/ring_merge_test.tscn
var failed := 0
var world: Node
var renderer: Node
var step := 0
var t := 0.0

func ok(c: bool, what: String) -> void:
	if not c:
		failed += 1
	print("RINGTEST %s: %s" % ["ok  " if c else "FAIL", what])

func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	world = load("res://scenes/main.tscn").instantiate()
	add_child(world)

func _physics_process(delta: float) -> void:
	t += delta
	if renderer == null:
		for c in world.get_children():
			if c.get_script() == load("res://scripts/perception_renderer.gd"):
				renderer = c
		return
	match step:
		0:
			if t > 1.0:
				var o := Vector3(5, 0, 5)
				ok(renderer.add_ping(o, 4.0, 0.5, 1), "the first ring is drawn")
				ok(not renderer.add_ping(o + Vector3(0.5, 0, 0), 4.0, 0.4, 1), "a weaker ring of the same kind on top of it is merged")
				ok(renderer.add_ping(o + Vector3(0.5, 0, 0), 6.0, 0.9, 1), "a stronger sound from the same place still gets its ring")
				ok(renderer.add_ping(o + Vector3(0.5, 0, 0), 4.0, 0.4, 2), "a ring of another kind (tremor) is kept")
				ok(renderer.add_ping(o + Vector3(8, 0, 0), 4.0, 0.4, 1), "a ring somewhere else is kept")
				step = 1
				t = 0.0
		1:
			if t > 0.7:
				ok(renderer.add_ping(Vector3(5, 0, 5), 4.0, 0.4, 1), "after half a second the place is free again")
				var sh: Shader = load("res://shaders/perception.gdshader")
				var code := sh.code
				ok(code.contains("water_col") and code.contains("MAT_GAIN"), "the shader has the water response and the material responses")
				print("RINGTEST DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)
