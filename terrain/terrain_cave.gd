class_name TerrainCave
extends Node3D
## The game's cave, backed by the editable terrain instead of the handcrafted grid.
## It exposes the SAME interface as scripts/cave.gd (grid queries, path_points, air_path, markers,
## in_start_chamber ...), so PreyBrain, PredatorBrain, Propagation, Food, StartChamber, the
## pulse renderer and the bots run on it unchanged.
##
## The terrain's flat floor (2.0 m in volume space) is shifted onto world y = 0, which is where all
## the game code keeps its creatures and markers. The 2D grid that the renderer and the AI read is
## a projection of the volume: a column is open when its standing sample has ground below and head
## room above, according to TerrainNav (so it follows digging automatically).
## Enabled with `--terrain` or `--terrain=SEED` on the command line (both peers must pass the same seed).

const Tuning = preload("res://resources/tuning.gd")
const Propagation = preload("res://scripts/propagation.gd")

const FLOOR := 2.0                  # volume-space floor height (flat in game mode)
const CELL := 0.5
const X0 := 0.0
const Z0 := 0.0
var GW := 100                        # world size in cells; the cave style (seed) decides it
var GH := 100
const SIMPLE_MAP := false
const ROOMS := 8
const STAND_Y := 5                  # sample index just above the floor plane (FLOOR / voxel + 1)

var world_seed: int = 1
var demo := false                    # the dev demo level: one example of every cave style side by side, joined by corridors
var demo_regions: Array = []         # [{name, start: Vector3 (world), centre: Vector3}] for the demo
var volume: TerrainVolume
var generator: TerrainGenerator
var terrain: TerrainWorld
var nav: TerrainNav
var acoustics: TerrainAcoustics
var tremor_edges: Array = []        # the handcrafted cave's tremor graph does not exist here
var mouth: Vector3 = Vector3.ZERO   # world position of the crawl tunnel out of the start chamber
var den_room: int = 1
var stats := {"air_calls": 0, "air_ms": 0.0, "path_calls": 0, "path_ms": 0.0, "ground_calls": 0, "ground_ms": 0.0}
var _material := StandardMaterial3D.new()
var _offset := Vector3(0.0, FLOOR, 0.0)   # world -> volume

func is_terrain() -> bool:
	return true

