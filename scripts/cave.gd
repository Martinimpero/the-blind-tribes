extends Node3D
## Grey-box cave (Spec M), generated from the ZONES table below so the layout is one
## editable list. Every zone is tagged with a tremor-graph node; zones that share a name
## share a node. Water cells have no tremor node, so tremor cannot cross them.
##
## Coordinates: x east, z south, y up, metres. Floor is y = 0.

const Propagation = preload("res://scripts/propagation.gd")
const Tuning = preload("res://resources/tuning.gd")

const CELL := 0.5
## The start chamber (deposit and healing point), x and z in metres.
const START_RECT := Rect2(2.0, -26.0, 8.0, 8.0)
## Ceiling height a large creature needs. The 0.5 m crawlspaces are below it.
const BIG_MIN_CEILING := 1.2
const X0 := -25.0
const Z0 := -30.0
const GW := 120
const GH := 96

## Test layout: just the start chamber, a wide tunnel and one big room. Flip to false for
## the full Spec M cave (stone gallery, soil tunnels, grotto, predator den).
const SIMPLE_MAP := false

const ZONES_SIMPLE := [
	["start_chamber", 2.0, -26.0, 10.0, -18.0, 3.0, "stone"],
	["start_tunnel", 4.5, -18.0, 7.5, -12.0, 3.0, "stone"],
	["room_nw", -6.0, -12.0, 6.0, 1.0, 4.0, "stone"],
	["room_ne", 6.0, -12.0, 18.0, 1.0, 4.0, "stone"],
	["room_sw", -6.0, 1.0, 6.0, 14.0, 4.0, "stone"],
	["room_se", 6.0, 1.0, 18.0, 14.0, 4.0, "stone"],
	["crev_a", -3.0, 14.0, -1.5, 16.0, 0.5, "stone"],
	["crev_b", 13.0, 14.0, 14.5, 16.0, 0.5, "stone"],
]

const MARKERS_SIMPLE := {
	"player_spawn": [["spawn_1", 5.0, -22.0], ["spawn_2", 7.0, -22.0]],
	"deposit_area": [["deposit", 6.0, -22.0]],
	"feeding_spot": [["feed_1", -3.0, -4.0], ["feed_2", 12.0, -4.0], ["feed_3", 5.0, 9.0]],
	"flee_node": [["flee_1", -4.0, -9.0], ["flee_2", 16.0, -9.0], ["flee_3", -4.0, 12.0],
		["flee_4", 16.0, 12.0], ["flee_5", 6.0, 6.0], ["flee_6", 6.0, -8.0]],
	"hide_crevice": [["hide_1", -2.25, 15.4], ["hide_2", 13.75, 15.4]],
	"test_exit": [["test_exit", 16.0, 12.0]],
	"ambient_drip": [["drip", 6.0, -14.0]],
}

