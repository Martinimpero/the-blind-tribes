class_name TerrainAcoustics
extends Node
## Layer 2: sound (air) and tremor (ground) propagation over the editable terrain.
## Same formula and result as `Propagation.evaluate` (s = clamp(1 - d_eff / (R * k), 0, 1)), but the
## distances come from the volume data, so a dug tunnel changes what listeners hear and feel:
##   AIR     line of sight = a ray marched through the density field. If blocked, the sound takes the
##           shortest route through open space (A* over empty samples, string-pulled so the length
##           is the real detour) x occluded_path_mult, and its direction is the opening it comes through.
##   GROUND  tremor travels along ground that physically connects: the walkable graph of TerrainNav,
##           each step weighted by the material under the feet (stone 1.0 ... soil 2.5, the cave's
##           multipliers). A gap in the ground is INF, like the cave graph's "across water or a gap".
## Subscribes to `terrain_changed`: caches are dropped and the ground graph is re-synced around the dig.

const Tuning = preload("res://resources/tuning.gd")

class TremorGrid extends AStar3D:
	var mult := {}            # point id -> distance multiplier of the ground under it
	func _compute_cost(a: int, b: int) -> float:
		return get_point_position(a).distance_to(get_point_position(b)) * (mult[a] + mult[b]) * 0.5
	func _estimate_cost(a: int, b: int) -> float:
		return get_point_position(a).distance_to(get_point_position(b)) * 1.0   # never above the cheapest ground

var T := Tuning.get_default() as Tuning
var world: TerrainWorld
var volume: TerrainVolume
var nav: TerrainNav
var tremor := TremorGrid.new()
var last_air_ms: float = 0.0
var _cache := {}

func setup(w: TerrainWorld, n: TerrainNav) -> void:
	world = w
	volume = w.volume
	nav = n
	_sync(Vector3i.ZERO, Vector3i(volume.nx, volume.ny, volume.nz))
	nav.nav_updated.connect(_on_nav_updated)

func _on_nav_updated(box: AABB) -> void:
	_cache.clear()
	var m := TerrainNav.CLEAR_BIG + 3
	var lo := Vector3i((box.position / volume.voxel).floor()) - Vector3i(m, m, m)
	var hi := Vector3i(((box.position + box.size) / volume.voxel).ceil()) + Vector3i(m, m, m)
	_sync(lo.max(Vector3i.ZERO), hi.min(Vector3i(volume.nx, volume.ny, volume.nz)))

func ground_mult(x: int, y: int, z: int) -> float:
	match volume.material[volume.idx(x, maxi(y - 1, 0), z)]:
		TerrainVolume.Mat.EARTH:
			return T.mult_earth
		TerrainVolume.Mat.SEDIMENT:
			return T.mult_soil
		TerrainVolume.Mat.SOFT_ROCK:
			return (T.mult_stone + T.mult_earth) * 0.5
	return T.mult_stone

## Mirrors the walkable graph (points, connections) into the tremor grid for a region.
func _sync(lo: Vector3i, hi: Vector3i) -> void:
	var src := nav.small_grid()
	for z in range(lo.z, hi.z + 1):
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var id := volume.idx(x, y, z)
				var has := tremor.has_point(id)
				var want := src.has_point(id)
				if has and not want:
					tremor.remove_point(id)
					tremor.mult.erase(id)
				elif want:
					if not has:
						tremor.add_point(id, src.get_point_position(id))
					tremor.mult[id] = ground_mult(x, y, z)
	for z in range(lo.z, hi.z + 1):
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var id := volume.idx(x, y, z)
				if not tremor.has_point(id):
					continue
				var want := src.get_point_connections(id)
				for n in tremor.get_point_connections(id):
					if not want.has(n):
						tremor.disconnect_points(id, n, true)
				for n in want:
					if tremor.has_point(n) and not tremor.are_points_connected(id, n):
						tremor.connect_points(id, n, true)

# ---- air -------------------------------------------------------------------------------------

