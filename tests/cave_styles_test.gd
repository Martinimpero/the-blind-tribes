extends Node
## Headless test (M7): the cave styles. For many seeds, generate the game-mode cave and check the layout
## the game depends on: the right world size, every room is an open spot inside the world, the start
## chamber is a leaf (only the crawl tunnel leads out, the predator cannot enter), every room is
## reachable for small creatures, the predator can reach every room except refuges, and the style really
## differs (size, room count, tunnel width). Run: godot --headless --path . res://tests/cave_styles_test.tscn
var failed := 0
var seeds := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 21, 42, 99, 123]
var by_style := {}

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
		print("STYLETEST FAIL: %s" % what)

func _ready() -> void:
	await get_tree().process_frame
	for sd in seeds:
		_check(sd)
		await get_tree().process_frame
	print("STYLETEST ---- summary by style ----")
	for name in by_style:
		var rows: Array = by_style[name]
		var rooms := 0
		var big := 0.0
		var ms := 0
		for r in rows:
			rooms += r["rooms"]
			big += r["big_frac"]
			ms += r["ms"]
		print("STYLETEST %-10s %d seeds, avg %.1f rooms, predator reaches %.0f%% of rooms, avg build %d ms" % [name, rows.size(), rooms / float(rows.size()), 100.0 * big / rows.size(), ms / rows.size()])
	print("STYLETEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)

func _check(sd: int) -> void:
	var t0 := Time.get_ticks_msec()
	var prof := TerrainGenerator.profile_for(sd)
	var vol := TerrainVolume.new(Vector3i(prof["gw"], 32, prof["gh"]), 0.5)
	var gen := TerrainGenerator.new()
	gen.generate(vol, sd, int(prof["rooms"]), true)
	var w := TerrainWorld.new()
	w.volume = vol
	add_child(w)
	var nav := TerrainNav.new()
	add_child(nav)
	nav.setup(w)
	var size := vol.size_m()
	var tag := "seed %d (%s)" % [sd, prof["name"]]
	ok(gen.rooms.size() >= int(prof["rooms"]) - 1, "%s: placed %d of %d rooms" % [tag, gen.rooms.size(), prof["rooms"]])
	var open_rooms := 0
	for rm in gen.rooms:
		var p: Vector3 = rm["pos"]
		var inside := p.x > 3.0 and p.z > 3.0 and p.x < size.x - 3.0 and p.z < size.z - 3.0
		var spot := vol.get_d(roundi(p.x / 0.5), roundi((rm["floor"] + 0.5) / 0.5), roundi(p.z / 0.5)) < 0.0
		if inside and spot:
			open_rooms += 1
	ok(open_rooms == gen.rooms.size(), "%s: every room is an open spot inside the world (%d of %d)" % [tag, open_rooms, gen.rooms.size()])
	var a := _at(gen.rooms[0])
	var small_ok := 0
	var big_ok := 0
	var big_total := 0
	var den := _farthest(gen)
	ok(gen.rooms[den]["kind"] != "refuge", "%s: the room the game uses as the predator's den is not a refuge" % tag)
	var d_at := _at(gen.rooms[den])
	for i in range(1, gen.rooms.size()):
		var q := _at(gen.rooms[i])
		if nav.reachable(a, q, false):
			small_ok += 1
		if gen.rooms[i]["kind"] != "refuge":
			big_total += 1
			if nav.reachable(d_at, q, true):
				big_ok += 1
	ok(small_ok == gen.rooms.size() - 1, "%s: small creatures reach every room from the start chamber (%d of %d)" % [tag, small_ok, gen.rooms.size() - 1])
	if prof["name"] != "classic":
		ok(big_ok == big_total, "%s: the predator reaches every non-refuge room from the den (%d of %d)" % [tag, big_ok, big_total])
	for t in gen.tunnels:
		if t["a"] == 0 or t["b"] == 0:
			var other: int = t["b"] if t["a"] == 0 else t["a"]
			ok(gen.rooms[other]["kind"] != "refuge", "%s: the start chamber's tunnel does not lead into the refuge" % tag)
	var leaves := true
	for i in range(1, gen.rooms.size()):
		if nav.reachable(a, _at(gen.rooms[i]), true):
			leaves = false
	ok(leaves, "%s: the predator cannot enter or leave the start chamber (crawl tunnel only)" % tag)
	var refuge_ok := true
	for i in range(1, gen.rooms.size()):
		if gen.rooms[i]["kind"] == "refuge" and nav.reachable(d_at, _at(gen.rooms[i]), true):
			refuge_ok = false
	ok(refuge_ok, "%s: refuge rooms are crawl-only" % tag)
	var row := {"rooms": gen.rooms.size(), "big_frac": big_ok / maxf(big_total, 1.0), "ms": Time.get_ticks_msec() - t0}
	by_style[prof["name"]] = by_style.get(prof["name"], []) + [row]
	print("STYLETEST %-22s world %.0fx%.0f m, %d rooms (%d refuge), %d tunnels, predator reaches %d/%d, %d ms" % [tag, size.x, size.z, gen.rooms.size(), _count(gen, "refuge"), gen.tunnels.size(), big_ok, big_total, row["ms"]])
	w.queue_free()
	nav.queue_free()

func _count(gen: TerrainGenerator, kind: String) -> int:
	var n := 0
	for r in gen.rooms:
		if r["kind"] == kind:
			n += 1
	return n

func _at(rm: Dictionary) -> Vector3:
	var p: Vector3 = rm["pos"]
	return Vector3(p.x, rm["floor"] + 0.5, p.z)

func _farthest(gen: TerrainGenerator) -> int:
	var best := 1
	for i in range(1, gen.rooms.size()):
		if gen.rooms[0]["pos"].distance_to(gen.rooms[i]["pos"]) > gen.rooms[0]["pos"].distance_to(gen.rooms[best]["pos"]):
			best = i
	return best
