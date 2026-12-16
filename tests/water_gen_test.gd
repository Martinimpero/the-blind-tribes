extends Node
## Headless test (M9.3): grotto pools in the generated caves. For seeds 1 to 8 (every style twice): there are pools, each
## a real basin in the floor with water over it, closed to path-finding (creatures cannot enter), a dry rim around it
## that can be walked to from the start chamber, and every room is still reachable. Run:
## godot --headless --path . res://tests/water_gen_test.tscn
var failed := 0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("WATERGEN %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	await get_tree().process_frame
	var total := 0
	for seed_v in range(1, 9):
		var cave := TerrainCave.new()
		cave.world_seed = seed_v
		add_child(cave)
		var style: String = TerrainGenerator.profile_for(seed_v)["name"]
		var n: int = cave.pools.size()
		total += n
		ok(n >= 1, "seed %d (%s): %d pool(s)" % [seed_v, style, n])
		var start: Vector3 = cave._room_pos(0)
		var steep := 0
		for w in cave.all_water():
			if rad_to_deg(atan(float(w["depth"]) * PI / (2.0 * float(w["r"])))) > 30.0:
				steep += 1
		ok(steep == 0, "  no basin side is steeper than 30 degrees, so nobody is trapped in the water (%d too steep)" % steep)
		for p in cave.pools:
			var pos: Vector3 = p["pos"]
			var r: float = p["r"]
			var deep: float = cave.water_depth_at(Vector3(pos.x, -0.9, pos.z))
			var dry: float = cave.water_depth_at(Vector3(pos.x + r + 1.2, 0.0, pos.z))
			ok(deep > 0.7 and dry == 0.0, "  pool at (%.0f, %.0f): %.2f m of water at the bottom, none on the rim" % [pos.x, pos.z, deep])
			var l: Vector3 = cave._local(Vector3(pos.x, -0.7, pos.z))
			ok(cave.volume.get_d(roundi(l.x / 0.5), roundi(l.y / 0.5), roundi(l.z / 0.5)) < 0.0, "  the basin is dug into the floor")
			var cell: Vector2i = cave.world_to_cell(pos)
			ok(not cave.is_open(cell.x, cell.y), "  the basin is closed to path-finding (creatures stay out)")
			var rim_ok := false
			for a in 24:      # the lake has irregular lobes round it now: look for a shore at a few distances
				var q := pos + Vector3(cos(a * TAU / 24.0), 0.0, sin(a * TAU / 24.0)) * (r + 0.7 + float(a % 3) * 1.8)
				var c2: Vector2i = cave.world_to_cell(q)
				if cave.is_open(c2.x, c2.y):
					var path: Array = cave.path_points(start, q, false)
					if not path.is_empty() and Vector2(path[path.size() - 1].x - q.x, path[path.size() - 1].z - q.z).length() < 1.5:
						rim_ok = true
			ok(rim_ok, "  the dry rim around it can be walked to from the start chamber")
		var unreachable := 0
		for i in range(1, cave.generator.rooms.size()):
			var tgt: Vector3 = cave._room_pos(i)
			var path2: Array = cave.path_points(start, tgt, false)
			if path2.is_empty() or Vector2(path2[path2.size() - 1].x - tgt.x, path2[path2.size() - 1].z - tgt.z).length() > 2.0:
				unreachable += 1
		ok(unreachable == 0, "  every room is still reachable from the start (%d not)" % unreachable)
		# deterministic: the same seed gives the same pools
		var cave2 := TerrainCave.new()
		cave2.world_seed = seed_v
		add_child(cave2)
		var same: bool = cave2.pools.size() == n
		for i in mini(n, cave2.pools.size()):
			same = same and (cave2.pools[i]["pos"] as Vector3).is_equal_approx(cave.pools[i]["pos"])
		ok(same, "  the same seed gives the same pools (both peers build them alike)")
		cave2.free()
		cave.free()
	ok(total >= 8, "%d pools over 8 seeds" % total)
	print("WATERGEN DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