## [tremor node, x0, z0, x1, z1, ceiling height, material]
const ZONES := [
	["start_chamber", 2.0, -26.0, 10.0, -18.0, 3.0, "stone"],
	["start_tunnel", 5.25, -18.0, 6.75, -12.0, 0.5, "stone"],
	["junction", 3.0, -12.0, 9.0, -6.0, 3.5, "stone"],
	# Route A: stone gallery, split by the stream
	["g1", 9.0, -11.0, 15.0, -7.0, 4.0, "stone"],
	["g2", 11.0, -7.0, 15.0, -3.5, 4.0, "stone"],
	["stream", 11.0, -3.5, 15.0, -0.5, 4.0, "water"],
	["g3", 11.0, -0.5, 15.0, 2.5, 4.0, "stone"],
	["g4", 9.0, 2.5, 15.0, 6.5, 4.0, "stone"],
	["g5", 4.0, 2.5, 9.0, 6.5, 4.0, "stone"],
	# Predator den (gallery only)
	["den_door", 15.0, 0.0, 19.0, 3.0, 3.5, "stone"],
	["den_a", 19.0, -3.0, 25.0, 9.0, 6.0, "stone"],
	["den_b", 25.0, -3.0, 31.0, 9.0, 6.0, "stone"],
	# Route B: soil tunnels with an 8 m crawlspace
	["soil1", -4.0, -10.25, 3.0, -7.75, 2.2, "soil"],
	["soil2", -15.25, -10.25, -4.0, -7.75, 2.2, "soil"],
	["soil_crawl", -14.75, -7.75, -13.25, 0.25, 0.5, "soil"],
	["soil3", -15.25, 0.25, -12.75, 6.0, 2.2, "soil"],
	["soil4", -12.75, 3.25, -8.0, 5.75, 2.2, "soil"],
	# Feeding grotto 12 x 15 (packed earth) with two crawl-only hide crevices
	["gr_nw", -8.0, -3.0, -2.0, 4.5, 4.0, "earth"],
	["gr_ne", -2.0, -3.0, 4.0, 4.5, 4.0, "earth"],
	["gr_sw", -8.0, 4.5, -2.0, 12.0, 4.0, "earth"],
	["gr_se", -2.0, 4.5, 4.0, 12.0, 4.0, "earth"],
	["crev_a", -6.5, 12.0, -5.0, 14.0, 0.5, "earth"],
	["crev_b", 1.0, 12.0, 2.5, 14.0, 0.5, "earth"],
]

## group -> [[name, x, z], ...]
const MARKERS := {
	"player_spawn": [["spawn_1", 5.0, -22.0], ["spawn_2", 7.0, -22.0]],
	"deposit_area": [["deposit", 6.0, -22.0]],
	"feeding_spot": [["feed_1", -5.0, 1.0], ["feed_2", 1.5, 0.0], ["feed_3", -2.0, 8.0]],
	"flee_node": [["flee_1", -6.5, -1.5], ["flee_2", 2.5, -1.5], ["flee_3", -6.5, 10.5],
		["flee_4", 2.5, 10.5], ["flee_5", -2.0, 4.5], ["flee_6", -2.0, -2.0]],
	"hide_crevice": [["hide_1", -5.75, 12.4], ["hide_2", 1.75, 12.4]],
	"predator_waypoint": [["pw_1", 25.0, 3.0], ["pw_2", 29.0, 7.0], ["pw_3", 21.0, -1.0],
		["pw_4", 17.0, 1.5], ["pw_5", 13.0, 4.5], ["pw_6", 8.0, 4.5], ["pw_7", 3.5, 4.5],
		["pw_8", 13.0, -5.0]],
	## Test-only marked exit (clarification C3): grotto west entrance, debug builds only.
	"test_exit": [["test_exit", -10.0, 4.5]],
	"ambient_drip": [["drip", 6.0, -9.0]],
	"ambient_stream": [["stream_sound", 13.0, -2.0]],
}

var tremor_nodes: Dictionary = {}
var tremor_edges: Array = []

var _ceil := PackedFloat32Array()
var _node := PackedInt32Array()
var _node_names: Array = []
var _node_mat: Dictionary = {}
var _astar: AStarGrid2D
var _astar_big: AStarGrid2D
var _big_region := PackedInt32Array()  # connected-region label per cell for large creatures (-1 = closed)
var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _material := StandardMaterial3D.new()

func _ready() -> void:
	add_to_group("cave")
	_paint()
	_build_tremor_data()
	_build_mesh()
	_build_astar()
	_build_markers()
	_build_fungus()
	Propagation.cave = self

# ---- grid ---------------------------------------------------------------

func _paint() -> void:
	_ceil.resize(GW * GH)
	_ceil.fill(0.0)
	_node.resize(GW * GH)
	_node.fill(-1)
	for z in (ZONES_SIMPLE if SIMPLE_MAP else ZONES):
		var mat: String = z[6]
		var idx := -2
		if mat != "water":
			idx = _node_names.find(z[0])
			if idx < 0:
				_node_names.append(z[0])
				_node_mat[z[0]] = mat
				idx = _node_names.size() - 1
		for j in GH:
			var cz := Z0 + (j + 0.5) * CELL
			if cz <= z[2] or cz >= z[4]:
				continue
			for i in GW:
				var cx := X0 + (i + 0.5) * CELL
				if cx <= z[1] or cx >= z[3]:
					continue
				_ceil[j * GW + i] = z[5]
				_node[j * GW + i] = idx

