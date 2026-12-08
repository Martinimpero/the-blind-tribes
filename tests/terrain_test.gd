extends Node
## Headless tests for the editable terrain prototype. Run: ./tests/run_terrain_test.ps1

var failures: Array[String] = []
var passed := 0

func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		passed += 1
		print("  ok    ", name)
	else:
		failures.append(name)
		print("  FAIL  ", name, "  ", detail)

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func ray_hits(from: Vector3, to: Vector3) -> bool:
	var space := get_viewport().world_3d.direct_space_state
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()

## Counts cracks: edges used by an odd number of triangles. Edges shared by 4 triangles (the known
## surface-nets saddle case, a rare non-manifold pinch) are reported but are not cracks.
func open_edges(world: TerrainWorld) -> int:
	var edges := {}
	for c in world.chunks.keys():
		var tris := world.triangles_of(c)
		for i in range(0, tris.size(), 3):
			for k in 3:
				var a := Vector3i((tris[i + k] * 1000.0).round())
				var b := Vector3i((tris[i + (k + 1) % 3] * 1000.0).round())
				var key := [a, b] if (a.x * 73856093 ^ a.y * 19349663 ^ a.z * 83492791) < (b.x * 73856093 ^ b.y * 19349663 ^ b.z * 83492791) else [b, a]
				edges[key] = edges.get(key, 0) + 1
	var bad := 0
	for k in edges:
		if edges[k] % 2 == 1:
			bad += 1
		if edges[k] != 2:
			print("    open edge x%d at %s -> %s" % [edges[k], Vector3(k[0]) / 1000.0, Vector3(k[1]) / 1000.0])
	return bad

func _ready() -> void:
	await get_tree().process_frame
	await _run()
	print("\nterrain tests: %d passed, %d failed" % [passed, failures.size()])
	get_tree().quit(1 if failures.size() > 0 else 0)

func _gen(seed: int) -> Array:
	var vol := TerrainVolume.new(Vector3i(80, 32, 80), 0.5)
	var gen := TerrainGenerator.new()
	gen.generate(vol, seed)
	return [vol, gen]

