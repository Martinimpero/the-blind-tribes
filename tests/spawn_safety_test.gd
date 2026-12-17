extends Node
## Nobody may fall off the map at the start of a game. On every authored map and a spread of generated seeds, a hider and a hunter body
## are put on each place a round can start them (spawns, hider spots, the hunter's start) exactly as the round manager does it
## (the spot + 5 cm), left to settle for a second, and must be standing on the ground inside the map.
## Run: godot --headless --path . res://tests/spawn_safety_test.tscn   (SPAWN_SEEDS="1,2,3" to choose seeds)
var failed := 0
var seeds: Array = [1000, 2000, 3000, 4000, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20]
var world: Node
var bad: Array = []
var checked := 0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("SPAWNTEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.my_loadout = NetSession.DEFAULT_LOADOUT.duplicate(true)
	if OS.get_environment("SPAWN_SEEDS") != "":
		seeds = []
		for s in OS.get_environment("SPAWN_SEEDS").split(","):
			seeds.append(int(s))
	Engine.time_scale = 4.0
	await _run()

func _run() -> void:
	for s in seeds:
		NetSession.terrain_seed = s
		world = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var cave := get_tree().get_first_node_in_group("cave")
		var pl: CharacterBody3D = get_tree().get_first_node_in_group("players")
		var pred := get_tree().get_first_node_in_group("predator")
		if pred != null:
			pred.queue_free()
		var spots: Array = []
		for slot in [1, 2]:
			var n := cave.get_node_or_null("spawn_%d" % slot)
			if n != null:
				spots.append(["spawn_%d" % slot, (n as Node3D).global_position])
		for p in cave.marker_positions("feeding_spot"):
			spots.append(["hider spot", p])
		for p in cave.marker_positions("predator_waypoint"):
			spots.append(["hunter spot", p])
		for role in ["hider", "hunter"]:
			pl.set_role(role)
			pl.held = false
			for sp in spots:
				pl.global_position = cave.grounded(sp[1] as Vector3) + Vector3.UP * 0.05
				pl.velocity = Vector3.ZERO
				var dipped := false
				for i in 45:
					await get_tree().physics_frame
					dipped = dipped or pl.global_position.y < -2.5
				checked += 1
				var y: float = pl.global_position.y
				if dipped or y < -1.9 or y > 6.0 or not pl.is_on_floor():
					bad.append("seed %d %s at %s (%s): ended at y %.2f, on floor %s" % [s, role, str(sp[1]), sp[0], y, str(pl.is_on_floor())])
		print("SPAWNTEST seed %d: %d places x 2 roles checked" % [s, spots.size()])
		world.queue_free()
		await get_tree().process_frame
	Engine.time_scale = 1.0
	for b in bad:
		print("SPAWNTEST BAD ", b)
	ok(bad.is_empty(), "nobody falls off the map or lands in the air: %d bad of %d placements" % [bad.size(), checked])
	print("SPAWNTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
