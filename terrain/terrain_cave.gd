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

func _ready() -> void:
	add_to_group("cave")
	var t0 := Time.get_ticks_msec()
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
