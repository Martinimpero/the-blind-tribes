class_name TerrainVolume
extends RefCounted
## Layer 1, world DATA. A signed density field sampled on a regular grid plus a material per
## sample. density > 0 is solid rock, density < 0 is empty air; the surface is where it crosses 0.
## Values are signed distances (metres) near the surface, so a shape is carved with
## density = min(density, sdf). Nothing here knows about meshes, collision or AI: those systems
## read this data and react to `TerrainWorld.terrain_changed`.

enum Mat { EARTH, SEDIMENT, SOFT_ROCK, HARD_ROCK, MASONRY }

## Dig power needed to remove each material. A tool with less power leaves it untouched.
const HARDNESS := [1, 1, 2, 99, 99]
## Player edits keep the outer SHELL samples of the volume solid (`shell` argument of the carve calls,
## passed by TerrainWorld): a hole there would open the cave to the void and let a player or creature
## leave the map. Generation passes 0 (it never opens the shell, and its output must not change).
const SHELL := 6            # sides: 3 m of bedrock all round, so the map is a fixed cube nobody can dig out of or tunnel along the edge of
const SHELL_Y := 2          # top and bottom: 1 m (the cave floor sits just above, so tunnels dug from it stay open)
const SOLID := 4.0          # density stored for untouched rock (clamped signed distance)

var nx: int                 # cells per axis; samples per axis = n + 1
var ny: int
var nz: int
var voxel: float            # metres per cell
var density: PackedFloat32Array
var material: PackedByteArray

func _init(cells: Vector3i, voxel_size: float = 0.5) -> void:
	nx = cells.x
	ny = cells.y
	nz = cells.z
	voxel = voxel_size
	var n := (nx + 1) * (ny + 1) * (nz + 1)
	density = PackedFloat32Array()
	density.resize(n)
	density.fill(SOLID)
	material = PackedByteArray()
	material.resize(n)

func idx(x: int, y: int, z: int) -> int:
	return x + (nx + 1) * (y + (ny + 1) * z)

func in_range(x: int, y: int, z: int) -> bool:
	return x >= 0 and y >= 0 and z >= 0 and x <= nx and y <= ny and z <= nz

## Out of range reads as solid, so the world is closed.
func get_d(x: int, y: int, z: int) -> float:
	if x < 0 or y < 0 or z < 0 or x > nx or y > ny or z > nz:
		return SOLID
	return density[x + (nx + 1) * (y + (ny + 1) * z)]

func to_world(x: int, y: int, z: int) -> Vector3:
	return Vector3(x, y, z) * voxel

func size_m() -> Vector3:
	return Vector3(nx, ny, nz) * voxel

func hardness_at(x: int, y: int, z: int) -> int:
	return HARDNESS[material[idx(x, y, z)]]

## Trilinear density at a world position.
func sample(p: Vector3) -> float:
	var g := p / voxel
	var x0 := floori(g.x)
	var y0 := floori(g.y)
	var z0 := floori(g.z)
	var f := g - Vector3(x0, y0, z0)
	var c := 0.0
	for dz in 2:
		for dy in 2:
			for dx in 2:
				var w := (f.x if dx else 1.0 - f.x) * (f.y if dy else 1.0 - f.y) * (f.z if dz else 1.0 - f.z)
				c += w * get_d(x0 + dx, y0 + dy, z0 + dz)
	return c

func is_empty_at(p: Vector3) -> bool:
	return sample(p) < 0.0

## Carves every sample inside the sphere whose material the tool can dig (power >= hardness).
## Returns the dirty sample box as an AABB in metres (size zero = nothing changed) and the
## number of samples changed.
func carve_sphere(center: Vector3, radius: float, power: int = 2, shell: int = 0) -> Dictionary:
	return _carve(center - Vector3.ONE * (radius + voxel), center + Vector3.ONE * (radius + voxel), power, shell,
		func(p: Vector3) -> float: return p.distance_to(center) - radius)

## A capsule (tunnel segment) from a to b.
func carve_capsule(a: Vector3, b: Vector3, radius: float, power: int = 2, shell: int = 0) -> Dictionary:
	var lo := a.min(b) - Vector3.ONE * (radius + voxel)
	var hi := a.max(b) + Vector3.ONE * (radius + voxel)
	return _carve(lo, hi, power, shell, func(p: Vector3) -> float:
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		return p.distance_to(a + ab * t) - radius)

func _carve(lo: Vector3, hi: Vector3, power: int, shell: int, sdf: Callable) -> Dictionary:
	var sy := mini(shell, SHELL_Y)
	var x0 := maxi(floori(lo.x / voxel), shell)
	var y0 := maxi(floori(lo.y / voxel), sy)
	var z0 := maxi(floori(lo.z / voxel), shell)
	var x1 := mini(ceili(hi.x / voxel), nx - shell)
	var y1 := mini(ceili(hi.y / voxel), ny - sy)
	var z1 := mini(ceili(hi.z / voxel), nz - shell)
	var changed := 0
	var mn := Vector3i(1 << 20, 1 << 20, 1 << 20)
	var mx := Vector3i(-1, -1, -1)
	for z in range(z0, z1 + 1):
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var i := idx(x, y, z)
				var d: float = sdf.call(Vector3(x, y, z) * voxel)
				if d < density[i] and power >= HARDNESS[material[i]]:
					density[i] = maxf(d, -SOLID)
					changed += 1
					mn = Vector3i(mini(mn.x, x), mini(mn.y, y), mini(mn.z, z))
					mx = Vector3i(maxi(mx.x, x), maxi(mx.y, y), maxi(mx.z, z))
	if changed == 0:
		return {"changed": 0, "aabb": AABB()}
	return {"changed": changed, "aabb": AABB(Vector3(mn) * voxel, Vector3(mx - mn) * voxel)}

