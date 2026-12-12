class_name TerrainNav
extends Node
## Layer 2: navigation over the editable terrain. Built from the volume DATA (not from meshes or
## the handcrafted cave grid) and kept current by subscribing to `TerrainWorld.terrain_changed`:
## only the samples around an excavation are re-evaluated.
##
## A node is a standing spot: an empty sample with solid ground right below it and enough empty
## head room above it for the creature class. Two classes, like the cave grid:
##   small: 1 empty sample of clearance (0.5 m), can use crawlspaces
##   big:   3 empty samples (1.5 m), the predator; it cannot enter crawlspaces
## Moves go to the 8 lateral neighbours and may step one sample (0.5 m) up or down.
## `path_points(a, b, big)` has the same shape as Cave.path_points, so a brain can use either.
## Authority: only the host needs this (AI is host authoritative); every peer could build it
## because the volume is identical on all peers.

const Tuning = preload("res://resources/tuning.gd")
const CLEAR_SMALL := 1
const CLEAR_BIG := 3           # coarse prefilter (whole samples); the exact test is _predator_fits against Tuning body size
const SLAB := 3                # z samples per time-sliced refresh job (budgeted mode)
const NEIGH := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

signal nav_updated(aabb: AABB)

var volume: TerrainVolume
var world: TerrainWorld
var last_update_ms: float = 0.0
var last_update_nodes: int = 0
var _grids: Array[AStar3D] = [AStar3D.new(), AStar3D.new()]   # 0 small, 1 big
var water: Array = []          # [{c: Vector2 (volume x, z), r: waterline radius, y: surface in volume y}]: nodes in a pool cost more

func setup(w: TerrainWorld) -> void:
	world = w
	volume = w.volume
	_refresh(Vector3i.ZERO, Vector3i(volume.nx, volume.ny, volume.nz))
	world.terrain_changed.connect(_on_changed)

func _on_changed(box: AABB) -> void:
	var m := CLEAR_BIG + 2        # clearance and floor checks reach this far from a changed sample
	var lo := Vector3i((box.position / volume.voxel).floor()) - Vector3i(m, m, m)
	var hi := Vector3i(((box.position + box.size) / volume.voxel).ceil()) + Vector3i(m, m, m)
	lo = lo.max(Vector3i.ZERO)
	hi = hi.min(Vector3i(volume.nx, volume.ny, volume.nz))
	if world.budgeted:
		# Time-sliced: the AStar graph is not thread-safe, so the region is refreshed in z slabs, a few
		# per frame. Each slab reconnects its own nodes to both neighbours, so the slabs agree once all ran.
		var total := [0.0]
		var z := lo.z
		while z <= hi.z:
			var z2 := mini(z + SLAB - 1, hi.z)
			var a := Vector3i(lo.x, lo.y, z)
			var b := Vector3i(hi.x, hi.y, z2)
			world.enqueue(func() -> void:
				_refresh(a, b)
				total[0] += last_update_ms)
			z = z2 + 1
		world.enqueue(func() -> void:
			last_update_ms = total[0]
			nav_updated.emit(box))
		return
	var t0 := Time.get_ticks_usec()
	_refresh(lo, hi)
	last_update_ms = (Time.get_ticks_usec() - t0) / 1000.0
	nav_updated.emit(box)

## Path-finding cost multiplier of a standing spot: pools are crossable (creatures wade) but they walk round when they can.
func _weight_at(x: int, y: int, z: int) -> float:
	if water.is_empty():
		return 1.0
	var T := Tuning.get_default() as Tuning
	for w in water:
		var c: Vector2 = w["c"]
		if Vector2(x * volume.voxel - c.x, z * volume.voxel - c.y).length() < float(w["r"]) and y * volume.voxel < float(w["y"]) + 0.3:
			return T.pool_nav_weight
	return 1.0

func _clear(x: int, y: int, z: int, h: int) -> bool:
	for k in h:
		if volume.get_d(x, y + k, z) >= 0.0:
			return false
	return true