func is_open(i: int, j: int) -> bool:
	return i >= 0 and j >= 0 and i < GW and j < GH and _ceil[j * GW + i] > 0.0

func ceiling_at(i: int, j: int) -> float:
	if i < 0 or j < 0 or i >= GW or j >= GH:
		return 0.0
	return _ceil[j * GW + i]

func world_to_cell(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x - X0) / CELL), floori((p.z - Z0) / CELL))

func cell_center(c: Vector2i) -> Vector3:
	return Vector3(X0 + (c.x + 0.5) * CELL, 0.0, Z0 + (c.y + 0.5) * CELL)

func tremor_node_at(p: Vector3) -> String:
	var c := world_to_cell(p)
	if not is_open(c.x, c.y):
		return ""
	var idx := _node[c.y * GW + c.x]
	if idx < 0:
		return ""
	return _node_names[idx]

# ---- tremor graph data ----------------------------------------------------

func _build_tremor_data() -> void:
	var T := Tuning.get_default() as Tuning
	var sums: Dictionary = {}
	var counts: Dictionary = {}
	var edge_set: Dictionary = {}
	for j in GH:
		for i in GW:
			var n := _node[j * GW + i]
			if n < 0 or _ceil[j * GW + i] <= 0.0:
				continue
			var nm: String = _node_names[n]
			var c := cell_center(Vector2i(i, j))
			sums[nm] = sums.get(nm, Vector3.ZERO) + c
			counts[nm] = counts.get(nm, 0) + 1
			for d in [Vector2i(1, 0), Vector2i(0, 1)]:
				var ni: int = i + d.x
				var nj: int = j + d.y
				if ni >= GW or nj >= GH or _ceil[nj * GW + ni] <= 0.0:
					continue
				var m := _node[nj * GW + ni]
				if m < 0 or m == n:
					continue
				var a: String = nm
				var b: String = _node_names[m]
				if a > b:
					var tmp := a
					a = b
					b = tmp
				edge_set["%s|%s" % [a, b]] = [a, b]
	for nm in sums:
		var mat: String = _node_mat[nm]
		var mult := T.mult_stone
		if mat == "earth":
			mult = T.mult_earth
		elif mat == "soil":
			mult = T.mult_soil
		tremor_nodes[nm] = {"pos": sums[nm] / float(counts[nm]), "mult": mult, "material": mat}
	tremor_edges = edge_set.values()

# ---- mesh + collision -------------------------------------------------------

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	# Godot front faces are clockwise: make (b-a)x(c-a) point against the normal.
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = d
		d = t
	for p in [a, b, c, a, c, d]:
		_verts.append(p)
		_normals.append(n)

func _build_mesh() -> void:
	for j in GH:
		for i in GW:
			var h := _ceil[j * GW + i]
			if h <= 0.0:
				continue
			var x0 := X0 + i * CELL
			var x1 := x0 + CELL
			var z0 := Z0 + j * CELL
			var z1 := z0 + CELL
			_quad(Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1), Vector3.UP)
			_quad(Vector3(x0, h, z0), Vector3(x1, h, z0), Vector3(x1, h, z1), Vector3(x0, h, z1), Vector3.DOWN)
			_edge_face(i, j, 1, 0, h, x0, x1, z0, z1)
			_edge_face(i, j, -1, 0, h, x0, x1, z0, z1)
			_edge_face(i, j, 0, 1, h, x0, x1, z0, z1)
			_edge_face(i, j, 0, -1, h, x0, x1, z0, z1)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_material.albedo_color = Color(0.12, 0.12, 0.12)
	_material.roughness = 1.0
	mesh.surface_set_material(0, _material)
	var mi := MeshInstance3D.new()
	mi.name = "CaveMesh"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "CaveBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(_verts)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)

