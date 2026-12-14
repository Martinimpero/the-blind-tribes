extends Node
## Click and call, and the map that stays: the short click is silent, the long call is loud, the player's own scans stay drawn in the
## memory after the pulse is gone, and a place that was never scanned has no memory.
## Run: godot --headless --path . res://tests/map_memory_test.tscn
const Tuning = preload("res://resources/tuning.gd")
var failed := 0
var world: Node
var renderer: Node
var pl: Node3D
var step := 0
var t := 0.0

func ok(c: bool, what: String) -> void:
	if not c:
		failed += 1
	print("MEMTEST %s: %s" % ["ok  " if c else "FAIL", what])

func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	world = load("res://scenes/main.tscn").instantiate()
	add_child(world)

func _physics_process(delta: float) -> void:
	t += delta
	pl = world.get_node_or_null("Player")
	if pl == null:
		return
	if renderer == null:
		for c in world.get_children():
			if c.get_script() == load("res://scripts/perception_renderer.gd"):
				renderer = c
		return
	var T := Tuning.get_default() as Tuning
	match step:
		0:
			if t > 1.0:
				ok((T.radii["click"] as Vector2).x == 0.0, "the click is silent (nobody hears it)")
				ok((T.radii["call"] as Vector2).x >= 30.0, "the call is loud")
				ok(T.call_reveal_radius > 2.0 * T.click_reveal_radius * 0.9, "the call shows far more than the click")
				ok(T.memory_floor >= 0.15, "a remembered place stays visibly drawn")
				var cell: Vector2i = renderer.cave.world_to_cell(pl.global_position)
				ok(renderer.memory_at(cell) == 0.0, "before any scan the place has no memory")
				SensoryBus.request_action(pl.entity_id, "click")
				step = 1
				t = 0.0
		1:
			if t > 0.4:
				var cave = renderer.cave
				var cell: Vector2i = cave.world_to_cell(pl.global_position)
				ok(renderer.memory_at(cell) > 0.0, "a scan is remembered")
				var cdl: float = SensoryBus.cooldown_left(pl.entity_id, "click")
				ok(cdl > 4.0 and cdl <= 8.0, "the quiet sonar is on a medium cooldown (%.1f s left)" % cdl)
				ok(SensoryBus.cooldown_left(pl.entity_id, "call") == 0.0, "the loud sonar was not used")
				renderer.clear_marks()                      # the pulse is gone completely
				ok(renderer.memory_at(cell) > 0.0, "the memory outlives the pulse")
				var far: Vector2i = cave.world_to_cell(pl.global_position + Vector3(60, 0, 60))
				ok(renderer.memory_at(far) == 0.0, "somewhere never scanned is not remembered")
				for a in ["dig", "melee", "key2", "key3", "key4", "key5", "key6"]:
					ok(InputMap.has_action(a), "action %s exists" % a)
				print("MEMTEST DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)