func _walkable(x: int, y: int, z: int, h: int) -> bool:
	if not (y >= 1 and _clear(x, y, z, h) and volume.get_d(x, y - 1, z) >= 0.0):
		return false
	return h < CLEAR_BIG or _predator_fits(x, y, z)

## Distance (m) from empty sample (x,y,z) along dir (one of the 6 axes) to the terrain surface, found
## by interpolating the density between the last empty and the first solid sample (the same linear
## zero crossing the mesher uses). Capped at `steps` samples.
func _surface_dist(x: int, y: int, z: int, dx: int, dy: int, dz: int, steps: int) -> float:
	var prev := volume.get_d(x, y, z)
	for k in range(1, steps + 1):
		var d := volume.get_d(x + dx * k, y + dy * k, z + dz * k)
		if d >= 0.0:
			return ((k - 1) + clampf(-prev / (d - prev), 0.0, 1.0)) * volume.voxel
		prev = d
	return steps * volume.voxel

## The predator's body (Tuning.predator_body_height x predator_body_width) against the REAL surface, not
## just whole samples: floor-to-ceiling distance at the node, and the open span across it at torso
## height in both horizontal directions. A tall narrow slit fails on width, a low wide crawl on height.
func _predator_fits(x: int, y: int, z: int) -> bool:
	var T := Tuning.get_default() as Tuning
	var floor_gap := (1.0 - clampf(volume.get_d(x, y - 1, z) / (volume.get_d(x, y - 1, z) - volume.get_d(x, y, z)), 0.0, 1.0)) * volume.voxel
	var room := floor_gap + _surface_dist(x, y, z, 0, 1, 0, 6)
	if room < T.predator_body_height:
		return false
	var ty := y + 1
	if volume.get_d(x, ty, z) >= 0.0:
		return false
	var span_x := _surface_dist(x, ty, z, 1, 0, 0, 2) + _surface_dist(x, ty, z, -1, 0, 0, 2)
	var span_z := _surface_dist(x, ty, z, 0, 0, 1, 2) + _surface_dist(x, ty, z, 0, 0, -1, 2)
	return span_x >= T.predator_body_width and span_z >= T.predator_body_width

func _edge_ok(x: int, y: int, z: int, nx_: int, ny_: int, nz_: int, h: int) -> bool:
	var dy := ny_ - y
	if dy == 1 and not _clear(x, y, z, h + 1):
		return false
	if dy == -1 and not _clear(nx_, ny_, nz_, h + 1):
		return false
	var dx := nx_ - x
	var dz := nz_ - z
	if dx != 0 and dz != 0:       # a diagonal may not cut a corner
		var yy: int = maxi(y, ny_)
		if not (_clear(x + dx, yy, z, h) and _clear(x, yy, z + dz, h)):
			return false
	return true

func _refresh(lo: Vector3i, hi: Vector3i) -> void:
	var t0 := Time.get_ticks_usec()
	var added: Array[Vector3i] = []
	for g in 2:
		var h := CLEAR_BIG if g == 1 else CLEAR_SMALL
		var grid := _grids[g]
		for z in range(lo.z, hi.z + 1):
			for y in range(lo.y, hi.y + 1):
				for x in range(lo.x, hi.x + 1):
					var id := volume.idx(x, y, z)
					var has := grid.has_point(id)
					var want := _walkable(x, y, z, h)
					if has and not want:
						grid.remove_point(id)
					elif want and not has:
						grid.add_point(id, Vector3(x, y, z) * volume.voxel, _weight_at(x, y, z))
		# (re)connect every node in the region to its neighbours (also outside the region)
		for z in range(lo.z, hi.z + 1):
			for y in range(lo.y, hi.y + 1):
				for x in range(lo.x, hi.x + 1):
					var id := volume.idx(x, y, z)
					if not grid.has_point(id):
						continue
					for d in NEIGH:
						for dy in [-1, 0, 1]:
							var nx_: int = x + d.x
							var ny_: int = y + dy
							var nz_: int = z + d.y
							if not volume.in_range(nx_, ny_, nz_):
								continue
							var nid := volume.idx(nx_, ny_, nz_)
							if not grid.has_point(nid):
								continue
							var ok := _edge_ok(x, y, z, nx_, ny_, nz_, h) and _edge_ok(nx_, ny_, nz_, x, y, z, h)
							var linked := grid.are_points_connected(id, nid)
							if ok and not linked:
								grid.connect_points(id, nid, true)
							elif not ok and linked:
								grid.disconnect_points(id, nid, true)
	last_update_nodes = _grids[0].get_point_count() + _grids[1].get_point_count()
	last_update_ms = (Time.get_ticks_usec() - t0) / 1000.0