func _edge_face(i: int, j: int, dx: int, dz: int, h: float, x0: float, x1: float, z0: float, z1: float) -> void:
	var hn := ceiling_at(i + dx, j + dz)
	if hn >= h:
		return
	var lo := hn  # 0 for solid neighbours (a wall), the lower ceiling for a lintel
	if dx != 0:
		var x := x1 if dx > 0 else x0
		_quad(Vector3(x, lo, z0), Vector3(x, lo, z1), Vector3(x, h, z1), Vector3(x, h, z0), Vector3(-dx, 0, 0))
	else:
		var z := z1 if dz > 0 else z0
		_quad(Vector3(x0, lo, z), Vector3(x1, lo, z), Vector3(x1, h, z), Vector3(x0, h, z), Vector3(0, 0, -dz))

## Developer full-bright (debug builds only; see DebugOverlay).
func set_fullbright(on: bool) -> void:
	_material.albedo_color = Color(0.6, 0.6, 0.6) if on else Color(0.12, 0.12, 0.12)

# ---- air path (occluded sound) -----------------------------------------------

func _build_astar() -> void:
	_astar = AStarGrid2D.new()
	_astar.region = Rect2i(0, 0, GW, GH)
	_astar.cell_size = Vector2(CELL, CELL)
	_astar.offset = Vector2(X0 + CELL * 0.5, Z0 + CELL * 0.5)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()
	for j in GH:
		for i in GW:
			if _ceil[j * GW + i] <= 0.0:
				_astar.set_point_solid(Vector2i(i, j), true)
	# Large creatures (the predator) cannot enter crawlspaces: a second grid where every
	# cell lower than BIG_MIN_CEILING is solid.
	_astar_big = AStarGrid2D.new()
	_astar_big.region = Rect2i(0, 0, GW, GH)
	_astar_big.cell_size = Vector2(CELL, CELL)
	_astar_big.offset = Vector2(X0 + CELL * 0.5, Z0 + CELL * 0.5)
	_astar_big.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar_big.update()
	for j in GH:
		for i in GW:
			if _ceil[j * GW + i] < BIG_MIN_CEILING:
				_astar_big.set_point_solid(Vector2i(i, j), true)
	_label_big_regions()

## Flood-fills the large-creature grid so a route to an unreachable place can end at the
## nearest reachable cell of the same region instead of failing.
func _label_big_regions() -> void:
	_big_region.resize(GW * GH)
	_big_region.fill(-1)
	var next_label := 0
	for j in GH:
		for i in GW:
			if _big_region[j * GW + i] != -1 or not is_open_big(i, j):
				continue
			var stack: Array[Vector2i] = [Vector2i(i, j)]
			_big_region[j * GW + i] = next_label
			while not stack.is_empty():
				var c: Vector2i = stack.pop_back()
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n: Vector2i = c + d
					if is_open_big(n.x, n.y) and _big_region[n.y * GW + n.x] == -1:
						_big_region[n.y * GW + n.x] = next_label
						stack.append(n)
			next_label += 1

func in_start_chamber(p: Vector3) -> bool:
	return START_RECT.has_point(Vector2(p.x, p.z))

func is_open_big(i: int, j: int) -> bool:
	return i >= 0 and j >= 0 and i < GW and j < GH and _ceil[j * GW + i] >= BIG_MIN_CEILING

