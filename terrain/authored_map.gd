class_name AuthoredMap
extends RefCounted
## Maps authored in Blender and baked into the terrain volume format (tools/blender/*.py, docs/MAPS.md). The baked file holds the
## same data the generator would produce (signed density + material per sample) plus the rooms, tunnels and niches the rest of the
## game reads, so digging, collision, navigation, hardness, sound propagation and the sonar all work on it unchanged.
##
## Seeds: 1000 * map id + variant. Map 1 = the Cathedral, 2 = the Deep, 3 = the Warren, 4 = the Flooded Caverns. Variant 0 is the map exactly as authored; any other variant seals some
## secret passages and adds loose rubble (see vary), never touching the recognisable layout or the landmarks.

const SEED_BASE := 1000
const CATALOG := {
	1: {"file": "res://maps/cathedral.btmap", "theme": "cathedral"},
	2: {"file": "res://maps/deep.btmap", "theme": "authored_deep"},
	3: {"file": "res://maps/warren.btmap", "theme": "authored_warren"},
	4: {"file": "res://maps/flooded.btmap", "theme": "authored_flooded"},
}
const SEAL_MAX := 2
const RUBBLE_MAX := 6

static var _cache := {}

static func is_authored(seed: int) -> bool:
	return seed >= SEED_BASE and CATALOG.has(seed / SEED_BASE)

static func map_id(seed: int) -> int:
	return seed / SEED_BASE

static func variant_of(seed: int) -> int:
	return seed % SEED_BASE

## {meta: Dictionary, density: PackedFloat32Array, material: PackedByteArray}; cached.
static func load_map(id: int) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var path: String = CATALOG[id]["file"]
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("AuthoredMap: cannot open " + path)
		return {}
	var bytes := f.get_buffer(f.get_length())
	f.close()
	if bytes.size() < 8 or bytes.slice(0, 4).get_string_from_ascii() != "BTM1":
		push_error("AuthoredMap: bad file " + path)
		return {}
	var hl := bytes.decode_u32(4)
	var meta: Dictionary = JSON.parse_string(bytes.slice(8, 8 + hl).get_string_from_utf8())
	var raw := bytes.slice(8 + hl).decompress(int(meta["raw_bytes"]), FileAccess.COMPRESSION_DEFLATE)
	var n: int = int(meta["raw_bytes"]) / 2
	var dens := PackedFloat32Array()
	dens.resize(n)
	for i in n:
		var q: int = raw[i]
		if q > 127:
			q -= 256
		dens[i] = float(q) / 127.0 * 4.0
	var mats := raw.slice(n, n * 2)
	_cache[id] = {"meta": meta, "density": dens, "material": mats}
	return _cache[id]

static func dims(id: int) -> Vector3i:
	var c: Array = load_map(id)["meta"]["cells"]
	return Vector3i(int(c[0]), int(c[1]), int(c[2]))

## Fills `vol` and `gen` for this seed. Returns false if the map could not be loaded.
static func build(vol: TerrainVolume, gen: TerrainGenerator, seed: int) -> bool:
	var m := load_map(map_id(seed))
	if m.is_empty():
		return false
	var meta: Dictionary = m["meta"]
	vol.density = (m["density"] as PackedFloat32Array).duplicate()
	vol.material = (m["material"] as PackedByteArray).duplicate()
	gen.rooms.clear()
	gen.tunnels.clear()
	gen.niches.clear()
	for r in meta["rooms"]:
		var p: Array = r["pos"]
		gen.rooms.append({"pos": Vector3(p[0], p[1], p[2]), "r": float(r["r"]), "floor": float(r["floor"]), "kind": String(r["kind"]), "name": String(r["name"])})
	for t in meta["tunnels"]:
		gen.tunnels.append({"a": int(t["a"]), "b": int(t["b"]), "r": float(t["r"])})
	for n in meta["niches"]:
		gen.niches.append(Vector3(n[0], n[1], n[2]))
	gen.start_leaf = true
	gen.flat_floor = true
	gen.profile = {"name": "authored_" + String(CATALOG[map_id(seed)]["theme"]), "mat_bias": 0.0, "gw": int(meta["cells"][0]), "gh": int(meta["cells"][2]), "pools": meta.get("pools", [])}
	var v := variant_of(seed)
	if v > 0:
		vary(vol, gen, meta, v)
	return true

