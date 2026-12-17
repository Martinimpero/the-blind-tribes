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
var extra_water: Array = []          # more water of the same kind as `pools` (same fields): the lobes that make a lake irregular and the segments of streams
var pools: Array = []                # water: [{pos (world, y 0), r (waterline basin radius), depth, surface (world y)}]
var ruins: Array = []                # old walls: [{pos (world x, z; y 0), angle}] masonry that cannot be dug, with a creak now and then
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

# ---- water (M9.3) --------------------------------------------------------------------------

## Grotto pools: a small side chamber is cut off an ordinary room (a short tunnel, away from every other tunnel), and
## its floor is dug into a smooth basin that the water fills. Dead ends, so nothing the creatures need is ever under
## water; the lowered floor closes the basin to their path-finding by itself. Built from the seed alone, identically on
## both peers, after the generator (so the generator's output is unchanged).
func _build_pools() -> void:
	var T := Tuning.get_default() as Tuning
	pools.clear()
	if AuthoredMap.is_authored(world_seed):
		for p in generator.profile.get("pools", []):
			var gc := Vector3(float(p["pos"][0]), 0.0, float(p["pos"][1]))
			_carve_basin(gc, float(p["r"]), safe_depth(float(p["r"]), T.pool_depth))
			pools.append({"pos": gc, "r": float(p["r"]), "depth": safe_depth(float(p["r"]), T.pool_depth), "surface": T.pool_surface})
		if not pools.is_empty():
			_shape_water()
			_build_pool_surfaces()
		return
	var want: int = 4 if demo else int(TerrainGenerator.theme_of(world_seed)["pools"])
	if want <= 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed * 7919 + 13
	var rooms: Array[Dictionary] = generator.rooms
	var start: Vector3 = rooms[0]["pos"]
	var order: Array = range(1, rooms.size())
	order.sort_custom(func(a: int, b: int) -> bool: return (rooms[a]["pos"] as Vector3).distance_to(start) > (rooms[b]["pos"] as Vector3).distance_to(start))
	var skip := {}
	if order.size() > 0:
		skip[order[0]] = true          # the den
	if order.size() > 1:
		skip[order[1]] = true          # the exit beacon
	var cand: Array = []
	for i in range(1, rooms.size()):
		if skip.has(i) or String(rooms[i]["kind"]) in ["start", "refuge", "den"]:
			continue
		cand.append(i)
	for i in range(cand.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = cand[i]
		cand[i] = cand[j]
		cand[j] = tmp
	var g_r := 5.2                       # big grottos: the lakes are wide enough for a hider to vanish into
	var size := volume.size_m()
	for room_i in cand:
		if pools.size() >= want:
			break
		var rm: Dictionary = rooms[room_i]
		var c: Vector3 = rm["pos"]
		for attempt in 36:
			g_r = [5.2, 4.4, 3.6][mini(attempt / 12, 2)]          # a big grotto if there is room, smaller ones where the cave is tight
			var ang := rng.randf() * TAU
			var dirv := Vector3(cos(ang), 0.0, sin(ang))
			var gc: Vector3 = c + dirv * (float(rm["r"]) + g_r + 1.5)
			if gc.x < g_r + 4.0 or gc.z < g_r + 4.0 or gc.x > size.x - g_r - 4.0 or gc.z > size.z - g_r - 4.0:
				continue
			var clear := true
			for k in rooms.size():
				if k != room_i and Vector2(gc.x - rooms[k]["pos"].x, gc.z - rooms[k]["pos"].z).length() < g_r + float(rooms[k]["r"]) + 2.0:
					clear = false
			for p2 in pools:
				if Vector2(gc.x - p2["pos"].x, gc.z - p2["pos"].z).length() < 2.0 * g_r + 3.0:
					clear = false
			for t in generator.tunnels:
				var pa: Vector3 = rooms[t["a"]]["pos"]
				var pb: Vector3 = rooms[t["b"]]["pos"]
				if _seg_dist_xz(gc, pa, pb) < g_r + float(t["r"]) + 2.0:
					clear = false
				if t["a"] != room_i and t["b"] != room_i and _seg_dist_xz(c + dirv * float(rm["r"]), pa, pb) < 3.0:
					clear = false      # the new door would open onto another tunnel
			for nich in generator.niches:
				if Vector2(gc.x - nich.x, gc.z - nich.z).length() < g_r + 2.0:
					clear = false
			if not clear:
				continue
			_carve_grotto(c, gc, g_r)
			var rc := g_r * 0.82
			_carve_basin(gc, rc, safe_depth(rc, T.pool_depth))
			pools.append({"pos": Vector3(gc.x, 0.0, gc.z), "r": rc, "depth": safe_depth(rc, T.pool_depth), "surface": T.pool_surface})
			break
	_shape_water()
	_build_pool_surfaces()

## Every body of water: the lakes (`pools`) and everything that makes them irregular (`extra_water`).
func all_water() -> Array:
	return pools + extra_water

const WATER_MAX := 60                 # the shader holds 64

## Natural shapes: a lake is never a plain circle. Round the main basin of each lake, lobes of different sizes are dug along a random
## long axis (so lakes are long, bent and uneven), and streams meander from a lake to its nearest neighbour (a river with ponds on it).
## A lobe that would cut into rock is dropped, and a stream that runs into a wall simply ends there. Seed only: identical on both peers.
func _shape_water() -> void:
	extra_water.clear()
	if pools.is_empty():
		return
	var T := Tuning.get_default() as Tuning
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed * 104729 + 7
	for base in pools.duplicate():
		# the lake becomes a bent, uneven body: a chain of overlapping lobes along an arc through the main basin, with a few bays
		var c: Vector3 = base["pos"]
		var r: float = float(base["r"])
		var axis := rng.randf() * TAU
		var bend := rng.randf_range(-0.5, 0.5)
		var n_side := rng.randi_range(3, 4)
		for side in [-1.0, 1.0]:
			var p := c
			var ang := axis if side > 0.0 else axis + PI
			for k in n_side:
				ang += bend * 0.5 * side + rng.randf_range(-0.35, 0.35)
				p += Vector3(cos(ang), 0.0, sin(ang)) * r * rng.randf_range(0.55, 0.8)
				var lr := r * rng.randf_range(0.5, 0.95) * (1.0 - 0.1 * float(k))
				if not _add_lobe(p, lr, float(base["depth"]) * rng.randf_range(0.75, 1.0)):
					break
				if rng.randf() < 0.5:                                           # a small bay off the side
					var ba := ang + (PI * 0.5) * (1.0 if rng.randf() < 0.5 else -1.0)
					_add_lobe(p + Vector3(cos(ba), 0.0, sin(ba)) * lr * 0.9, lr * rng.randf_range(0.35, 0.55), float(base["depth"]) * 0.7)
	# rivers: from a lake, the longest open run across its hall, winding, shallower than the lakes; it ends at the wall or a doorway
	var rivers := 0
	for base in pools:
		if rivers >= 4:
			break
		var c: Vector3 = base["pos"]
		var best_dir := Vector3.ZERO
		var best_len := 0
		for k in 16:
			var d := Vector3(cos(TAU * float(k) / 16.0), 0.0, sin(TAU * float(k) / 16.0))
			var len := 0
			for st in range(int(float(base["r"]) * 1.4), 26):
				var q := c + d * float(st)
				if volume.sample(Vector3(q.x, 2.6, q.z)) < 0.0 and volume.sample(Vector3(q.x + d.z * 1.3, 2.6, q.z - d.x * 1.3)) < 0.0 and volume.sample(Vector3(q.x - d.z * 1.3, 2.6, q.z + d.x * 1.3)) < 0.0:
					len += 1
				else:
					break
			if len > best_len:
				best_len = len
				best_dir = d
		if best_len < 6:
			continue
		rivers += 1
		var side_v := Vector3(-best_dir.z, 0.0, best_dir.x)
		var phase := rng.randf() * TAU
		var wob := rng.randf_range(0.8, 1.6)
		var rr := rng.randf_range(1.3, 1.8)
		var start := int(float(base["r"]) * 1.2)
		for st in range(start, start + best_len):
			var f := float(st - start) / float(maxi(best_len, 1))
			var p := c + best_dir * float(st) + side_v * sin(f * TAU * 1.2 + phase) * wob
			if (st - start) % 10 >= 3 and (st - start) % 10 <= 6 and st - start > 2:
				continue                                    # a deliberate dry crossing: the stream is broken here every ten metres
			if not _add_lobe(p, rr * (1.0 + 0.25 * sin(float(st) * 0.9)), T.pool_depth * 0.3):          # a ford: shallow enough to walk across (one nav step), never a trench
				break

## Dig one more basin of water if there is room: its centre and ring must be open floor (never cut into a wall).
func _add_lobe(p: Vector3, r: float, depth: float) -> bool:
	if extra_water.size() >= WATER_MAX:
		return false
	var open := 0
	for k in 8:
		var a := TAU * float(k) / 8.0
		if volume.sample(Vector3(p.x + cos(a) * r * 0.85, 2.6, p.z + sin(a) * r * 0.85)) < 0.0:
			open += 1
	if open < 6 or volume.sample(Vector3(p.x, 2.6, p.z)) >= 0.0:
		return false
	var T := Tuning.get_default() as Tuning
	depth = safe_depth(r, depth)
	_carve_basin(p, r, depth)
	extra_water.append({"pos": Vector3(p.x, 0.0, p.z), "r": r, "depth": depth, "surface": T.pool_surface})
	return true

## A basin must never be a trap: its sides stay gentler than about 28 degrees (the steepest slope of the cosine profile is
## depth * PI / (2 * r)), so anyone standing in the deepest water can simply walk out.
static func safe_depth(r: float, depth: float) -> float:
	return minf(depth, 0.34 * r)

## The tunnels of every map (the baked ones above all) pinch in places to a gap one sample (0.5 m) wide, or a diagonal squeeze between two rocks: open
## for the walking graph but too tight for any body (the nest exit of the Deep could not be left at all). Along the shortest ground
## route of every tunnel the passage is opened to a body's width (0.84 m, still under the hunter's 1 m, so what the hunter cannot enter
## stays shut to it). A tunnel that is sealed has no route and stays sealed.
func _widen_squeezes() -> void:
	var v := volume.voxel
	var sy := STAND_Y
	for t in generator.tunnels:
		var pa: Vector3 = generator.rooms[int(t["a"])]["pos"]
		var pb: Vector3 = generator.rooms[int(t["b"])]["pos"]
		var start := Vector2i(roundi(pa.x / v), roundi(pa.z / v))
		var goal := Vector2i(roundi(pb.x / v), roundi(pb.z / v))
		var prev := {start: start}
		var queue: Array = [start]
		var qi := 0
		var found := false
		while qi < queue.size() and not found:
			var c: Vector2i = queue[qi]
			qi += 1
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + d
				if prev.has(n) or n.x < 1 or n.y < 1 or n.x >= volume.nx or n.y >= volume.nz:
					continue
				if volume.get_d(n.x, sy, n.y) >= 0.0 or volume.get_d(n.x, sy - 1, n.y) < 0.0:
					continue
				prev[n] = c
				queue.append(n)
				if n == goal:
					found = true
					break
		if not found:
			continue
		var path: Array[Vector2i] = []
		var c2: Vector2i = goal
		while c2 != start:
			path.append(c2)
			c2 = prev[c2]
		path.append(start)
		for k in range(1, path.size()):
			var a := Vector3(path[k - 1].x * v, FLOOR + 0.45, path[k - 1].y * v)
			var b := Vector3(path[k].x * v, FLOOR + 0.45, path[k].y * v)
			volume.carve_capsule(a, b, 0.42, 99)

## Rubble mounds and ledges of the baked and generated floors can be steeper than a body climbs (40 degrees; a ledge up to a metre high
## is a wall to a walker). Where the floor of two neighbouring samples differs by more than a gentle slope but less than a metre (a mound,
## a step: not a wall or a pillar), the lower sample is raised until the slope is gentle, so every such place becomes a walkable ramp.
func _ease_steep_floors() -> void:
	var v := volume.voxel
	var nx := volume.nx
	var nz := volume.nz
	var h := PackedFloat32Array()
	h.resize((nx + 1) * (nz + 1))
	h.fill(NAN)
	for z in range(1, nz):
		for x in range(1, nx):
			for k in range(3, volume.ny - 4):
				if volume.get_d(x, k - 1, z) >= 0.0 and volume.get_d(x, k, z) < 0.0:
					if volume.get_d(x, k + 1, z) < 0.0 and volume.get_d(x, k + 2, z) < 0.0:
						var d0 := volume.get_d(x, k - 1, z)
						var d1 := volume.get_d(x, k, z)
						h[z * (nx + 1) + x] = (float(k - 1) + d0 / maxf(d0 - d1, 0.0001)) * v
					break
	var h0 := h.duplicate()
	var rise := 0.36 * v / 0.5          # about 36 degrees per sample
	var raised := 0
	for pass_i in 8:
		var changed := false
		for z in range(1, nz):
			for x in range(1, nx):
				var i := z * (nx + 1) + x
				if is_nan(h[i]):
					continue
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var j: int = (z + d.y) * (nx + 1) + x + d.x
					if is_nan(h[j]):
						continue
					var diff: float = h[j] - h[i]
					if diff > rise + 0.01 and diff < 1.05:
						h[i] = minf(h[j] - rise, h0[i] + 0.5)      # never piles more than half a metre onto one sample
						changed = true
		if not changed:
			break
	for z in range(1, nz):
		for x in range(1, nx):
			var i := z * (nx + 1) + x
			if is_nan(h[i]):
				continue
			var at_centre := false
			for rm in generator.rooms:
				if Vector2(float(x) * v - (rm["pos"] as Vector3).x, float(z) * v - (rm["pos"] as Vector3).z).length() < 2.0:
					at_centre = true        # the middle of a room is where creatures start and patrol: never built up
					break
			if at_centre:
				continue
			# write the raised floor into the density: solid up to height h[i]
			for k in range(2, volume.ny - 2):
				var want: float = h[i] - float(k) * v
				if want < -v:
					break
				var idx := volume.idx(x, k, z)
				if want > volume.density[idx] and want > 0.0 and volume.density[idx] < 0.0:
					volume.density[idx] = minf(want, TerrainVolume.SOLID)
					raised += 1
	if OS.get_environment("BT_EASE_LOG") != "":
		print("EASE raised %d samples" % raised)

## Ruins: a stretch of a room's wall is old masonry (the fifth material: magenta on the map, cannot be dug, a failed strike
## when you try). Only the material of cells that are already rock changes, so the cave's shape, its paths and its digging
## limits elsewhere stay exactly as they were. Built from the seed alone, after the generator, identically on both peers.
func _build_ruins() -> void:
	ruins.clear()
	var rooms: Array[Dictionary] = generator.rooms
	if rooms.size() < 4:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed * 6151 + 29
	var start: Vector3 = rooms[0]["pos"]
	var order: Array = range(1, rooms.size())
	order.sort_custom(func(a: int, b: int) -> bool: return (rooms[a]["pos"] as Vector3).distance_to(start) > (rooms[b]["pos"] as Vector3).distance_to(start))
	var cand: Array = []
	for i in order:
		if String(rooms[i]["kind"]) in ["start", "refuge"]:
			continue
		cand.append(i)
	for i in range(cand.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = cand[i]
		cand[i] = cand[j]
		cand[j] = tmp
	var v := volume.voxel
	for room_i in cand.slice(0, int(TerrainGenerator.theme_of(world_seed)["ruins"])):
		var rm: Dictionary = rooms[room_i]
		var c: Vector3 = rm["pos"]
		var ang := rng.randf() * TAU
		var radial := Vector3(cos(ang), 0.0, sin(ang))
		var tang := Vector3(-radial.z, 0.0, radial.x)
		var fy: float = rm["floor"]
		var marked := 0
		var d := float(rm["r"]) - 0.4
		while d <= float(rm["r"]) + 1.4:
			var l := -2.4
			while l <= 2.4:
				var y := fy
				while y <= fy + 3.4:
					var p := c + radial * d + tang * l
					var x := roundi(p.x / v)
					var yy := roundi(y / v)
					var z := roundi(p.z / v)
					if x >= 0 and z >= 0 and yy >= 0 and x <= volume.nx and z <= volume.nz and yy <= volume.ny and volume.get_d(x, yy, z) > -0.7:      # rock and the skin of air next to it (the outline is read at the surface)
						volume.material[volume.idx(x, yy, z)] = TerrainVolume.Mat.MASONRY
						marked += 1
					y += v
				l += v
			d += v
		if marked > 0:
			var mid := c + radial * (float(rm["r"]) + 0.2)
			ruins.append({"pos": Vector3(mid.x, 0.0, mid.z), "angle": ang})
	if String(TerrainGenerator.PROFILES[posmod(world_seed - 1, TerrainGenerator.PROFILES.size())]) == "galleries":
		_build_great_hall(cand)

## ANCIENT RUINS (designed set piece): the Great Hall. In the biggest candidate room four masonry pillars stand in a square
## (full height, undiggable, purple on sonar) with an arch between the two nearer ones. They split the room into a ring and a
## centre with four gaps about 1.8 m wide: a hider can slip between pillars, the hunter must commit to a gap, and a stomp cannot
## fill masonry. The pillars are volume data (solid for everybody, replicated for free); only the arch is a model.
func _build_great_hall(cand: Array) -> void:
	var rooms: Array[Dictionary] = generator.rooms
	var best := -1
	for i in cand:
		if best < 0 or float(rooms[i]["r"]) > float(rooms[best]["r"]):
			best = i
	if best < 0 or float(rooms[best]["r"]) < 2.4:
		return
	var rm: Dictionary = rooms[best]
	var c: Vector3 = rm["pos"]
	var off: float = minf(float(rm["r"]) * 0.45, 1.7)
	var fy: float = rm["floor"]
	var v := volume.voxel
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var cc := Vector2(c.x + sx * off, c.z + sz * off)
			volume.fill_cylinder(cc, 0.55, fy - 0.5, fy + 2.2 * float(rm["r"]))
			var y := fy - 0.5
			while y <= fy + 2.2 * float(rm["r"]):
				for ix in range(-2, 3):
					for iz in range(-2, 3):
						var x := roundi(cc.x / v) + ix
						var z := roundi(cc.y / v) + iz
						var yy := roundi(y / v)
						if x >= 0 and z >= 0 and yy >= 0 and x <= volume.nx and z <= volume.nz and yy <= volume.ny and volume.get_d(x, yy, z) > -0.7 and Vector2(x * v, z * v).distance_to(cc) < 1.1:
							volume.material[volume.idx(x, yy, z)] = TerrainVolume.Mat.MASONRY
				y += v
	ruins.append({"pos": Vector3(c.x, 0.0, c.z + off), "angle": PI * 0.5, "hall": true})

static func _seg_dist_xz(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var ap := Vector2(p.x - a.x, p.z - a.z)
	var t := clampf(ap.dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return (ap - ab * t).length()

func _carve_grotto(room_c: Vector3, gc: Vector3, g_r: float) -> void:
	volume.carve_sphere(Vector3(gc.x, 2.0 + 0.55 * g_r, gc.z), g_r, 99)
	volume.fill_below(Vector2(gc.x, gc.z), g_r * 1.6, 2.0)
	volume.carve_capsule(Vector3(room_c.x, 3.0, room_c.z), Vector3(gc.x, 3.0, gc.z), 1.0, 99)

## A smooth basin dug into the floor (volume space: the floor is at 2.0): depth `depth` at the centre, flat rim at radius rc.
func _carve_basin(gc: Vector3, rc: float, depth: float) -> void:
	var v := volume.voxel
	var x0 := maxi(floori((gc.x - rc) / v), 0)
	var x1 := mini(ceili((gc.x + rc) / v), volume.nx)
	var z0 := maxi(floori((gc.z - rc) / v), 0)
	var z1 := mini(ceili((gc.z + rc) / v), volume.nz)
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			var d := Vector2(x * v - gc.x, z * v - gc.z).length()
			if d >= rc:
				continue
			var ys := 2.0 - depth * 0.5 * (1.0 + cos(PI * d / rc))
			for y in range(0, volume.ny + 1):
				var py := y * v
				if py > 2.25:
					break
				var i := volume.idx(x, y, z)
				volume.density[i] = minf(volume.density[i], ys - py)

func _build_pool_surfaces() -> void:
	for p in all_water():
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = p["r"] + 0.3
		cyl.bottom_radius = p["r"] + 0.3
		cyl.height = 0.02
		cyl.radial_segments = 32
		mi.mesh = cyl
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color.BLACK       # the sonar draws no water; only its outline
		mi.material_override = m
		mi.name = "Water_%d" % get_child_count()
		add_child(mi)
		mi.position = Vector3(p["pos"].x, p["surface"], p["pos"].z)

## Radius where the floor of the basin crosses the water surface: the visible edge of the water.
func waterline_radius(pl: Dictionary) -> float:
	var frac := clampf(2.0 * (-float(pl["surface"])) / float(pl["depth"]) - 1.0, -1.0, 1.0)
	return float(pl["r"]) * acos(frac) / PI

## The real ground under a start place. Markers sit at y = 0 but the floor can be up to a metre higher or lower there; a body put
## inside the rock has no collision to stand on and falls out of the map, so every start is snapped to the surface first.
func grounded(p: Vector3) -> Vector3:
	if not is_inside_tree():
		return p
	var space := get_world_3d().direct_space_state
	# the spot itself, or the nearest bit of open ground with head room if the marker sits in the rock
	for off in [Vector2.ZERO, Vector2(0.5, 0), Vector2(-0.5, 0), Vector2(0, 0.5), Vector2(0, -0.5), Vector2(0.9, 0.9), Vector2(-0.9, 0.9), Vector2(0.9, -0.9), Vector2(-0.9, -0.9), Vector2(1.4, 0), Vector2(-1.4, 0), Vector2(0, 1.4), Vector2(0, -1.4)]:
		var q := p + Vector3(off.x, 0.0, off.y)
		var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 1.2, q + Vector3.DOWN * 3.0, 1))
		if h.is_empty():
			continue
		var g: Vector3 = h["position"]
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(g + Vector3.UP * 0.05, g + Vector3.UP * 1.45, 1)).is_empty():
			continue
		if (h["normal"] as Vector3).y < 0.7:
			continue
		return g
	return p

## True when the point is over a pool (creatures walk at y = 0, so this goes by the floor plan only).
func in_pool(p: Vector3) -> bool:
	for pl in all_water():
		if Vector2(p.x - pl["pos"].x, p.z - pl["pos"].z).length() < waterline_radius(pl):
			return true
	return false

## Depth of the water over a point's feet (0 on dry ground).
func water_depth_at(p: Vector3) -> float:
	for pl in all_water():
		if Vector2(p.x - pl["pos"].x, p.z - pl["pos"].z).length() < float(pl["r"]) + 0.3 and p.y < float(pl["surface"]):
			return float(pl["surface"]) - p.y
	return 0.0

## Volume-space cylinders where digging is refused (the pools and a margin around them).
func pool_zones() -> Array:
	var out: Array = []
	for p in all_water():
		out.append({"c": Vector3(p["pos"].x, 0.0, p["pos"].z), "r": float(p["r"]) + 1.2})
	return out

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
		if AuthoredMap.is_authored(world_seed):
			if not AuthoredMap.build(volume, generator, world_seed):
				push_error("authored map missing: falling back to a generated cave")
				generator.generate(volume, 1, int(TerrainGenerator.profile_for(1)["rooms"]), true)
		else:
			generator.generate(volume, world_seed, int(prof["rooms"]), true)
	_build_pools()
	if not demo:
		if OS.get_environment("BT_NO_WIDEN") == "":
			_widen_squeezes()
		if OS.get_environment("BT_NO_EASE") == "":
			_ease_steep_floors()
	if not AuthoredMap.is_authored(world_seed):
		_build_ruins()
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
	for pl in all_water():
		nav.water.append({"c": Vector2(pl["pos"].x, pl["pos"].z), "r": waterline_radius(pl), "y": 2.0 + float(pl["surface"])})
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

## Whether a creature of that size (big = the hunter) can walk from a to b right now (dug tunnels count: the nav follows edits).
func reachable_for(a: Vector3, b: Vector3, big: bool) -> bool:
	return nav.reachable(_local(a), _local(b), big)

## Where a hider who went into a narrow passage at `target` can come out, as far as a hunter at `hunter` is concerned: for each room
## near the target, follow the narrow route from the target towards it and take the first point the hunter can reach on foot. Returns
## candidates {"pos", "hunter_len", "target_len"} sorted so that the exit the hunter can get to before the hider comes first. This is
## knowledge of the MAP (what the tunnels connect), not of where any player is: `target` is only where the hunter heard it.
func narrow_exits(target: Vector3, hunter: Vector3, max_range: float = 45.0) -> Array:
	var out: Array = []
	var lt := _local(target)
	var lh := _local(hunter)
	for i in generator.rooms.size():
		var rp: Vector3 = generator.rooms[i]["pos"]
		if Vector2(rp.x - target.x, rp.z - target.z).length() > max_range:
			continue
		var pts: Array = nav.path_points(lt, _local(Vector3(rp.x, 0.0, rp.z)), false)
		if pts.size() < 2:
			continue
		var tl := 0.0
		for k in range(1, pts.size()):
			tl += (pts[k - 1] as Vector3).distance_to(pts[k])
			if nav.reachable(lh, pts[k], true):
				var hp: Array = nav.path_points(lh, pts[k], true)
				var hl: float = nav.route_length(hp)
				var wp := _world(pts[k])
				wp.y = 0.0
				var dup := false
				for o in out:
					if (o["pos"] as Vector3).distance_to(wp) < 3.0:
						dup = true
				if not dup:
					out.append({"pos": wp, "hunter_len": hl, "target_len": tl})
				break
	out.sort_custom(func(a, b) -> bool: return (float(a["hunter_len"]) - float(a["target_len"])) < (float(b["hunter_len"]) - float(b["target_len"])))
	return out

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

## Spots where creatures stand or patrol are never in a lake (a hider hides in the water by choice, not by the map's say-so).
const NOT_IN_WATER := ["feeding_spot", "flee_node", "predator_waypoint", "ambient_drip", "test_exit"]

func _in_lake(p: Vector3, margin: float = 1.3) -> bool:
	for pl in all_water():
		if Vector2(p.x - pl["pos"].x, p.z - pl["pos"].z).length() < waterline_radius(pl) + margin:
			return true
	return false

## A spot that fell in a lake is moved to the nearest dry, open ground on the lake's shore (a different bearing for each, so spots do not stack).
func _shore_spot(p: Vector3, group: String, salt: int) -> Variant:
	for pl in all_water():
		var c := Vector3(pl["pos"].x, 0.0, pl["pos"].z)
		var wl := waterline_radius(pl)
		if Vector2(p.x - c.x, p.z - c.z).length() >= wl + 1.3:
			continue
		var base: float = float(salt % 16) / 16.0 * TAU
		for ring in [1.1, 2.0, 3.0]:
			for k in 16:
				var ang := base + TAU * k / 16.0
				var q: Vector3 = c + Vector3(cos(ang), 0.0, sin(ang)) * (wl + ring)
				var cell := world_to_cell(q)
				if (is_open_big(cell.x, cell.y) if group == "predator_waypoint" else is_open(cell.x, cell.y)) and not _in_lake(q, 0.9):
					return q
		return null
	return p

func _mark(group: String, node_name: String, p: Vector3) -> void:
	if group in NOT_IN_WATER and _in_lake(p):
		var moved = _shore_spot(p, group, node_name.hash())
		if moved == null:
			return
		p = moved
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
		var nc := world_to_cell(nich)
		if not is_open(nc.x, nc.y):
			continue                  # a pocket with no standing room is not a hiding place
		_mark("hide_crevice", "hide_%d" % h, nich)
		h += 1