## The walkable graph for small creatures (read-only use: the tremor model rides on it).
func small_grid() -> AStar3D:
	return _grids[0]

func node_count(big: bool = false) -> int:
	return _grids[1 if big else 0].get_point_count()

func _nearest_node(grid: AStar3D, p: Vector3, max_cells: int = 8) -> int:
	return nearest_point(grid, volume, p, max_cells)

## Nearest graph point to p, searching outward in cube shells (most queries hit within a cell or two,
## so this costs tens of lookups, not the thousands of a full cube scan).
static func nearest_point(grid: AStar3D, vol: TerrainVolume, p: Vector3, max_cells: int) -> int:
	var c := Vector3i((p / vol.voxel).round())
	for r in range(0, max_cells + 1):
		var best := -1
		var best_d := INF
		for dz in range(-r, r + 1):
			for dy in range(-r, r + 1):
				var edge_yz := absi(dz) == r or absi(dy) == r
				var step := 1 if edge_yz else maxi(2 * r, 1)
				var dx := -r
				while dx <= r:
					var q := c + Vector3i(dx, dy, dz)
					if vol.in_range(q.x, q.y, q.z):
						var id := vol.idx(q.x, q.y, q.z)
						if grid.has_point(id):
							var d := float(dx * dx + dy * dy + dz * dz)
							if d < best_d:
								best_d = d
								best = id
					dx += step
		if best >= 0:
			return best
	return -1

## Route as world-space points. If the goal cannot be reached for that size, the route ends at
## the nearest reachable point to it (empty if the start has no ground). Same contract as
## Cave.path_points.
func path_points(a: Vector3, b: Vector3, big: bool = false) -> Array:
	var grid := _grids[1 if big else 0]
	var ia := _nearest_node(grid, a, 6)
	var ib := _nearest_node(grid, b, 16)
	if ia < 0 or ib < 0:
		return []
	var ids := grid.get_id_path(ia, ib)
	if ids.is_empty():
		ids = grid.get_id_path(ia, _closest_reachable(grid, ia, grid.get_point_position(ib)))
	var out: Array = []
	for id in ids:
		out.append(grid.get_point_position(id))
	return out

## Flood fill from `start` and return the reachable node nearest to `goal`.
func _closest_reachable(grid: AStar3D, start: int, goal: Vector3) -> int:
	var seen := {start: true}
	var stack := [start]
	var best := start
	var best_d: float = grid.get_point_position(start).distance_squared_to(goal)
	while not stack.is_empty():
		var id: int = stack.pop_back()
		for n in grid.get_point_connections(id):
			if not seen.has(n):
				seen[n] = true
				stack.append(n)
				var d := grid.get_point_position(n).distance_squared_to(goal)
				if d < best_d:
					best_d = d
					best = n
	return best

func reachable(a: Vector3, b: Vector3, big: bool = false) -> bool:
	var grid := _grids[1 if big else 0]
	var ia := _nearest_node(grid, a, 6)
	var ib := _nearest_node(grid, b, 6)
	return ia >= 0 and ib >= 0 and not grid.get_id_path(ia, ib).is_empty()

## Length in metres of a path_points route.
static func route_length(pts: Array) -> float:
	var l := 0.0
	for i in range(1, pts.size()):
		l += (pts[i - 1] as Vector3).distance_to(pts[i])
	return l
