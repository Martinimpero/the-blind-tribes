extends Node
## Every authored map in the catalog (the Cathedral has its own deeper test): loads, builds the real cave, every marker on open
## ground, hiders reach every room, the hunter reaches every room but the nest, variants are deterministic, distinct and never cut
## a room off, pools exist where authored, and masonry/hard rock cannot be dug.
## Run: godot --headless --path . res://tests/authored_maps_test.tscn
var failed := 0
func ok(c: bool, m: String) -> void:
	print("AUTHMAPS %s: %s" % ["ok  " if c else "FAIL", m])
	if not c:
		failed += 1

func _open(cave: TerrainCave, p: Vector3, big: bool) -> bool:
	var c := cave.world_to_cell(p)
	return cave.is_open_big(c.x, c.y) if big else cave.is_open(c.x, c.y)

func _ready() -> void:
	await get_tree().process_frame
	ok(AuthoredMap.CATALOG.size() == 4, "four authored maps in the catalog")
	for id in AuthoredMap.CATALOG:
		await _check(id)
	print("AUTHMAPS DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)

func _check(id: int) -> void:
	var seed := id * AuthoredMap.SEED_BASE
	var th: Dictionary = TerrainGenerator.theme_of(seed)
	var tag := "map %d (%s)" % [id, th["theme"]]
	var m := AuthoredMap.load_map(id)
	ok(not m.is_empty(), "%s: file loads" % tag)
	var seen := {}
	var air := 0
	for i in (m["material"] as PackedByteArray).size():
		if (m["density"] as PackedFloat32Array)[i] < 0.0:
			air += 1
		else:
			seen[(m["material"] as PackedByteArray)[i]] = true
	ok(seen.size() >= 3 and air > 20000, "%s: %d rock materials, %d open samples" % [tag, seen.size(), air])
	var cave := TerrainCave.new()
	cave.world_seed = seed
	add_child(cave)
	await get_tree().process_frame
	var g: TerrainGenerator = cave.generator
	ok(g.rooms.size() >= 9 and g.tunnels.size() >= 12 and g.niches.size() >= 8, "%s: %d rooms, %d tunnels, %d niches" % [tag, g.rooms.size(), g.tunnels.size(), g.niches.size()])
	for grp in ["player_spawn", "deposit_area", "feeding_spot", "flee_node", "hide_crevice"]:
		var pts := cave.marker_positions(grp)
		var bad := 0
		for p in pts:
			if not _open(cave, p, false):
				bad += 1
		ok(bad == 0 and pts.size() > 0, "%s: %d '%s' markers on open ground (%d not)" % [tag, pts.size(), grp, bad])
	var pw := cave.marker_positions("predator_waypoint")
	var badp := 0
	for p in pw:
		if not _open(cave, p, true):
			badp += 1
	ok(badp == 0 and pw.size() >= 8, "%s: %d predator waypoints, hunter fits on all (%d not)" % [tag, pw.size(), badp])
	var spawn := cave.marker_positions("player_spawn")
	ok(spawn.size() == 2 and cave.in_start_chamber(spawn[0]) and cave.in_start_chamber(spawn[1]), "%s: both spawn in the nest" % tag)
	var start := Vector3(g.rooms[0]["pos"].x, 0, g.rooms[0]["pos"].z)
	var small_ok := true
	var big_ok := true
	var hub := Vector3(g.rooms[1]["pos"].x, 0, g.rooms[1]["pos"].z)
	for i in range(1, g.rooms.size()):
		var rp := Vector3(g.rooms[i]["pos"].x, 0, g.rooms[i]["pos"].z)
		if not cave.reachable_for(start, rp, false):
			small_ok = false
			print("   hider cannot reach room ", i)
		if not cave.reachable_for(hub, rp, true):
			big_ok = false
			print("   hunter cannot reach room ", i, " from room 1")
	ok(small_ok, "%s: a hider can walk to every room" % tag)
	ok(big_ok, "%s: the hunter can walk to every room" % tag)
	# nothing hard can be dug: find a hard-rock or masonry wall sample next to open air and check its hardness
	var vol: TerrainVolume = cave.volume
	var hard := 0
	for i in vol.material.size():
		if vol.material[i] >= TerrainVolume.Mat.HARD_ROCK and vol.density[i] >= 0.0:
			hard += 1
	ok(hard > 100 and TerrainVolume.HARDNESS[TerrainVolume.Mat.HARD_ROCK] >= 99, "%s: undiggable rock exists (%d samples)" % [tag, hard])
	var expect_pools: int = (m["meta"]["pools"] as Array).size()
	ok(cave.pools.size() == expect_pools, "%s: %d pools built (authored %d)" % [tag, cave.pools.size(), expect_pools])
	cave.queue_free()
	await get_tree().process_frame
	# variants
	var d := AuthoredMap.dims(id)
	var sums := {}
	var cut := 0
	for v in range(12):
		var vv := TerrainVolume.new(d, 0.5)
		var gg := TerrainGenerator.new()
		AuthoredMap.build(vv, gg, seed + v)
		sums[vv.checksum()] = true
		var st: Vector3 = (gg.rooms[0]["pos"] as Vector3) + Vector3(0, 0.6, 0)
		for i in range(1, gg.rooms.size()):
			if not vv.reachable(st, (gg.rooms[i]["pos"] as Vector3) + Vector3(0, 0.6, 0)):
				cut += 1
	ok(cut == 0, "%s: no variant cuts a room off" % tag)
	ok(sums.size() >= 8, "%s: variants differ (%d distinct of 12)" % [tag, sums.size()])
	var a := TerrainVolume.new(d, 0.5)
	var b := TerrainVolume.new(d, 0.5)
	AuthoredMap.build(a, TerrainGenerator.new(), seed + 7)
	AuthoredMap.build(b, TerrainGenerator.new(), seed + 7)
	ok(a.checksum() == b.checksum(), "%s: a variant is identical on every peer" % tag)
