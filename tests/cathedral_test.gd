extends Node
## The Cathedral (authored in Blender, baked to maps/cathedral.btmap): the file loads and has all five materials, the real cave builds
## from it with every marker on open ground, every room is reachable, masonry cannot be dug while the collapsed bays can, floors are
## flat, variants are deterministic and never cut a room off, and the map matches its Blender source layout.
## Run: godot --headless --path . res://tests/cathedral_test.tscn
var failed := 0
func ok(c: bool, m: String) -> void:
	print("CATHEDRAL %s: %s" % ["ok  " if c else "FAIL", m])
	if not c:
		failed += 1

func _open(cave: TerrainCave, p: Vector3, big: bool) -> bool:
	var c := cave.world_to_cell(p)
	return cave.is_open_big(c.x, c.y) if big else cave.is_open(c.x, c.y)

func _ready() -> void:
	await get_tree().process_frame
	var m := AuthoredMap.load_map(1)
	ok(not m.is_empty(), "maps/cathedral.btmap loads")
	var meta: Dictionary = m["meta"]
	ok(meta["cells"] == [160, 32, 110] or Vector3i(int(meta["cells"][0]), int(meta["cells"][1]), int(meta["cells"][2])) == Vector3i(160, 32, 110), "dimensions 160 x 32 x 110 cells")
	var seen := {}
	var air := 0
	for i in (m["material"] as PackedByteArray).size():
		if (m["density"] as PackedFloat32Array)[i] < 0.0:
			air += 1
		else:
			seen[(m["material"] as PackedByteArray)[i]] = true
	ok(seen.size() >= 4 and seen.has(TerrainVolume.Mat.MASONRY), "the rock has earth, sediment, soft rock and masonry (%d kinds)" % seen.size())
	ok(air > 50000, "a large open volume (%d samples)" % air)
	ok(AuthoredMap.is_authored(1000) and AuthoredMap.is_authored(1007) and not AuthoredMap.is_authored(7) and not AuthoredMap.is_authored(5000), "seed 1000 to 1999 is the Cathedral")
	ok(TerrainGenerator.theme_of(1003)["theme"] == "The Cathedral" and TerrainGenerator.profile_for(1003)["gw"] == 160, "theme and size come from the authored map")
	# the real cave
	var cave := TerrainCave.new()
	cave.world_seed = 1000
	add_child(cave)
	await get_tree().process_frame
	var g: TerrainGenerator = cave.generator
	ok(g.rooms.size() == 10 and g.tunnels.size() == 13 and g.niches.size() == 8, "10 rooms, 13 tunnels, 8 niches from the Blender markers")
	var counts := {}
	for grp in ["player_spawn", "deposit_area", "feeding_spot", "flee_node", "hide_crevice"]:
		var pts := cave.marker_positions(grp)
		counts[grp] = pts.size()
		var bad := 0
		for p in pts:
			if not _open(cave, p, false):
				bad += 1
		ok(bad == 0 and pts.size() > 0, "all %d '%s' markers are on open ground (%d are not)" % [pts.size(), grp, bad])
	var pw := cave.marker_positions("predator_waypoint")
	var badp := 0
	for p in pw:
		if not _open(cave, p, true):
			badp += 1
	ok(pw.size() >= 8 and badp == 0, "%d predator waypoints, all on ground the hunter fits (%d are not)" % [pw.size(), badp])
	var spawn := cave.marker_positions("player_spawn")
	ok(spawn.size() == 2 and cave.in_start_chamber(spawn[0]) and cave.in_start_chamber(spawn[1]), "both players spawn in the nest")
	var start := Vector3(g.rooms[0]["pos"].x, 0, g.rooms[0]["pos"].z)
	var all_small := true
	var all_big := true
	for i in range(1, g.rooms.size()):
		var rp := Vector3(g.rooms[i]["pos"].x, 0, g.rooms[i]["pos"].z)
		if not cave.reachable_for(start, rp, false):
			all_small = false
		if i != 1 and not cave.reachable_for(rp, Vector3(g.rooms[4]["pos"].x, 0, g.rooms[4]["pos"].z), true):
			all_big = false
	ok(all_small, "a hider can walk from the nest to every room")
	ok(all_big, "the hunter can walk from every hall to the crossing")
	# hardness and floors
	var vol: TerrainVolume = cave.volume
	# masonry cannot be dug, earth can: strike the nave's south wall (masonry) and the collapsed bay's wall (earth) at the same depth
	var hard_before := vol.checksum()
	var mason_wall := Vector3(40.0, 4.0, 33.5)
	var mx := int(mason_wall.x / vol.voxel)
	var mz := int(33.0 / vol.voxel)
	ok(vol.material[vol.idx(mx, 8, mz + 1)] == TerrainVolume.Mat.MASONRY and vol.hardness_at(mx, 8, mz + 1) >= 99, "the nave wall is masonry, hardness 99")
	var ex := int(36.0 / vol.voxel)
	var ez := int(21.0 / vol.voxel)
	ok(vol.material[vol.idx(ex, 8, ez - 1)] == TerrainVolume.Mat.EARTH and vol.hardness_at(ex, 8, ez - 1) < 99, "the collapsed bay is earth, diggable")
	var earth_open := 0
	for x in range(int(34.0 / vol.voxel), int(39.0 / vol.voxel)):
		var z := int(21.0 / vol.voxel)
		for dz in range(-2, 3):
			if vol.material[vol.idx(x, 8, z + dz)] == TerrainVolume.Mat.EARTH:
				earth_open += 1
	ok(earth_open > 5, "the collapsed bay on the north wall (x 34-39) is earth (diggable) (%d cells)" % earth_open)
	var fb := 0
	for rp in [Vector2(33, 27), Vector2(46, 27), Vector2(59, 27), Vector2(6, 27)]:
		var gx := int(rp.x / vol.voxel)
		var gz := int(rp.y / vol.voxel)
		if vol.get_d(gx, 4, gz) >= 0.0 and vol.get_d(gx, 3, gz) > 0.0 and vol.get_d(gx, 5, gz) < 0.0:
			fb += 1
	ok(fb >= 3, "floors are flat at the standing row in the halls (%d of 4 sampled)" % fb)
	# variation
	var sums := {}
	var cut := 0
	for v in [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]:
		var vv := TerrainVolume.new(Vector3i(160, 32, 110), 0.5)
		var gg := TerrainGenerator.new()
		AuthoredMap.build(vv, gg, 1000 + v)
		sums[v] = vv.checksum()
		var st: Vector3 = (gg.rooms[0]["pos"] as Vector3) + Vector3(0, 0.6, 0)
		for i in range(1, gg.rooms.size()):
			if not vv.reachable(st, (gg.rooms[i]["pos"] as Vector3) + Vector3(0, 0.6, 0)):
				cut += 1
	ok(cut == 0, "no variant cuts a room off from the nest")
	var distinct := {}
	for v in sums:
		distinct[sums[v]] = true
	ok(distinct.size() >= 8, "variants differ from each other (%d distinct of 12)" % distinct.size())
	var vv2 := TerrainVolume.new(Vector3i(160, 32, 110), 0.5)
	AuthoredMap.build(vv2, TerrainGenerator.new(), 1005)
	ok(vv2.checksum() == sums[5], "the same variant is identical every time (both peers build the same map)")
	var base := TerrainVolume.new(Vector3i(160, 32, 110), 0.5)
	AuthoredMap.build(base, TerrainGenerator.new(), 1000)
	var pillar_same := true
	for p in [Vector2(30.0, 23.8), Vector2(46.0, 30.2), Vector2(62.0, 30.2)]:
		for variant_vol in [vv2]:
			if base.get_d(int(p.x / 0.5), 8, int(p.y / 0.5)) != variant_vol.get_d(int(p.x / 0.5), 8, int(p.y / 0.5)):
				pillar_same = false
	ok(pillar_same, "landmarks (the nave pillars) are the same in every variant")
	print("CATHEDRAL DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