## Rubble: makes the samples inside the sphere solid again (and soft: sediment, which any claws dig through). Used by a tunnel
## collapse. Returns the same kind of dirty box as a carve.
func fill_sphere(center: Vector3, radius: float) -> Dictionary:
	var x0 := maxi(floori((center.x - radius) / voxel) - 1, 1)
	var y0 := maxi(floori((center.y - radius) / voxel) - 1, 1)
	var z0 := maxi(floori((center.z - radius) / voxel) - 1, 1)
	var x1 := mini(ceili((center.x + radius) / voxel) + 1, nx - 1)
	var y1 := mini(ceili((center.y + radius) / voxel) + 1, ny - 1)
	var z1 := mini(ceili((center.z + radius) / voxel) + 1, nz - 1)
	var changed := 0
	var mn := Vector3i(1 << 20, 1 << 20, 1 << 20)
	var mx := Vector3i(-1, -1, -1)
	for z in range(z0, z1 + 1):
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var i := idx(x, y, z)
				var d := radius - (Vector3(x, y, z) * voxel).distance_to(center)
				if d > 0.0 and d > density[i]:
					density[i] = minf(d + 0.1, SOLID)
					material[i] = Mat.SEDIMENT
					changed += 1
					mn = Vector3i(mini(mn.x, x), mini(mn.y, y), mini(mn.z, z))
					mx = Vector3i(maxi(mx.x, x), maxi(mx.y, y), maxi(mx.z, z))
	if changed == 0:
		return {"changed": 0, "aabb": AABB()}
	return {"changed": changed, "aabb": AABB(Vector3(mn) * voxel, Vector3(mx - mn) * voxel)}

## Makes the ground below `level` (metres) solid again inside a horizontal disc: used by the
## generator to give rooms a flat, walkable floor. Generation only, never player digging.
func fill_below(center_xz: Vector2, radius: float, level: float) -> void:
	var x0 := maxi(floori((center_xz.x - radius) / voxel), 0)
	var x1 := mini(ceili((center_xz.x + radius) / voxel), nx)
	var z0 := maxi(floori((center_xz.y - radius) / voxel), 0)
	var z1 := mini(ceili((center_xz.y + radius) / voxel), nz)
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			if Vector2(x * voxel, z * voxel).distance_to(center_xz) > radius:
				continue
			for y in range(0, ny + 1):
				var wy := y * voxel
				if wy >= level + voxel:
					break
				var i := idx(x, y, z)
				density[i] = maxf(density[i], level - wy)

## Makes a vertical rock column solid again between two heights (metres): pillars inside big rooms.
## Generation only. Smooth: the density rises towards the axis like a signed distance.
func fill_cylinder(center_xz: Vector2, radius: float, y_lo: float, y_hi: float) -> void:
	var x0 := maxi(floori((center_xz.x - radius) / voxel) - 1, 0)
	var x1 := mini(ceili((center_xz.x + radius) / voxel) + 1, nx)
	var z0 := maxi(floori((center_xz.y - radius) / voxel) - 1, 0)
	var z1 := mini(ceili((center_xz.y + radius) / voxel) + 1, nz)
	var y0 := maxi(floori(y_lo / voxel), 0)
	var y1 := mini(ceili(y_hi / voxel), ny)
	for z in range(z0, z1 + 1):
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var d := radius - Vector2(x * voxel, z * voxel).distance_to(center_xz)
				if d > -voxel:
					var i := idx(x, y, z)
					density[i] = maxf(density[i], minf(d, SOLID))

## Flood fill over empty samples (6-neighbourhood). Navigation reads the world through this:
## "can a creature get from A to B" is a question about the data, not about any mesh.
func reachable(from: Vector3, to: Vector3) -> bool:
	var a := Vector3i((from / voxel).round())
	var b := Vector3i((to / voxel).round())
	if get_d(a.x, a.y, a.z) >= 0.0 or get_d(b.x, b.y, b.z) >= 0.0:
		return false
	var seen := {}
	var stack: Array[Vector3i] = [a]
	seen[a] = true
	while not stack.is_empty():
		var c: Vector3i = stack.pop_back()
		if c == b:
			return true
		for d in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
			var n: Vector3i = c + d
			if not seen.has(n) and get_d(n.x, n.y, n.z) < 0.0:
				seen[n] = true
				stack.push_back(n)
	return false

func checksum() -> int:
	return hash(density) ^ hash(material)