func _run() -> void:
	print("-- generation")
	var a := _gen(42)
	var b := _gen(42)
	var c := _gen(43)
	check("same seed gives identical terrain", a[0].checksum() == b[0].checksum())
	check("different seed gives different terrain", a[0].checksum() != c[0].checksum())
	var vol: TerrainVolume = a[0]
	var gen: TerrainGenerator = a[1]
	check("rooms generated", gen.rooms.size() >= 5, str(gen.rooms.size()))
	var all_linked := true
	for i in range(1, gen.rooms.size()):
		if not vol.reachable(gen.rooms[0]["pos"], gen.rooms[i]["pos"]):
			all_linked = false
	check("every room reachable from the start room (flood fill on the data)", all_linked)
	var seeds_ok := true
	for s in [1, 2, 3, 4, 5, 6]:
		var g := _gen(s)
		for i in range(1, g[1].rooms.size()):
			if not g[0].reachable(g[1].rooms[0]["pos"], g[1].rooms[i]["pos"]):
				seeds_ok = false
	check("connectivity holds for 6 more seeds", seeds_ok)

	print("-- meshing and collision")
	var world := TerrainWorld.new()
	add_child(world)
	var t0 := Time.get_ticks_msec()
	world.setup(vol)
	var build_ms := Time.get_ticks_msec() - t0
	print("  full build: %d ms, %d chunks with surface, %d triangles" % [build_ms, world.chunks.size(), world.total_triangles()])
	check("surface nets produce geometry", world.total_triangles() > 1000)
	check("surface has no cracks (no edge used by an odd number of triangles)", open_edges(world) == 0, "open edges: %d" % open_edges(world))
	await frames(3)
	var room0: Vector3 = gen.rooms[0]["pos"]
	check("player-sized ray from room centre hits the floor", ray_hits(room0, room0 + Vector3.DOWN * 8.0))
	check("ray inside an empty room, short, hits nothing", not ray_hits(room0, room0 + Vector3(0.4, 0, 0)))

	print("-- comparison: surface nets vs blocky (same data)")
	var tn := Time.get_ticks_usec()
	var tris_sn := 0
	for cc in world.chunks.keys():
		tris_sn += world.triangles_of(cc).size() / 3
	var ms_sn := (Time.get_ticks_usec() - tn) / 1000.0
	world.mesher_kind = "blocky"
	var tb := Time.get_ticks_usec()
	var tris_bl := 0
	var cnt := world.chunk_count()
	for cz in cnt.z:
		for cy in cnt.y:
			for cx in cnt.x:
				tris_bl += world.triangles_of(Vector3i(cx, cy, cz)).size() / 3
	var ms_bl := (Time.get_ticks_usec() - tb) / 1000.0
	world.mesher_kind = "surface_nets"
	print("  surface nets: %d triangles, %.0f ms for the whole world" % [tris_sn, ms_sn])
	print("  blocky:       %d triangles, %.0f ms for the whole world" % [tris_bl, ms_bl])
	check("comparison ran", tris_sn > 0 and tris_bl > 0)

	print("-- excavation")
	var tv := TerrainVolume.new(Vector3i(48, 24, 48), 0.5)
	for z in tv.nz + 1:
		for y in tv.ny + 1:
			for x in tv.nx + 1:
				tv.material[tv.idx(x, y, z)] = TerrainVolume.Mat.EARTH
	# two pockets separated by 3 m of soft earth, and a hard-rock slab elsewhere
	var pa := Vector3(5, 6, 12)
	var pb := Vector3(14, 6, 12)
	tv.carve_sphere(pa, 2.5, 99)
	tv.carve_sphere(pb, 2.5, 99)
	for z in range(0, tv.nz + 1):
		for y in range(0, tv.ny + 1):
			for x in range(tv.nx - 8, tv.nx + 1):
				tv.material[tv.idx(x, y, z)] = TerrainVolume.Mat.HARD_ROCK
	var w2 := TerrainWorld.new()
	add_child(w2)
	w2.setup(tv)
	await frames(3)
	var changes: Array[AABB] = []
	w2.terrain_changed.connect(func(box: AABB) -> void: changes.append(box))
	check("pockets start disconnected", not tv.reachable(pa, pb))
	check("wall blocks a ray between the pockets", ray_hits(pa, pb))
	var before_tris := w2.total_triangles()
	var removed := w2.dig_capsule(pa, pb, 0.8, 2)
	await frames(3)
	check("digging removed terrain", removed > 0, str(removed))
	check("dug tunnel connects the pockets (data flood fill)", tv.reachable(pa, pb))
	check("ray between the pockets is now clear (collision rebuilt)", not ray_hits(pa + Vector3(0, 0.0, 0), pb))
	check("terrain_changed fired once with a box covering the tunnel", changes.size() == 1 and changes[0].encloses(AABB(Vector3(7.5, 5.5, 11.5), Vector3(4, 1, 1))), str(changes))
	check("surface still closed after digging", open_edges(w2) == 0, "open edges: %d" % open_edges(w2))
	print("  tunnel dig: %d samples, %d of %d chunks rebuilt, %.1f ms (triangles %d -> %d)" % [removed, w2.last_rebuilt_chunks, w2.chunk_count().x * w2.chunk_count().y * w2.chunk_count().z, w2.last_rebuild_ms, before_tris, w2.total_triangles()])
	check("only some chunks rebuilt, not the world", w2.last_rebuilt_chunks < w2.chunk_count().x * w2.chunk_count().y * w2.chunk_count().z / 2)
	var tiny := w2.dig_sphere(Vector3(20, 6, 12), 0.8, 2)
	print("  small dig: %d chunks rebuilt, %.1f ms" % [w2.last_rebuilt_chunks, w2.last_rebuild_ms])
	check("a small dig rebuilds at most 8 chunks", w2.last_rebuilt_chunks <= 8 and tiny > 0)
	var hard := w2.dig_sphere(Vector3(tv.size_m().x - 1.5, 6, 12), 1.0, 2)
	check("hard rock resists a power-2 tool", hard == 0)
	var strong := w2.dig_sphere(Vector3(tv.size_m().x - 1.5, 6, 12), 1.0, 99)
	check("a power-99 tool removes it", strong > 0)
	var n_before := changes.size()
	var open := w2.dig_sphere(pa, 1.0, 2)
	check("digging empty space changes nothing and fires no event", open == 0 and changes.size() == n_before, str(changes.size()))
	print("  query by an AI/navigation system: is_empty_at(tunnel middle) = ", tv.is_empty_at((pa + pb) * 0.5))
	check("navigation query sees the new passage", tv.is_empty_at((pa + pb) * 0.5))

	await _nav_tests()

