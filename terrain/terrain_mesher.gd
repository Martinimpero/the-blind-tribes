class_name TerrainMesher
extends RefCounted
## Layer 2/3 boundary: turns a chunk of TerrainVolume into a mesh.
## Two meshers are kept so they can be compared (see tests/terrain_test.gd):
##   surface_nets: one vertex per surface cell, quads across sign-changing edges (smooth, organic)
##   blocky: one cube face between every solid/empty voxel pair (Minecraft style, for comparison)
## Both read only the volume, so a chunk can be rebuilt from data at any time.

const AXES := [Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, 0, 1)]
const CORNERS := [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(1, 1, 0),
	Vector3i(0, 0, 1), Vector3i(1, 0, 1), Vector3i(0, 1, 1), Vector3i(1, 1, 1)]
const EDGES := [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]

## Returns the triangle vertices (PackedVector3Array, 3 per triangle, Godot clockwise winding
## facing the empty side) for the cells whose minimum sample lies in the chunk.
static func surface_nets(vol: TerrainVolume, chunk: Vector3i, cs: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var cache := {}
	var x0 := chunk.x * cs
	var y0 := chunk.y * cs
	var z0 := chunk.z * cs
	for z in range(z0, mini(z0 + cs, vol.nz + 1)):
		for y in range(y0, mini(y0 + cs, vol.ny + 1)):
			for x in range(x0, mini(x0 + cs, vol.nx + 1)):
				var d0 := vol.get_d(x, y, z)
				for a in 3:
					var ax: Vector3i = AXES[a]
					var d1 := vol.get_d(x + ax.x, y + ax.y, z + ax.z)
					if (d0 < 0.0) == (d1 < 0.0):
						continue
					var u: Vector3i = AXES[(a + 1) % 3]
					var v: Vector3i = AXES[(a + 2) % 3]
					# the 4 cells around this edge need indices >= 1 on the two other axes
					var base := Vector3i(x, y, z)
					var ok := true
					for q in [u, v]:
						var c: int = base.x * q.x + base.y * q.y + base.z * q.z
						var lim: int = [vol.nx, vol.ny, vol.nz][[q.x, q.y, q.z].find(1)] as int
						if c < 1 or c > lim - 1:
							ok = false
					var along: int = base.x * ax.x + base.y * ax.y + base.z * ax.z
					var lim_a: int = [vol.nx, vol.ny, vol.nz][a]
					if not ok or along > lim_a - 1:
						continue
					var p0: Vector3 = _cell_vertex(vol, base - u - v, cache)
					var p1: Vector3 = _cell_vertex(vol, base - v, cache)
					var p2: Vector3 = _cell_vertex(vol, base, cache)
					var p3: Vector3 = _cell_vertex(vol, base - u, cache)
					# (p0,p1,p2) is counter-clockwise seen from +axis; Godot fronts are clockwise.
					# Face the empty side: solid at the start sample means empty at +axis.
					var toward_plus := d0 >= 0.0     # d0 == 0 counts as solid, like the crossing test
					if toward_plus:
						out.append_array([p0, p2, p1, p0, p3, p2])
					else:
						out.append_array([p0, p1, p2, p0, p2, p3])
	return out

## Collision-only smoothing: the surface-nets facets of generated rock are lumpy (normals vary
## 20-55 degrees between neighbours), which makes a sliding body stutter and flickers floor
## contact. Smooths each vertex against its neighbours without shrinking the surface (Taubin). Vertices within one voxel of
## the chunk bounds stay fixed so neighbouring chunks still meet without cracks. The visible
## mesh is not touched; the difference is a few centimetres.
static func relax(tris: PackedVector3Array, lo: Vector3, hi: Vector3, band: float, iters: int, f: float, max_move: float = 0.06) -> PackedVector3Array:
	var ids := {}
	var pos: Array[Vector3] = []
	var idx := PackedInt32Array()
	idx.resize(tris.size())
	for i in tris.size():
		var key := Vector3i((tris[i] * 1000.0).round())
		var id: int = ids.get(key, -1)
		if id < 0:
			id = pos.size()
			ids[key] = id
			pos.append(tris[i])
		idx[i] = id
	var nb: Array = []
	nb.resize(pos.size())
	for i in pos.size():
		nb[i] = []
	for t in range(0, idx.size(), 3):
		for k in 3:
			var a := idx[t + k]
			var b := idx[t + (k + 1) % 3]
			if not (nb[a] as Array).has(b):
				(nb[a] as Array).append(b)
			if not (nb[b] as Array).has(a):
				(nb[b] as Array).append(a)
	var orig: Array[Vector3] = pos.duplicate()
	var fixed := PackedByteArray()
	fixed.resize(pos.size())
	for i in pos.size():
		var p := pos[i]
		if p.x < lo.x + band or p.y < lo.y + band or p.z < lo.z + band 				or p.x > hi.x - band or p.y > hi.y - band or p.z > hi.z - band:
			fixed[i] = 1
	# Taubin smoothing: a shrinking pass (+f) followed by an inflating pass (-1.06 f). Plain Laplacian
	# smoothing pulls a narrow tunnel's walls inward and a 0.7 m crawl tunnel would stop being passable.
	for _it in iters:
		for factor in [f, -f * 1.06]:
			var nxt: Array[Vector3] = pos.duplicate()
			for i in pos.size():
				if fixed[i] == 1 or (nb[i] as Array).is_empty():
					continue
				var m := Vector3.ZERO
				for j in nb[i]:
					m += pos[j]
				m /= float((nb[i] as Array).size())
				nxt[i] = pos[i] + (m - pos[i]) * factor
			pos = nxt
	# Never move a vertex far from where the data put it: tunnels must stay as wide as dug.
	for i in pos.size():
		var d: Vector3 = pos[i] - orig[i]
		if d.length() > max_move:
			pos[i] = orig[i] + d.normalized() * max_move
	var out := PackedVector3Array()
	out.resize(tris.size())
	for i in tris.size():
		out[i] = pos[idx[i]]
	return out

static func _cell_vertex(vol: TerrainVolume, c: Vector3i, cache: Dictionary) -> Vector3:
	if cache.has(c):
		return cache[c]
	var d := []
	for k in 8:
		var o: Vector3i = CORNERS[k]
		d.append(vol.get_d(c.x + o.x, c.y + o.y, c.z + o.z))
	var sum := Vector3.ZERO
	var n := 0
	for e in EDGES:
		var da: float = d[e[0]]
		var db: float = d[e[1]]
		if (da < 0.0) != (db < 0.0):
			var t := da / (da - db)
			var pa := Vector3(CORNERS[e[0]])
			var pb := Vector3(CORNERS[e[1]])
			sum += pa.lerp(pb, t)
			n += 1
	var p := (Vector3(c) + (sum / n if n > 0 else Vector3(0.5, 0.5, 0.5))) * vol.voxel
	cache[c] = p
	return p

static func blocky(vol: TerrainVolume, chunk: Vector3i, cs: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var x0 := chunk.x * cs
	var y0 := chunk.y * cs
	var z0 := chunk.z * cs
	for z in range(z0, mini(z0 + cs, vol.nz)):
		for y in range(y0, mini(y0 + cs, vol.ny)):
			for x in range(x0, mini(x0 + cs, vol.nx)):
				if vol.get_d(x, y, z) < 0.0:
					continue
				for a in 3:
					for s in [-1, 1]:
						var nb: Vector3i = Vector3i(x, y, z) + (AXES[a] as Vector3i) * s
						if vol.get_d(nb.x, nb.y, nb.z) < 0.0:
							out.append_array(_face(Vector3(x, y, z) * vol.voxel, a, s, vol.voxel))
	return out

static func _face(o: Vector3, a: int, s: int, h: float) -> Array:
	var u := Vector3(AXES[(a + 1) % 3]) * h
	var v := Vector3(AXES[(a + 2) % 3]) * h
	var base := o + (Vector3(AXES[a]) * h if s > 0 else Vector3.ZERO)
	var p0 := base
	var p1 := base + u
	var p2 := base + u + v
	var p3 := base + v
	if s > 0:
		return [p0, p2, p1, p0, p3, p2]
	return [p0, p1, p2, p0, p2, p3]