## True if nothing solid lies on the straight line (data ray march, half-voxel steps).
func has_los(a: Vector3, b: Vector3) -> bool:
	var d := a.distance_to(b)
	var n := maxi(ceili(d / (volume.voxel * 0.5)), 1)
	for i in range(1, n):
		if volume.sample(a.lerp(b, float(i) / n)) >= 0.0:
			return false
	return true

func _empty_cell_near(p: Vector3) -> Vector3i:
	var c := Vector3i((p / volume.voxel).round())
	for r in 3:
		for dz in range(-r, r + 1):
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					var q := c + Vector3i(dx, dy, dz)
					if volume.get_d(q.x, q.y, q.z) < 0.0 and volume.in_range(q.x, q.y, q.z):
						return q
	return Vector3i(-1, -1, -1)

## Shortest open-air route as {length, first}: length in metres (INF if none within max_len),
## first = the farthest route point the listener can see, i.e. the opening the sound comes from.
func air_path(a: Vector3, b: Vector3, max_len: float = 60.0) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var key := "%s|%s" % [Vector3i((a / volume.voxel).round()), Vector3i((b / volume.voxel).round())]
	if _cache.has(key):
		return _cache[key]
	var res := {"length": INF, "first": b}
	var sa := _empty_cell_near(a)
	var sb := _empty_cell_near(b)
	if sa.x >= 0 and sb.x >= 0:
		if has_los(a, b):
			res = {"length": a.distance_to(b), "first": b}
		else:
			var pts := _astar(sa, sb, max_len)
			if pts.size() > 1:
				res = _smooth(a, b, pts)
	_cache[key] = res
	last_air_ms = (Time.get_ticks_usec() - t0) / 1000.0
	return res

func _astar(sa: Vector3i, sb: Vector3i, max_len: float) -> Array:
	var v := volume.voxel
	var goal := Vector3(sb) * v
	var g := {sa: 0.0}
	var came := {}
	var heap: Array = [[goal.distance_to(Vector3(sa) * v), sa]]
	var closed := {}
	var expanded := 0
	while not heap.is_empty() and expanded < 60000:
		var cur: Vector3i = _pop(heap)
		if closed.has(cur):
			continue
		closed[cur] = true
		expanded += 1
		if cur == sb:
			var out: Array = [Vector3(cur) * v]
			while came.has(cur):
				cur = came[cur]
				out.append(Vector3(cur) * v)
			out.reverse()
			return out
		for dz in range(-1, 2):
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if dx == 0 and dy == 0 and dz == 0:
						continue
					var n := cur + Vector3i(dx, dy, dz)
					if closed.has(n) or not volume.in_range(n.x, n.y, n.z) or volume.get_d(n.x, n.y, n.z) >= 0.0:
						continue
					# no corner cutting through solid samples
					if dx != 0 and dy != 0 and volume.get_d(cur.x + dx, cur.y, cur.z) >= 0.0 and volume.get_d(cur.x, cur.y + dy, cur.z) >= 0.0:
						continue
					if dx != 0 and dz != 0 and volume.get_d(cur.x + dx, cur.y, cur.z) >= 0.0 and volume.get_d(cur.x, cur.y, cur.z + dz) >= 0.0:
						continue
					if dy != 0 and dz != 0 and volume.get_d(cur.x, cur.y + dy, cur.z) >= 0.0 and volume.get_d(cur.x, cur.y, cur.z + dz) >= 0.0:
						continue
					var ng: float = g[cur] + Vector3(dx, dy, dz).length() * v
					var hh := goal.distance_to(Vector3(n) * v)
					if ng + hh > max_len:
						continue
					if not g.has(n) or ng < g[n]:
						g[n] = ng
						came[n] = cur
						_push(heap, [ng + hh, n])
	return []

func _push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if heap[p][0] <= heap[i][0]:
			break
		var t = heap[p]
		heap[p] = heap[i]
		heap[i] = t
		i = p