func _nav_tests() -> void:
	print("-- navigation on terrain")
	var tv := TerrainVolume.new(Vector3i(60, 24, 40), 0.5)
	# a floor-level pocket on each side of a 3 m earth wall; floor at y = 2 m (samples y<4 solid)
	var floor_y := 2.0
	tv.carve_capsule(Vector3(4, floor_y + 1.0, 10), Vector3(9, floor_y + 1.0, 10), 1.4, 99)
	tv.carve_capsule(Vector3(15, floor_y + 1.0, 10), Vector3(20, floor_y + 1.0, 10), 1.4, 99)
	for i in tv.material.size():
		tv.material[i] = TerrainVolume.Mat.EARTH
	var w := TerrainWorld.new()
	add_child(w)
	w.setup(tv)
	var nav := TerrainNav.new()
	add_child(nav)
	var t0 := Time.get_ticks_msec()
	nav.setup(w)
	print("  nav build: %d ms, %d small nodes, %d big nodes" % [Time.get_ticks_msec() - t0, nav.node_count(false), nav.node_count(true)])
	var a := Vector3(5, floor_y + 0.5, 10)
	var b := Vector3(19, floor_y + 0.5, 10)
	check("nav has standing nodes", nav.node_count(false) > 100, str(nav.node_count(false)))
	check("pockets are not connected for small creatures", not nav.reachable(a, b, false))
	check("... nor for big ones", not nav.reachable(a, b, true))
	var open_route := nav.path_points(a, Vector3(8, floor_y + 0.5, 10), false)
	check("a route inside one pocket exists", open_route.size() > 3, str(open_route.size()))
	var blocked := nav.path_points(a, b, false)
	check("route to a sealed goal ends at the nearest reachable point (same contract as the cave)", blocked.size() > 1 and (blocked[blocked.size() - 1] as Vector3).x < 11.0 and (blocked[blocked.size() - 1] as Vector3).x > 8.0, str(blocked.back() if blocked.size() > 0 else "none"))
	# a creature is stuck at the wall
	var cr := TerrainCreature.new()
	add_child(cr)
	cr.setup(nav, a, false)
	cr.set_goal(b)
	for i in 400:
		cr.advance(0.05)
	check("creature walks to the wall and waits there", cr.position.x > 8.0 and cr.position.x < 11.0 and not cr.at_goal(), str(cr.position))
	# dig a CRAWL tunnel (radius 0.45 m: 0.9 m high) through the wall
	var replans_before := cr.replans
	w.dig_capsule(Vector3(9, floor_y + 0.5, 10), Vector3(15, floor_y + 0.5, 10), 0.45, 2)
	print("  nav update after dig: %.1f ms" % nav.last_update_ms)
	check("creature re-planned by itself when the terrain changed", cr.replans > replans_before)
	check("small creature can now reach the other pocket", nav.reachable(a, b, false))
	check("a big creature still cannot (crawlspace, not enough head room)", not nav.reachable(a, b, true))
	for i in 600:
		cr.advance(0.05)
	check("the small creature walked through the dug tunnel to its goal", cr.at_goal(), str(cr.position))
	# widen to a walking tunnel
	w.dig_capsule(Vector3(9, floor_y + 1.0, 10), Vector3(15, floor_y + 1.0, 10), 1.3, 2)
	check("after widening, the big creature can reach it too", nav.reachable(a, b, true))
	# a collapse stand-in: refill is not a feature, so test closing by carving nothing; instead verify route length is sensible
	var len := TerrainNav.route_length(nav.path_points(a, b, true))
	check("route length is close to the straight line (14 m)", len > 13.5 and len < 20.0, str(len))
	# digging through an incremental update gives the same answer as a full rebuild
	var fresh := TerrainNav.new()
	add_child(fresh)
	fresh.setup(w)
	check("incremental update matches a full rebuild (node counts)", fresh.node_count(false) == nav.node_count(false) and fresh.node_count(true) == nav.node_count(true), "%d/%d vs %d/%d" % [nav.node_count(false), nav.node_count(true), fresh.node_count(false), fresh.node_count(true)])
	print("  nav tests done")
	await _nav_generated()
	await _acoustic_tests()

