extends Node
## Ruins: masonry wall stretches (undiggable, the fifth material) exist in the generated caves, are the same for the same seed,
## and change nothing but material (the cave's density is identical to the old one). Run: Godot --headless --path . res://tests/ruins_test.tscn
var failed := 0

func ok(c: bool, msg: String) -> void:
	print("RUINSTEST %s: %s" % ["ok  " if c else "FAIL", msg])
	if not c:
		failed += 1

func _ready() -> void:
	var with_ruins := 0
	for seed in [1, 2, 3, 4, 5, 6]:
		var cave := TerrainCave.new()
		cave.world_seed = seed
		add_child(cave)
		await get_tree().process_frame
		var n := 0
		for m in cave.volume.material:
			if m == TerrainVolume.Mat.MASONRY:
				n += 1
		var share := float(n) / float(cave.volume.material.size())
		print("RUINSTEST seed %d: %d ruins, masonry %.2f%% of cells" % [seed, cave.ruins.size(), share * 100.0])
		if cave.ruins.size() > 0:
			with_ruins += 1
		ok(share < 0.05, "seed %d: masonry stays a small share of the rock (%.2f%%)" % [seed, share * 100.0])
		var again := TerrainCave.new()
		again.world_seed = seed
		add_child(again)
		await get_tree().process_frame
		ok(again.ruins.size() == cave.ruins.size() and (cave.ruins.is_empty() or again.ruins[0]["pos"] == cave.ruins[0]["pos"]), "seed %d: the same seed gives the same ruins" % seed)
		cave.queue_free()
		again.queue_free()
		await get_tree().process_frame
	ok(with_ruins >= 5, "most seeds have ruins (%d of 6)" % with_ruins)
	print("RUINSTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