## Secondary variation for variant v > 0, identical on every peer: seals up to SEAL_MAX of the secret passages (loops, so every room
## stays reachable without them) and adds loose rubble inside the rooms. If a result would cut any room off from the nest, the
## variation is thrown away and the map stays exactly as authored.
static func vary(vol: TerrainVolume, gen: TerrainGenerator, meta: Dictionary, v: int) -> void:
	var saved_d := vol.density.duplicate()
	var saved_m := vol.material.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = v * 7919 + 17
	var gates: Array = (meta["variation"]["gates"] as Array).duplicate()
	for i in range(gates.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = gates[i]
		gates[i] = gates[j]
		gates[j] = tmp
	var seal := rng.randi_range(1, SEAL_MAX)
	for g in gates.slice(0, seal):
		var a: Vector3 = gen.rooms[int(g["a"])]["pos"]
		var b: Vector3 = gen.rooms[int(g["b"])]["pos"]
		_fill_capsule(vol, a, b, 1.6, 0.3, 0.7, TerrainVolume.Mat.EARTH)
	var keep: Array = meta["variation"]["keep_clear"]
	var added := 0
	for ri in meta["variation"]["rubble_rooms"]:
		if added >= RUBBLE_MAX:
			break
		if int(ri) in keep:
			continue
		for k in rng.randi_range(0, 2):
			var rm: Dictionary = gen.rooms[int(ri)]
			var ang := rng.randf() * TAU
			var rr := float(rm["r"]) * rng.randf_range(0.3, 0.6)
			var c: Vector3 = (rm["pos"] as Vector3) + Vector3(cos(ang) * rr, 0.0, sin(ang) * rr)
			_fill_dome(vol, c, rng.randf_range(0.6, 1.2), TerrainVolume.Mat.EARTH)
			added += 1
	var start: Vector3 = gen.rooms[0]["pos"] + Vector3(0, 0.6, 0)
	for i in range(1, gen.rooms.size()):
		if not vol.reachable(start, (gen.rooms[i]["pos"] as Vector3) + Vector3(0, 0.6, 0)):
			vol.density = saved_d
			vol.material = saved_m
			return

## Solid earth along the middle part (t0..t1) of the line a-b, a plug in a passage.
static func _fill_capsule(vol: TerrainVolume, a: Vector3, b: Vector3, r: float, t0: float, t1: float, mat: int) -> void:
	var p0 := a.lerp(b, t0)
	var p1 := a.lerp(b, t1)
	var ab := p1 - p0
	var l2 := ab.length_squared()
	var lo := Vector3(minf(p0.x, p1.x) - r - 1.0, 0.0, minf(p0.z, p1.z) - r - 1.0)
	var hi := Vector3(maxf(p0.x, p1.x) + r + 1.0, vol.ny * vol.voxel, maxf(p0.z, p1.z) + r + 1.0)
	for z in range(maxi(int(lo.z / vol.voxel), 2), mini(int(hi.z / vol.voxel), vol.nz - 2) + 1):
		for y in range(2, vol.ny - 1):
			for x in range(maxi(int(lo.x / vol.voxel), 2), mini(int(hi.x / vol.voxel), vol.nx - 2) + 1):
				var p := Vector3(x, y, z) * vol.voxel
				var t := clampf((p - p0).dot(ab) / maxf(l2, 0.0001), 0.0, 1.0)
				var d := r - (p - (p0 + ab * t)).length()
				var i := vol.idx(x, y, z)
				if d > 0.0 and d > vol.density[i]:
					vol.density[i] = minf(d + 0.1, TerrainVolume.SOLID)
					vol.material[i] = mat

## A mound of loose material standing on the floor at c (floor row y = c.y).
static func _fill_dome(vol: TerrainVolume, c: Vector3, r: float, mat: int) -> void:
	for z in range(int((c.z - r - 1.0) / vol.voxel), int((c.z + r + 1.0) / vol.voxel) + 1):
		for y in range(2, vol.ny - 1):
			for x in range(int((c.x - r - 1.0) / vol.voxel), int((c.x + r + 1.0) / vol.voxel) + 1):
				if not vol.in_range(x, y, z):
					continue
				var p := Vector3(x, y, z) * vol.voxel
				var d := r - (p - Vector3(c.x, c.y, c.z)).length()
				var i := vol.idx(x, y, z)
				if d > 0.0 and d > vol.density[i]:
					vol.density[i] = minf(d + 0.1, TerrainVolume.SOLID)
					vol.material[i] = mat