func _nav_generated() -> void:
	print("-- navigation on generated caves")
	for s in [42, 1, 2, 3]:
		var g := _gen(s)
		var w := TerrainWorld.new()
		add_child(w)
		w.setup(g[0])
		var nav := TerrainNav.new()
		add_child(nav)
		var t0 := Time.get_ticks_msec()
		nav.setup(w)
		var ms := Time.get_ticks_msec() - t0
		var small_ok := 0
		var big_ok := 0
		var n: int = g[1].rooms.size() - 1
		var r0: Vector3 = g[1].rooms[0]["pos"]
		var f0 := Vector3(r0.x, g[1].rooms[0]["floor"] + 0.5, r0.z)
		for i in range(1, g[1].rooms.size()):
			var ri: Vector3 = g[1].rooms[i]["pos"]
			var fi := Vector3(ri.x, g[1].rooms[i]["floor"] + 0.5, ri.z)
			if nav.reachable(f0, fi, false):
				small_ok += 1
			if nav.reachable(f0, fi, true):
				big_ok += 1
		print("  seed %d: build %d ms, %d nodes, rooms reachable from start: small %d/%d, big %d/%d" % [s, ms, nav.node_count(false), small_ok, n, big_ok, n])
		check("seed %d: small creatures reach every room by walking" % s, small_ok == n)

class StubEv:
	var origin: Vector3
	var air_radius: float
	var ground_radius: float
	func _init(o: Vector3, a: float, g: float) -> void:
		origin = o
		air_radius = a
		ground_radius = g

## Pockets A and B at floor level. mat sets the ground material everywhere.
func _pockets(mat: int, corridor: bool) -> Array:
	var tv := TerrainVolume.new(Vector3i(60, 24, 70), 0.5)
	for i in tv.material.size():
		tv.material[i] = mat
	tv.carve_sphere(Vector3(5, 3, 10), 1.6, 99)
	tv.carve_sphere(Vector3(20, 3, 25), 1.6, 99)
	if corridor:
		tv.carve_capsule(Vector3(5, 3, 10), Vector3(5, 3, 25), 1.3, 99)
		tv.carve_capsule(Vector3(5, 3, 25), Vector3(20, 3, 25), 1.3, 99)
	var w := TerrainWorld.new()
	add_child(w)
	w.setup(tv)
	var nav := TerrainNav.new()
	add_child(nav)
	nav.setup(w)
	var ac := TerrainAcoustics.new()
	add_child(ac)
	ac.setup(w, nav)
	return [w, nav, ac]

