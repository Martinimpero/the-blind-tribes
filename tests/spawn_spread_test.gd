extends Node
## Measures, for many cave seeds, whether a round of 1 hunter against 3 hiders gets enough well-spread starting places
## (the same selection RoundManager uses). Run: godot --headless --path . res://tests/spawn_spread_test.tscn
var failed := 0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
		print("SPREADTEST FAIL: %s" % what)

func _ready() -> void:
	await get_tree().process_frame
	var rows: Array = []
	for sd in range(1, 41):
		var cave := TerrainCave.new()
		cave.world_seed = sd
		add_child(cave)
		await get_tree().process_frame
		var wps: Array = cave.marker_positions("predator_waypoint")
		var hunter_pos: Vector3 = wps[0] if not wps.is_empty() else Vector3.ZERO
		var spots: Array = []
		for p in cave.marker_positions("feeding_spot"):
			if not cave.in_start_chamber(p):
				spots.append(p)
		var chosen: Array = RoundManager.pick_hider_spots(spots, hunter_pos, 3, cave)
		var mind := 999.0                 # closest hider to the hunter
		var minp := 999.0                 # closest pair of hiders
		for i in chosen.size():
			mind = minf(mind, (chosen[i] as Vector3).distance_to(hunter_pos))
			for j in range(i + 1, chosen.size()):
				minp = minf(minp, (chosen[i] as Vector3).distance_to(chosen[j]))
		var walk_min := 999.0             # shortest WALK from the hunter's start to a hider's start (through the real tunnels)
		var unreachable := 0
		for c in chosen:
			var pts: Array = cave.path_points(hunter_pos, c, true)
			if pts.size() < 2:
				unreachable += 1
				continue
			var len_ := 0.0
			for k in range(1, pts.size()):
				len_ += (pts[k] as Vector3).distance_to(pts[k - 1])
			walk_min = minf(walk_min, len_)
		var crev: int = cave.marker_positions("hide_crevice").size()
		rows.append([sd, str(cave.generator.profile["name"]), spots.size(), chosen.size(), mind, minp, walk_min, unreachable, crev])
		print("SPREAD seed %d %s: %d free spots, %d chosen for 3 hiders, nearest hider to hunter %.1f m, nearest pair of hiders %.1f m, shortest walk hunter-hider %.1f m, %d unreachable, %d crevices" % rows[-1])
		ok(chosen.size() >= 3, "seed %d (%s): only %d distinct starting places for 3 hiders (%d spots outside the nest)" % [sd, rows[-1][1], chosen.size(), spots.size()])
		ok(unreachable == 0, "seed %d: %d hider starts cannot be walked to from the hunter's start" % [sd, unreachable])
		ok(walk_min >= 15.0, "seed %d: a hider starts only %.1f m of walking from the hunter" % [sd, walk_min])
		ok(minp >= 8.0, "seed %d: two hiders start %.1f m apart" % [sd, minp])
		cave.queue_free()
		await get_tree().process_frame
	print("SPREADTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