## The demo level (dev menu): classic, warren, caverns and galleries, each generated exactly as in a game with seeds
## 1 to 4, placed in a 2 x 2 block with a 5 m rock wall between them and one corridor joining each neighbouring pair.
func _build_demo() -> void:
	var gap := 10
	var seeds := [1, 2, 3, 4]
	var profs: Array = []
	for s in seeds:
		profs.append(TerrainGenerator.profile_for(s))
	var offs := [Vector2i(0, 0), Vector2i(int(profs[0]["gw"]) + gap, 0),
		Vector2i(0, maxi(int(profs[0]["gh"]), int(profs[1]["gh"])) + gap),
		Vector2i(int(profs[2]["gw"]) + gap, maxi(int(profs[0]["gh"]), int(profs[1]["gh"])) + gap)]
	GW = maxi(offs[1].x + int(profs[1]["gw"]), offs[3].x + int(profs[3]["gw"]))
	GH = maxi(offs[2].y + int(profs[2]["gh"]), offs[3].y + int(profs[3]["gh"]))
	volume = TerrainVolume.new(Vector3i(GW, 32, GH), CELL)
	volume.density.fill(TerrainVolume.SOLID)
	generator = TerrainGenerator.new()
	generator.start_leaf = true
	generator.flat_floor = true
	generator.profile = profs[0]
	var first_room: Array = []      # index of each region's first room in the merged list
	for r in 4:
		var sub := TerrainVolume.new(Vector3i(int(profs[r]["gw"]), 32, int(profs[r]["gh"])), CELL)
		var g := TerrainGenerator.new()
		g.generate(sub, seeds[r], int(profs[r]["rooms"]), true)
		for z in range(0, sub.nz + 1):
			for y in range(0, sub.ny + 1):
				var src := sub.idx(0, y, z)
				var dst := volume.idx(offs[r].x, y, offs[r].y + z)
				for x in range(0, sub.nx + 1):
					volume.density[dst + x] = sub.density[src + x]
					volume.material[dst + x] = sub.material[src + x]
		var shift := Vector3(offs[r].x * CELL, 0.0, offs[r].y * CELL)
		var base := generator.rooms.size()
		first_room.append(base)
		for rm in g.rooms:
			var d: Dictionary = rm.duplicate()
			d["pos"] = (rm["pos"] as Vector3) + shift
			generator.rooms.append(d)
		for t in g.tunnels:
			generator.tunnels.append({"a": int(t["a"]) + base, "b": int(t["b"]) + base, "r": t["r"]})
		for nich in g.niches:
			generator.niches.append(nich + shift)
		var st: Vector3 = g.rooms[0]["pos"] + shift
		demo_regions.append({"name": String(profs[r]["name"]).to_upper(), "start": Vector3(st.x, 0.0, st.z)})
	# corridors between neighbouring regions: the closest pair of ordinary rooms (not the start chambers)
	var links := [Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 3), Vector2i(2, 3)]
	for l in links:
		var best := Vector2i(-1, -1)
		var bd := INF
		var a_end: int = first_room[l.x + 1] if l.x + 1 < 4 else generator.rooms.size()
		var b_end: int = first_room[l.y + 1] if l.y + 1 < 4 else generator.rooms.size()
		for i in range(first_room[l.x] + 1, a_end):
			for j in range(first_room[l.y] + 1, b_end):
				var d: float = (generator.rooms[i]["pos"] as Vector3).distance_to(generator.rooms[j]["pos"])
				if d < bd:
					bd = d
					best = Vector2i(i, j)
		var pa: Vector3 = generator.rooms[best.x]["pos"]
		var pb: Vector3 = generator.rooms[best.y]["pos"]
		volume.carve_capsule(Vector3(pa.x, 3.0, pa.z), Vector3(pb.x, 3.0, pb.z), 1.0, 99, 0)
	for r in 4:
		var s: Vector3 = demo_regions[r]["start"]
		demo_regions[r]["centre"] = Vector3((offs[r].x + int(profs[r]["gw"]) * 0.5) * CELL, 0.0, (offs[r].y + int(profs[r]["gh"]) * 0.5) * CELL)

func _ready() -> void:
	add_to_group("cave")
	var t0 := Time.get_ticks_msec()
	if demo:
		_build_demo()
	else:
		var prof := TerrainGenerator.profile_for(world_seed)
		GW = prof["gw"]
		GH = prof["gh"]
		volume = TerrainVolume.new(Vector3i(GW, 32, GH), CELL)
		generator = TerrainGenerator.new()
		generator.generate(volume, world_seed, int(prof["rooms"]), true)
	_material.albedo_color = Color(0.12, 0.12, 0.12)
	_material.roughness = 1.0
	terrain = TerrainWorld.new()
	terrain.material = _material
	terrain.position = -_offset
	add_child(terrain)
	terrain.setup(volume)
	terrain.budgeted = OS.get_environment("BT_NO_BUDGET") == ""   # a dig is rebuilt over several frames, not in one hitch (env var: A/B tests)
	for k in terrain.work_sum:
		terrain.work_sum[k] = 0.0       # the initial full build does not count as dig work
	nav = TerrainNav.new()
	add_child(nav)
	nav.setup(terrain)
	acoustics = TerrainAcoustics.new()
	add_child(acoustics)
	acoustics.setup(terrain, nav)
	_build_markers()
	Propagation.cave = self
	if NetSession.sim_mode:
		var tm := Timer.new()
		tm.wait_time = 30.0
		tm.autostart = true
		tm.timeout.connect(func() -> void: print("TERRAIN STATS t=%.0fs %s" % [Time.get_ticks_msec() / 1000.0, str(stats)]))
		add_child(tm)
	print("Terrain cave: seed %d, %d rooms, %d tunnels, built in %d ms (%d nodes)" % [
		world_seed, generator.rooms.size(), generator.tunnels.size(), Time.get_ticks_msec() - t0, nav.node_count(false)])

# ---- coordinates ---------------------------------------------------------------------------

func _local(p: Vector3) -> Vector3:
	return p + _offset