func _pop(heap: Array) -> Variant:
	var top = heap[0]
	var last = heap.pop_back()
	if not heap.is_empty():
		heap[0] = last
		var i := 0
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var m := i
			if l < heap.size() and heap[l][0] < heap[m][0]:
				m = l
			if r < heap.size() and heap[r][0] < heap[m][0]:
				m = r
			if m == i:
				break
			var t = heap[m]
			heap[m] = heap[i]
			heap[i] = t
			i = m
	return top[1]

## String-pulls the grid route: from each point jump to the farthest later point still in line of sight.
func _smooth(a: Vector3, b: Vector3, pts: Array) -> Dictionary:
	pts[0] = a
	pts[pts.size() - 1] = b
	var out: Array = [a]
	var i := 0
	while i < pts.size() - 1:
		var j := pts.size() - 1
		while j > i + 1 and not has_los(pts[i], pts[j]):
			j -= 1
		out.append(pts[j])
		i = j
	var length := 0.0
	for k in range(1, out.size()):
		length += (out[k - 1] as Vector3).distance_to(out[k])
	var first: Vector3 = out[1]
	first.y = a.y
	if out.size() == 2:
		first = b
	return {"length": length, "first": first}

# ---- ground ----------------------------------------------------------------------------------

func _tremor_node(p: Vector3) -> int:
	var c := Vector3i((p / volume.voxel).round())
	var best := -1
	var best_d := INF
	for dz in range(-6, 7):
		for dy in range(-6, 7):
			for dx in range(-6, 7):
				var q := c + Vector3i(dx, dy, dz)
				if not volume.in_range(q.x, q.y, q.z):
					continue
				var id := volume.idx(q.x, q.y, q.z)
				if tremor.has_point(id):
					var d := float(dx * dx + dy * dy + dz * dz)
					if d < best_d:
						best_d = d
						best = id
	return best

## Effective ground distance, INF when the two spots are not connected by ground.
func ground_d_eff(origin: Vector3, listener: Vector3) -> float:
	var ia := _tremor_node(origin)
	var ib := _tremor_node(listener)
	if ia < 0 or ib < 0:
		return INF
	if ia == ib:
		return Vector2(origin.x - listener.x, origin.z - listener.z).length() * tremor.mult[ia]
	var ids := tremor.get_id_path(ia, ib)
	if ids.is_empty():
		return INF
	var d := 0.0
	for k in range(1, ids.size()):
		d += tremor._compute_cost(ids[k - 1], ids[k])
	return d

# ---- the same result shape as Propagation.evaluate -------------------------------------------

func evaluate(ev, ear: Vector3, feet: Vector3, k_air: float, k_ground: float) -> Dictionary:
	var out := {"s_air": 0.0, "s_ground": 0.0, "dir_air": Vector3.ZERO, "dir_ground": Vector3.ZERO, "occluded": false}
	if ev.air_radius > 0.0 and k_air > 0.0:
		var reach: float = ev.air_radius * k_air
		var straight := ear.distance_to(ev.origin)
		if straight <= reach:
			var d_eff := straight
			var dir: Vector3 = (ev.origin - ear).normalized()
			if not has_los(ear, ev.origin):
				var path := air_path(ear, ev.origin, reach / T.occluded_path_mult)
				d_eff = float(path["length"]) * T.occluded_path_mult
				dir = ((path["first"] as Vector3) - ear).normalized()
				out["occluded"] = true
			out["s_air"] = clampf(1.0 - d_eff / reach, 0.0, 1.0)
			out["dir_air"] = dir
	if ev.ground_radius > 0.0 and k_ground > 0.0:
		var reach_g: float = ev.ground_radius * k_ground
		var d_g := ground_d_eff(ev.origin, feet)
		if d_g < reach_g:
			var s_g := clampf(1.0 - d_g / reach_g, 0.0, 1.0)
			var flat := Vector3(ev.origin.x - feet.x, 0.0, ev.origin.z - feet.z)
			out["s_ground"] = s_g
			out["dir_ground"] = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
	return out
