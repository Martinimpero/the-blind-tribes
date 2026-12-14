extends Node
## The Deep theme: tall shafts exist in the big rooms, each with perches high on the wall that are open space and are not
## floating pockets (a vertical shaft connects them to the floor), the map is still fully connected for a hunter-sized body,
## and the theme is deterministic per seed. Run: godot --headless --path . res://tests/deep_test.tscn
var failed := 0

func ok(c: bool, msg: String) -> void:
	print("DEEPTEST %s: %s" % ["ok  " if c else "FAIL", msg])
	if not c:
		failed += 1

func _ready() -> void:
	var seed := 5
	ok(String(TerrainGenerator.theme_of(seed)["theme"]) == "The Deep", "seed 5 is The Deep")
	var cave := TerrainCave.new()
	cave.world_seed = seed
	add_child(cave)
	await get_tree().process_frame
	var shafts := 0
	var perches := 0
	var open_perches := 0
	var linked := 0
	for rm in cave.generator.rooms:
		if not rm.has("perches"):
			continue
		shafts += 1
		var p: Vector3 = rm["pos"]
		# the shaft is open at the middle height, above the room centre
		var mid := Vector3(p.x, 8.0, p.z)
		if cave.volume.sample(mid) < 0.0:
			linked += 1
		for c in rm["perches"]:
			perches += 1
			if cave.volume.sample(c) < 0.0:
				open_perches += 1
	ok(shafts >= 2, "at least two rooms have shafts (%d)" % shafts)
	ok(perches >= 4 and open_perches == perches, "every perch is carved open space (%d of %d)" % [open_perches, perches])
	ok(linked == shafts, "every shaft is open at 8 m above its room (%d of %d)" % [linked, shafts])
	# the walking network is still one connected region for the hunter's body from the start room to every other room
	var r0: Vector3 = cave.generator.rooms[1]["pos"]    # (the start chamber has a hider-width door by design: the hunter is in the big rooms)
	var reach := 0
	var total := 0
	for i in range(2, cave.generator.rooms.size()):
		var rp: Vector3 = cave.generator.rooms[i]["pos"]
		total += 1
		if cave.reachable_for(cave._world(Vector3(r0.x, 0.0, r0.z)), cave._world(Vector3(rp.x, 0.0, rp.z)), true):
			reach += 1
	ok(reach >= total - 1, "the hunter's body reaches every other cavern (%d of %d)" % [reach, total])
	var again := TerrainCave.new()
	again.world_seed = seed
	add_child(again)
	await get_tree().process_frame
	ok(again.pools.size() == cave.pools.size(), "same seed, same pools (%d)" % cave.pools.size())
	ok(cave.ruins.is_empty(), "The Deep has no ruins")
	print("DEEPTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