func _world(p: Vector3) -> Vector3:
	return p - _offset

func _room_pos(i: int) -> Vector3:
	var p: Vector3 = generator.rooms[i]["pos"]
	return Vector3(p.x, 0.0, p.z)

# ---- the 2D grid the renderer and AI read ---------------------------------------------------

func is_open(i: int, j: int) -> bool:
	return i >= 0 and j >= 0 and i < GW and j < GH and nav.small_grid().has_point(volume.idx(i, STAND_Y, j))

## Heights (world y) in column (i, j) where the sonar should test for sight: just above the floor of each
## stretch of open air within `reach` metres of height `y_ref`. The renderer's grid used to test only the
## original floor row, so dug ramps and raised or sunken tunnels never lit up: some straight parts of a dug
## tunnel drew outlines (the ones at the old floor level) and the rest stayed black.
func sight_points(i: int, j: int, y_ref: float, reach: float = 3.0) -> Array:
	var out: Array = []
	if i < 0 or j < 0 or i >= GW or j >= GH:
		return out
	var k0 := maxi(1, int((y_ref + FLOOR - reach) / volume.voxel))
	var k1 := mini(volume.ny - 2, int((y_ref + FLOOR + reach) / volume.voxel))
	for k in range(k0, k1 + 1):
		if volume.get_d(i, k, j) < 0.0 and volume.get_d(i, k - 1, j) >= 0.0 and volume.get_d(i, k + 1, j) < 0.0:
			out.append(Vector3(X0 + (i + 0.5) * CELL, (k - 0.5) * volume.voxel - FLOOR + 0.3, Z0 + (j + 0.5) * CELL))
			if out.size() >= 3:
				break
	return out

func is_open_big(i: int, j: int) -> bool:
	return i >= 0 and j >= 0 and i < GW and j < GH and nav._grids[1].has_point(volume.idx(i, STAND_Y, j))

## Height of the open space above the floor in that column (0 when closed).
func ceiling_at(i: int, j: int) -> float:
	if not is_open(i, j):
		return 0.0
	var n := 0
	while n < 20 and volume.get_d(i, STAND_Y + n, j) < 0.0:
		n += 1
	return 0.5 + n * CELL

func world_to_cell(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x - X0) / CELL), floori((p.z - Z0) / CELL))

func cell_center(c: Vector2i) -> Vector3:
	return Vector3(X0 + (c.x + 0.5) * CELL, 0.0, Z0 + (c.y + 0.5) * CELL)

func in_start_chamber(p: Vector3) -> bool:
	var r0: Dictionary = generator.rooms[0]
	return Vector2(p.x - r0["pos"].x, p.z - r0["pos"].z).length() < float(r0["r"]) + 0.6

func tremor_node_at(p: Vector3) -> String:
	for i in generator.rooms.size():
		if Vector2(p.x - generator.rooms[i]["pos"].x, p.z - generator.rooms[i]["pos"].z).length() < float(generator.rooms[i]["r"]):
			return "room_%d" % i
	return "tunnel" if is_open(world_to_cell(p).x, world_to_cell(p).y) else ""

func set_fullbright(on: bool) -> void:
	_material.albedo_color = Color(0.6, 0.6, 0.6) if on else Color(0.12, 0.12, 0.12)

# ---- routes (same contract as Cave) ---------------------------------------------------------

func path_points(a: Vector3, b: Vector3, big: bool = false) -> Array:
	var t0 := Time.get_ticks_usec()
	stats["path_calls"] += 1
	var out: Array = []
	for p in nav.path_points(_local(a), _local(b), big):
		out.append(Vector3(p.x, 0.0, p.z))
	stats["path_ms"] += (Time.get_ticks_usec() - t0) / 1000.0
	return out

## {length, first}: shortest walkable route for sound, and the farthest route point the listener
## can still see (the opening the sound comes through). Same rule as Cave.air_path.
func air_path(a: Vector3, b: Vector3) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	stats["air_calls"] += 1
	var res := _air_path(a, b)
	stats["air_ms"] += (Time.get_ticks_usec() - t0) / 1000.0
	return res