## Nearest cell (by distance) that is open for the given size, searching up to max_r cells.
func nearest_open_cell(c: Vector2i, big: bool, max_r: int, region: int = -1) -> Vector2i:
	for r in range(0, max_r + 1):
		var best := Vector2i(-1, -1)
		var best_d := INF
		for dj in range(-r, r + 1):
			for di in range(-r, r + 1):
				if maxi(absi(di), absi(dj)) != r:
					continue
				var ok := is_open_big(c.x + di, c.y + dj) if big else is_open(c.x + di, c.y + dj)
				if ok and region >= 0 and _big_region[(c.y + dj) * GW + c.x + di] != region:
					ok = false
				if ok and float(di * di + dj * dj) < best_d:
					best_d = float(di * di + dj * dj)
					best = Vector2i(c.x + di, c.y + dj)
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)

## Walkable route as world-space cell centres. big = a creature too tall for crawlspaces.
## If the goal is not reachable for that size, the route ends at the nearest reachable
## point to it (empty if there is none).
func path_points(a: Vector3, b: Vector3, big: bool = false) -> Array:
	var ca := nearest_open_cell(world_to_cell(a), big, 6)
	if ca.x < 0:
		return []
	var region := _big_region[ca.y * GW + ca.x] if big else -1
	var cb := nearest_open_cell(world_to_cell(b), big, 48, region)
	if ca.x < 0 or cb.x < 0:
		return []
	var grid: AStarGrid2D = _astar_big if big else _astar
	var out: Array = []
	for p in grid.get_id_path(ca, cb):
		out.append(cell_center(p))
	return out

func _nearest_open(c: Vector2i) -> Vector2i:
	if is_open(c.x, c.y):
		return c
	for r in range(1, 5):
		for dj in range(-r, r + 1):
			for di in range(-r, r + 1):
				if is_open(c.x + di, c.y + dj):
					return Vector2i(c.x + di, c.y + dj)
	return Vector2i(-1, -1)

## Shortest walkable route between two points for sound ({length, first waypoint}).
## "first" is the farthest route point the listener can still see: the opening
## the sound comes through.
func air_path(a: Vector3, b: Vector3) -> Dictionary:
	var ca := _nearest_open(world_to_cell(a))
	var cb := _nearest_open(world_to_cell(b))
	if ca.x < 0 or cb.x < 0:
		return {"length": INF, "first": b}
	var pts := _astar.get_id_path(ca, cb)
	if pts.size() < 2:
		return {"length": a.distance_to(b), "first": b}
	var world_pts: Array = []
	for p in pts:
		world_pts.append(cell_center(p))
	var length := 0.0
	for k in range(1, world_pts.size()):
		length += (world_pts[k - 1] as Vector3).distance_to(world_pts[k])
	var best := 1
	for k in range(1, world_pts.size()):
		var p3: Vector3 = world_pts[k]
		p3.y = a.y
		if Propagation.has_los(a, p3):
			best = k
		else:
			break
	var first: Vector3 = world_pts[best]
	first.y = a.y
	if best == world_pts.size() - 1:
		first = b
	return {"length": length, "first": first}

# ---- markers + landmarks ---------------------------------------------------

func _build_markers() -> void:
	var markers: Dictionary = MARKERS_SIMPLE if SIMPLE_MAP else MARKERS
	for group in markers:
		for m in markers[group]:
			var mk := Marker3D.new()
			mk.name = m[0]
			mk.position = Vector3(m[1], 0.0, m[2])
			add_child(mk)
			mk.add_to_group(group)

func marker_positions(group: String) -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group(group):
		out.append((n as Node3D).global_position)
	return out

## Bioluminescent fungus: the one real light, with no reach beyond 1 m (Spec F).
func _build_fungus() -> void:
	var glow := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.12
	sphere.height = 0.24
	glow.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.1, 0.6, 0.5)
	mat.emission_enabled = true
	mat.emission = Color(0.1, 0.9, 0.7)
	mat.emission_energy_multiplier = 1.5
	glow.material_override = mat
	glow.position = Vector3(3.0, 0.15, -24.5)
	add_child(glow)
	var light := OmniLight3D.new()
	light.omni_range = 1.0
	light.light_energy = 0.8
	light.light_color = Color(0.2, 0.9, 0.7)
	light.shadow_enabled = false
	light.position = glow.position
	add_child(light)