func _acoustic_tests() -> void:
	print("-- sound and tremor on terrain")
	var ear := Vector3(5, 2.6, 10)
	var src := Vector3(20, 2.6, 25)
	var sealed := _pockets(TerrainVolume.Mat.EARTH, false)
	var w: TerrainWorld = sealed[0]
	var ac: TerrainAcoustics = sealed[2]
	await frames(2)
	var ev := StubEv.new(src, 45.0, 60.0)
	var r0 := ac.evaluate(ev, ear, ear, 1.0, 1.0)
	check("sealed pockets: no line of sight, occluded", not ac.has_los(ear, src) and r0["occluded"])
	check("sealed pockets: no air path (silence, not a leak through rock)", r0["s_air"] == 0.0 and is_inf(ac.air_path(ear, src, 40.0)["length"]))
	check("sealed pockets: no ground connection, no tremor", r0["s_ground"] == 0.0 and is_inf(ac.ground_d_eff(src, ear)))
	# the same pair in the open (straight): strength is the plain formula
	var near := ac.evaluate(StubEv.new(Vector3(5, 2.6, 11), 10.0, 0.0), ear, ear, 1.0, 1.0)
	check("same room, line of sight: s = 1 - d/R = 0.9", absf(near["s_air"] - 0.9) < 0.02, str(near["s_air"]))
	# dig the L-shaped corridor with the dig API: acoustics must notice by itself
	w.dig_capsule(Vector3(5, 3, 10), Vector3(5, 3, 25), 1.3, 2)
	w.dig_capsule(Vector3(5, 3, 25), Vector3(20, 3, 25), 1.3, 2)
	var r1 := ac.evaluate(ev, ear, ear, 1.0, 1.0)
	var path := ac.air_path(ear, src, 40.0)
	print("  after digging: air path %.1f m (straight 21.2), %.1f ms, s_air %.2f, s_ground %.2f" % [path["length"], ac.last_air_ms, r1["s_air"], r1["s_ground"]])
	check("after digging, the cached silence is gone and the sound arrives", r1["s_air"] > 0.05, str(r1["s_air"]))
	check("route is a real detour (longer than straight 21.2 m, shorter than the 30 m grid corners)", path["length"] > 22.0 and path["length"] < 30.0, str(path["length"]))
	check("strength follows the formula: 1 - length x 1.3 / reach", absf(r1["s_air"] - clampf(1.0 - path["length"] * 1.3 / 45.0, 0.0, 1.0)) < 0.001)
	var to_corner := (Vector3(5, 2.6, 25) - ear).normalized()
	var to_src := (src - ear).normalized()
	check("direction points at the opening (the corridor), not through the rock at the source", r1["dir_air"].dot(to_corner) > r1["dir_air"].dot(to_src) and r1["dir_air"].dot(to_corner) > 0.8, str(r1["dir_air"]))
	check("tremor now travels the dug floor", r1["s_ground"] > 0.05 and not is_inf(ac.ground_d_eff(src, ear)), str(r1["s_ground"]))
	# ground material: same corridor in soil vs stone
	var soil := _pockets(TerrainVolume.Mat.SEDIMENT, true)
	var stone := _pockets(TerrainVolume.Mat.HARD_ROCK, true)
	var d_soil: float = soil[2].ground_d_eff(src, ear)
	var d_stone: float = stone[2].ground_d_eff(src, ear)
	print("  ground distance A-B: stone %.1f, soil %.1f (ratio %.2f)" % [d_stone, d_soil, d_soil / d_stone])
	check("soil carries tremor worse than stone (about x2.5)", d_soil / d_stone > 2.2 and d_soil / d_stone < 2.8)
	# data line of sight agrees with the physics rays the cave uses (earlier test worlds would
	# pollute the physics ray, so remove them first)
	for c in get_children():
		if c is TerrainWorld:
			c.queue_free()
	await frames(3)
	var g := _gen(42)
	var gw := TerrainWorld.new()
	add_child(gw)
	gw.setup(g[0])
	var gn := TerrainNav.new()
	add_child(gn)
	gn.setup(gw)
	var gac := TerrainAcoustics.new()
	add_child(gac)
	gac.setup(gw, gn)
	await frames(3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var vol: TerrainVolume = g[0]
	var agree := 0
	var total := 0
	var pts: Array[Vector3] = []
	while pts.size() < 40:
		var q := Vector3i(rng.randi() % vol.nx, rng.randi() % vol.ny, rng.randi() % vol.nz)
		if vol.get_d(q.x, q.y, q.z) < -0.4:
			pts.append(Vector3(q) * vol.voxel)
	for i in pts.size():
		for j in range(i + 1, pts.size()):
			if pts[i].distance_to(pts[j]) > 14.0:
				continue
			total += 1
			if gac.has_los(pts[i], pts[j]) == (not ray_hits(pts[i], pts[j])):
				agree += 1
	print("  data LOS vs physics ray: %d of %d agree" % [agree, total])
	check("data line of sight agrees with the physics ray on >= 95%% of %d pairs" % total, total > 20 and agree >= int(total * 0.95), "%d/%d" % [agree, total])
	# generated cave: tremor reaches every room, air queries are cheap
	var rooms: Array = g[1].rooms
	var ground_ok := 0
	var t_air := 0.0
	var air_n := 0
	var f0 := Vector3(rooms[0]["pos"].x, rooms[0]["floor"] + 0.6, rooms[0]["pos"].z)
	for i in range(1, rooms.size()):
		var fi := Vector3(rooms[i]["pos"].x, rooms[i]["floor"] + 0.6, rooms[i]["pos"].z)
		if not is_inf(gac.ground_d_eff(fi, f0)):
			ground_ok += 1
		var t := Time.get_ticks_usec()
		var ap := gac.air_path(f0, fi, 45.0)
		t_air += (Time.get_ticks_usec() - t) / 1000.0
		air_n += 1
	print("  generated cave: tremor reaches %d of %d rooms, %d air queries avg %.1f ms" % [ground_ok, rooms.size() - 1, air_n, t_air / air_n])
	check("generated cave: tremor reaches every room", ground_ok == rooms.size() - 1)
	check("air path queries average under 60 ms", t_air / air_n < 60.0, "%.1f" % (t_air / air_n))
