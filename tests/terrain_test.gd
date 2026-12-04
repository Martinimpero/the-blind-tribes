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