func _air_path(a: Vector3, b: Vector3) -> Dictionary:
	var la := _local(a)
	var lb := _local(b)
	if not nav.reachable(la, lb, false):
		return {"length": INF, "first": b}
	var pts: Array = []
	for p in nav.path_points(la, lb, false):
		pts.append(Vector3(p.x, 0.0, p.z))
	if pts.size() < 2:
		return {"length": a.distance_to(b), "first": b}
	var length := 0.0
	for k in range(1, pts.size()):
		length += (pts[k - 1] as Vector3).distance_to(pts[k])
	var best := 1
	for k in range(1, pts.size()):
		var p3: Vector3 = pts[k]
		p3.y = a.y
		if Propagation.has_los(a, p3):
			best = k
		else:
			break
	var first: Vector3 = pts[best]
	first.y = a.y
	if best == pts.size() - 1:
		first = b
	return {"length": length, "first": first}

## Tremor distance for Propagation (replaces the cave's hand-placed tremor graph).
func ground_d_eff(origin: Vector3, listener: Vector3) -> float:
	var t0 := Time.get_ticks_usec()
	stats["ground_calls"] += 1
	var d := acoustics.ground_d_eff(_local(origin) + Vector3.UP * 0.5, _local(listener) + Vector3.UP * 0.5)
	stats["ground_ms"] += (Time.get_ticks_usec() - t0) / 1000.0
	return d

func _exit_tree() -> void:
	print("TERRAIN STATS %s" % str(stats))

# ---- markers derived from the generated layout ----------------------------------------------

func _mark(group: String, node_name: String, p: Vector3) -> void:
	var mk := Marker3D.new()
	mk.name = node_name
	mk.position = Vector3(p.x, 0.0, p.z)
	add_child(mk)
	mk.add_to_group(group)

func marker_positions(group: String) -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group(group):
		if n.get_parent() == self:
			out.append((n as Node3D).global_position)
	return out

func _build_markers() -> void:
	var rooms: Array[Dictionary] = generator.rooms
	var start := _room_pos(0)
	# the den: the room farthest from the start chamber; the exit beacon: the next farthest
	var order: Array = range(1, rooms.size())
	order.sort_custom(func(a: int, b: int) -> bool: return _room_pos(a).distance_to(start) > _room_pos(b).distance_to(start))
	den_room = order[0]
	var exit_room: int = order[1] if order.size() > 1 else order[0]
	var near_room: int = order[order.size() - 1]
	_mark("player_spawn", "spawn_1", start + Vector3(-1.2, 0, 0))
	_mark("player_spawn", "spawn_2", start + Vector3(1.2, 0, 0))
	_mark("deposit_area", "deposit", start)
	_mark("ambient_drip", "drip", _room_pos(near_room))
	_mark("test_exit", "test_exit", _room_pos(exit_room) + Vector3(1.5, 0, 0))
	# crawl tunnel mouth: leave the start chamber toward the room it is connected to
	var link := near_room
	for t in generator.tunnels:
		if t["a"] == 0 or t["b"] == 0:
			link = t["b"] if t["a"] == 0 else t["a"]
	var dir := (_room_pos(link) - start)
	dir.y = 0.0
	mouth = start + dir.normalized() * (float(rooms[0]["r"]) + 0.5)
	# predator: patrols the den first, then every other ordinary room
	_mark("predator_waypoint", "pw_1", _room_pos(den_room))
	var n := 2
	for i in range(1, rooms.size()):
		if i != den_room:
			_mark("predator_waypoint", "pw_%d" % n, _room_pos(i))
			n += 1
	# prey: feeding spots and flee nodes in the ordinary rooms (not the start, not the den)
	var spot := 1
	var flee := 1
	for i in range(1, rooms.size()):
		var c := _room_pos(i)
		var r: float = rooms[i]["r"]
		_mark("flee_node", "flee_%d" % flee, c + Vector3(0.4 * r, 0, 0))
		flee += 1
		if i != den_room:
			_mark("feeding_spot", "feed_%d" % spot, c)
			spot += 1
			_mark("feeding_spot", "feed_%d" % spot, c + Vector3(-0.45 * r, 0, 0.3 * r))
			spot += 1
	var h := 1
	for nich in generator.niches:
		_mark("hide_crevice", "hide_%d" % h, nich)
		h += 1
