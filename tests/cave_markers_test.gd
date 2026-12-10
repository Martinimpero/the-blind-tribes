extends Node
## Headless test (M7): in every cave style the game's markers sit on open ground and the creatures'
## routes exist. Builds the real TerrainCave for several seeds and checks spawns, deposit, feeding
## spots, flee nodes, hiding crevices and predator waypoints (the predator ones on ground the big
## class can stand on). Run: godot --headless --path . res://tests/cave_markers_test.tscn
var failed := 0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
		print("MARKERTEST FAIL: %s" % what)

func _ready() -> void:
	await get_tree().process_frame
	for sd in [1, 2, 3, 4, 6, 7, 8, 10, 11, 12, 15, 16]:
		var cave := TerrainCave.new()
		cave.world_seed = sd
		add_child(cave)
		await get_tree().process_frame
		_check(cave, sd)
		cave.queue_free()
		await get_tree().process_frame
	print("MARKERTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)

func _open(cave: TerrainCave, p: Vector3, big: bool) -> bool:
	var c := cave.world_to_cell(p)
	return cave.is_open_big(c.x, c.y) if big else cave.is_open(c.x, c.y)

func _check(cave: TerrainCave, sd: int) -> void:
	var tag := "seed %d (%s)" % [sd, cave.generator.profile["name"]]
	var small_groups := ["player_spawn", "deposit_area", "feeding_spot", "flee_node", "hide_crevice", "ambient_drip", "test_exit"]
	var counts := {}
	for g in small_groups:
		var pts := cave.marker_positions(g)
		counts[g] = pts.size()
		var bad := 0
		for p in pts:
			if not _open(cave, p, false):
				bad += 1
		ok(bad == 0 and pts.size() > 0, "%s: all %d '%s' markers are on open ground (%d are not)" % [tag, pts.size(), g, bad])
	var pw := cave.marker_positions("predator_waypoint")
	var badp := 0
	for p in pw:
		if not _open(cave, p, true):
			badp += 1
	ok(badp == 0 and pw.size() >= 5, "%s: %d predator waypoints, all on ground the predator fits (%d are not)" % [tag, pw.size(), badp])
	# the start chamber is where the tribe spawns, and its mouth leads out by the crawl tunnel
	var spawn := cave.marker_positions("player_spawn")
	ok(spawn.size() == 2 and cave.in_start_chamber(spawn[0]) and cave.in_start_chamber(spawn[1]), "%s: both players spawn inside the start chamber" % tag)
	var den: Vector3 = Vector3(cave.generator.rooms[cave.den_room]["pos"].x, 0, cave.generator.rooms[cave.den_room]["pos"].z)
	var route := cave.path_points(spawn[0], den, false)
	ok(route.size() > 2 and (route[route.size() - 1] as Vector3).distance_to(den) < 2.0, "%s: a walkable route exists from the spawn to the den" % tag)
	var preyspots: int = counts["feeding_spot"]
	print("MARKERTEST %-22s world %dx%d cells, %d rooms, feeding spots %d, flee %d, hide %d, waypoints %d, nav nodes %d" % [tag, cave.GW, cave.GH, cave.generator.rooms.size(), preyspots, counts["flee_node"], counts["hide_crevice"], pw.size(), cave.nav.node_count(false)])
