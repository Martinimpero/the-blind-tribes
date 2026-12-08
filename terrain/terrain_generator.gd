class_name TerrainGenerator
extends RefCounted
## Seeded cave generator. It first makes a LOGICAL layout (rooms and tunnels, kept in
## `rooms` and `tunnels`), then carves that layout into the volume. The same carve calls are
## what excavation uses later, so generated and dug terrain are the same kind of data.

var rooms: Array[Dictionary] = []     # {"pos": Vector3, "r": float, "kind": String}
var tunnels: Array[Dictionary] = []   # {"a": int, "b": int, "r": float}
var niches: Array[Vector3] = []       # crawl-only hiding pockets (end points), game mode only
var start_leaf := false               # game mode: room 0 is the start chamber, a leaf joined by one crawl tunnel
var flat_floor := false               # game mode: every floor at 2.0 m so the world can be shifted onto y = 0


func generate(vol: TerrainVolume, seed: int, room_count: int = 7, game_mode: bool = false) -> void:
	start_leaf = game_mode
	flat_floor = game_mode
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	vol.density.fill(TerrainVolume.SOLID)
	_assign_materials(vol, seed)
	var size := vol.size_m()
	var margin := 5.0
	rooms.clear()
	tunnels.clear()
	var tries := 0
	while rooms.size() < room_count and tries < 400:
		tries += 1
		var r := rng.randf_range(2.2, 4.0)
		# Rooms sit on near-level floors (0.5 m apart at most) so creatures can walk between them.
		var floor_y := 2.0 + (0.0 if flat_floor else 0.5 * float(rng.randi() % 2))
		if start_leaf and rooms.is_empty():
			r = 3.8                       # the start chamber holds the 3.5 m deposit area
		var p := Vector3(rng.randf_range(margin, size.x - margin), floor_y + 0.55 * r, rng.randf_range(margin, size.z - margin))
		var ok := true
		for o in rooms:
			if p.distance_to(o["pos"]) < r + o["r"] + 3.0:
				ok = false
		if ok:
			rooms.append({"pos": p, "r": r, "floor": floor_y, "kind": "start" if rooms.is_empty() else ["chamber", "chamber", "den", "dead_end"][rng.randi() % 4]})
	# minimum spanning tree over room centres, plus one loop edge, gives connected routes.
	# Game mode: the tree is built over rooms 1.., then room 0 (start) hangs off its nearest room by a crawl tunnel.
	var linked := [1] if start_leaf else [0]
	var todo := rooms.size() - (1 if start_leaf else 0)
	while linked.size() < todo:
		var best := Vector2i(-1, -1)
		var bd := INF
		for i in linked:
			for j in range(1 if start_leaf else 0, rooms.size()):
				if j in linked:
					continue
				var d: float = rooms[i]["pos"].distance_to(rooms[j]["pos"])
				if d < bd:
					bd = d
					best = Vector2i(i, j)
		linked.append(best.y)
		tunnels.append({"a": best.x, "b": best.y, "r": 1.0 if (start_leaf or rng.randf() < 0.7) else 0.5})
	if start_leaf:
		var nb := 1
		for j in range(1, rooms.size()):
			if rooms[0]["pos"].distance_to(rooms[j]["pos"]) < rooms[0]["pos"].distance_to(rooms[nb]["pos"]):
				nb = j
		tunnels.append({"a": 0, "b": nb, "r": 0.6})
		if rooms.size() > 4:
			tunnels.append({"a": 1, "b": rooms.size() - 1, "r": 1.0})
	elif rooms.size() > 3:
		tunnels.append({"a": 0, "b": rooms.size() - 1, "r": 0.9})
	for rm in rooms:
		# flattened ellipsoid look: a stack of spheres gives a floor and a ceiling
		var p: Vector3 = rm["pos"]
		var r: float = rm["r"]
		vol.carve_sphere(p, r, 99)
		vol.carve_sphere(p + Vector3(rng.randf_range(-0.5, 0.5) * r, 0.0, rng.randf_range(-0.5, 0.5) * r), r * 0.85, 99)
		vol.fill_below(Vector2(p.x, p.z), r * 1.6, rm["floor"])
	for t in tunnels:
		# tunnel axis at floor + radius, so its floor meets the room floors
		var a: Vector3 = Vector3(rooms[t["a"]]["pos"].x, rooms[t["a"]]["floor"] + t["r"], rooms[t["a"]]["pos"].z)
		var b: Vector3 = Vector3(rooms[t["b"]]["pos"].x, rooms[t["b"]]["floor"] + t["r"], rooms[t["b"]]["pos"].z)
		var mid := (a + b) * 0.5 + Vector3(rng.randf_range(-2, 2), 0.0, rng.randf_range(-2, 2))
		vol.carve_capsule(a, mid, t["r"], 99)
		vol.carve_capsule(mid, b, t["r"], 99)
	if start_leaf:
		_carve_niches(vol, rng)

func _assign_materials(vol: TerrainVolume, seed: int) -> void:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = 0.06
	for z in vol.nz + 1:
		for y in vol.ny + 1:
			for x in vol.nx + 1:
				var v := n.get_noise_3dv(Vector3(x, y, z))
				var m := TerrainVolume.Mat.EARTH
				if v > 0.25:
					m = TerrainVolume.Mat.HARD_ROCK
				elif v > 0.0:
					m = TerrainVolume.Mat.SOFT_ROCK
				elif v < -0.3:
					m = TerrainVolume.Mat.SEDIMENT
				vol.material[vol.idx(x, y, z)] = m

## Small crawl-only pockets in the walls of ordinary rooms: prey hide there, big creatures cannot follow.
func _carve_niches(vol: TerrainVolume, rng: RandomNumberGenerator) -> void:
	niches.clear()
	for i in range(1, rooms.size()):
		if niches.size() >= 3:
			break
		var rm: Dictionary = rooms[i]
		for attempt in 6:
			var ang := rng.randf() * TAU
			var dir := Vector3(cos(ang), 0.0, sin(ang))
			var p: Vector3 = rm["pos"]
			var fy: float = rm["floor"]
			var a: Vector3 = Vector3(p.x, fy + 0.55, p.z) + dir * (rm["r"] - 0.2)
			var b: Vector3 = Vector3(p.x, fy + 0.55, p.z) + dir * (rm["r"] + 2.0)
			var end_ok := vol.get_d(roundi(b.x / vol.voxel), roundi(b.y / vol.voxel), roundi(b.z / vol.voxel)) > 1.0 				and vol.get_d(roundi((b.x + dir.x * 1.5) / vol.voxel), roundi(b.y / vol.voxel), roundi((b.z + dir.z * 1.5) / vol.voxel)) > 1.0
			if end_ok:
				vol.carve_capsule(a, b, 0.55, 99)
				niches.append(Vector3(b.x, fy, b.z))
				break
