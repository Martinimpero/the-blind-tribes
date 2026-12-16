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


## Cave styles (M7). The style is a function of the seed, so every peer builds the same cave. The
## classic style is the original algorithm (seed 1 and every seed = 1 mod 4); the others change the world
## size, room shapes, tunnel width and winding, pillars, refuge rooms and the rock mix.
const PROFILES := ["classic", "warren", "caverns", "galleries", "deep"]
## The maps are arenas with a name and a gimmick: "theme" (shown in the lobby), "gimmick" (one line of what is different), and the
## number of grotto pools and ruined wall stretches.
const THEMES := {
	"classic": {"theme": "Crossroads", "gimmick": "balanced: loops, side rooms and a long escape run", "pools": 3, "ruins": 2},
	"warren": {"theme": "Burrow warren", "gimmick": "soft earth everywhere: digging shortcuts and escape tunnels are cheap, and so are collapses", "pools": 2, "ruins": 1},
	"caverns": {"theme": "Flooded caverns", "gimmick": "big open chambers with pillars and four pools: splashes and ripples mislead the ears", "pools": 6, "ruins": 2},
	"galleries": {"theme": "Ancient ruins", "gimmick": "a ruined Great Hall of masonry pillars and an arch, plus galleries with undiggable walls that creak: the hunter's choke points", "pools": 3, "ruins": 4},
	"cathedral": {"theme": "The Cathedral", "gimmick": "an authored ruin: a great nave of masonry pillars with raised galleries, a vaulted apse, crypts, transepts and secret passages; the walls are undiggable masonry except where they have collapsed", "pools": 0, "ruins": 0},
	"authored_deep": {"theme": "The Deep", "gimmick": "authored: a ring of tall shafts round a great shaft; climb to the perches and ledges or glide the skyways, but every hard landing is heard by everybody", "pools": 0, "ruins": 0},
	"authored_warren": {"theme": "The Warren", "gimmick": "authored: a tangle of earth burrows, winding tunnels and crawl shortcuts; everything digs easily, a buried old wall does not", "pools": 0, "ruins": 0},
	"authored_flooded": {"theme": "The Flooded Caverns", "gimmick": "authored: great domed halls with stalagmite columns and four pool alcoves; splashes and ripples mislead the ears", "pools": 0, "ruins": 0},
	"deep": {"theme": "The Deep", "gimmick": "tall shafts with perches high on the walls: cling and glide to reach them, but every hard landing is heard by everybody", "pools": 3, "ruins": 0},
}
static func theme_of(seed: int) -> Dictionary:
	if AuthoredMap.is_authored(seed):
		return THEMES[AuthoredMap.CATALOG[AuthoredMap.map_id(seed)]["theme"]]
	return THEMES[PROFILES[posmod(seed - 1, PROFILES.size())]]

static func profile_for(seed: int) -> Dictionary:
	if AuthoredMap.is_authored(seed):
		var d := AuthoredMap.dims(AuthoredMap.map_id(seed))
		return {"name": "authored", "gw": d.x, "gh": d.z, "rooms": 10, "mat_bias": 0.0}
	var name: String = PROFILES[posmod(seed - 1, PROFILES.size())]
	match name:
		"warren":
			return {"name": name, "gw": 120, "gh": 120, "rooms": 10, "radius": Vector2(2.2, 3.4), "big_chance": 0.0,
				"hall": Vector2(1.0, 1.2), "winding": 2, "loops": 3, "refuges": 1, "pillars": 0.0, "decor": 0.35,
				"mat_bias": -0.12}
		"caverns":
			return {"name": name, "gw": 130, "gh": 130, "rooms": 7, "radius": Vector2(2.6, 3.6), "big_chance": 0.45,
				"big_radius": Vector2(4.6, 6.0), "hall": Vector2(1.3, 1.7), "winding": 1, "loops": 1, "refuges": 1,
				"pillars": 0.8, "decor": 0.2, "mat_bias": 0.1}
		"galleries":
			return {"name": name, "gw": 140, "gh": 100, "rooms": 8, "radius": Vector2(2.0, 2.8), "big_chance": 0.0,
				"hall": Vector2(1.0, 1.4), "winding": 3, "loops": 2, "refuges": 1, "pillars": 0.2, "decor": 0.9,
				"mat_bias": 0.12}
		"deep":
			return {"name": name, "gw": 120, "gh": 120, "rooms": 6, "radius": Vector2(4.6, 5.6), "big_chance": 1.0,
				"big_radius": Vector2(5.4, 6.4), "hall": Vector2(1.3, 1.6), "winding": 2, "loops": 2, "refuges": 1,
				"pillars": 0.0, "decor": 0.0, "mat_bias": 0.15}
	return {"name": "classic", "gw": 100, "gh": 100, "rooms": 8, "mat_bias": 0.0}

var profile: Dictionary = {}

func generate(vol: TerrainVolume, seed: int, room_count: int = 7, game_mode: bool = false) -> void:
	start_leaf = game_mode
	flat_floor = game_mode
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	vol.density.fill(TerrainVolume.SOLID)
	profile = profile_for(seed) if game_mode else {"name": "classic", "mat_bias": 0.0}
	_assign_materials(vol, seed, float(profile.get("mat_bias", 0.0)))
	if profile["name"] != "classic":
		_generate_profile(vol, rng, profile)
		return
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
		tunnels.append({"a": 0, "b": nb, "r": 0.7})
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

## Geology that reads as geology: big regions of one rock (a room's walls are mostly one material), stacked in layers with
## sediment low, earth in the middle and harder rock high up, and only a little fine grain so the edges are not straight.
## (It used to be plain 3D noise, which scattered four materials through every tunnel and looked random once coloured.)
func _assign_materials(vol: TerrainVolume, seed: int, bias: float = 0.0) -> void:
	var region := FastNoiseLite.new()
	region.seed = seed
	region.frequency = 0.018            # regions about 25 m across (a cell is 0.5 m)
	var grain := FastNoiseLite.new()
	grain.seed = seed + 7
	grain.frequency = 0.05
	var warp := FastNoiseLite.new()
	warp.seed = seed + 13
	warp.frequency = 0.03
	for z in vol.nz + 1:
		for y in vol.ny + 1:
			for x in vol.nx + 1:
				var h := float(y) * vol.voxel - TerrainCave.FLOOR + 1.6 * warp.get_noise_2d(x, z)    # height above the floor, layers slightly folded
				var layer := clampf(h / 7.0, 0.0, 1.0)                     # 0 at floor level, 1 seven metres up
				var v := 0.7 * region.get_noise_2d(x, z) + 0.12 * grain.get_noise_3d(x, y, z) + (layer - 0.25) * 0.5 + bias
				var m := TerrainVolume.Mat.EARTH
				if v > 0.22:
					m = TerrainVolume.Mat.HARD_ROCK
				elif v > 0.08:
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
				# styles: mark the pocket a little inside its end and keep it only if that spot really has
				# standing room (the navigation grid reads the sample below-left of a point)
				var m := b - dir * 0.6
				var cx := floori(m.x / vol.voxel)
				var cz := floori(m.z / vol.voxel)
				var cy := roundi((fy + 0.5) / vol.voxel)
				var standing := vol.get_d(cx, cy, cz) < -0.1
				if profile.get("name", "classic") == "classic":
					niches.append(Vector3(b.x, fy, b.z))
					break
				if standing:
					niches.append(Vector3(m.x, fy, m.z))
					break


# ---- cave styles (M7) -------------------------------------------------------------------------

## Distance from point p to the segment a-b, in the xz plane.
static func _seg_dist_xz(p: Vector3, a: Vector3, b: Vector3) -> float:
	var pa := Vector2(p.x, p.z)
	var aa := Vector2(a.x, a.z)
	var bb := Vector2(b.x, b.z)
	var ab := bb - aa
	var t := clampf((pa - aa).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return pa.distance_to(aa + ab * t)

func _generate_profile(vol: TerrainVolume, rng: RandomNumberGenerator, prof: Dictionary) -> void:
	var size := vol.size_m()
	var margin := 6.5
	rooms.clear()
	tunnels.clear()
	var want: int = prof["rooms"]
	var tries := 0
	while rooms.size() < want and tries < 1500:
		tries += 1
		var big := not rooms.is_empty() and rng.randf() < float(prof.get("big_chance", 0.0))
		var rr: Vector2 = prof["big_radius"] if big else prof["radius"]
		var r := rng.randf_range(rr.x, rr.y)
		if rooms.is_empty():
			r = 3.8                           # the start chamber holds the 3.5 m deposit area (same as classic)
		# how far the room's decoration can reach beyond r (lobes, galleries) so neighbours keep clear
		var reach := r * (1.0 + 1.1 * float(prof["decor"])) if not rooms.is_empty() else r
		var p := Vector3(rng.randf_range(margin + reach, size.x - margin - reach), 2.0 + 0.55 * r,
			rng.randf_range(margin + reach, size.z - margin - reach))
		var ok := true
		for o in rooms:
			if p.distance_to(o["pos"]) < reach + o["reach"] + 3.0:
				ok = false
		if ok:
			var kind: String = "start" if rooms.is_empty() else ("cavern" if big else ["chamber", "chamber", "den", "dead_end"][rng.randi() % 4])
			rooms.append({"pos": p, "r": r, "floor": 2.0, "kind": kind, "reach": reach})
	# spanning tree over rooms 1.. (room 0, the start chamber, is attached afterwards by one crawl tunnel)
	var linked := [1]
	var degree := {}
	while linked.size() < rooms.size() - 1:
		var best := Vector2i(-1, -1)
		var bd := INF
		for i in linked:
			for j in range(1, rooms.size()):
				if j in linked:
					continue
				var d: float = rooms[i]["pos"].distance_to(rooms[j]["pos"])
				if d < bd:
					bd = d
					best = Vector2i(i, j)
		linked.append(best.y)
		var hw: Vector2 = prof["hall"]
		tunnels.append({"a": best.x, "b": best.y, "r": rng.randf_range(hw.x, hw.y), "tree": true})
		degree[best.x] = int(degree.get(best.x, 0)) + 1
		degree[best.y] = int(degree.get(best.y, 0)) + 1
	# refuge rooms: leaf rooms whose only passage is a crawl tunnel (the predator cannot follow)
	var far_two: Array = range(1, rooms.size())
	far_two.sort_custom(func(x: int, y: int) -> bool:
		return rooms[0]["pos"].distance_to(rooms[x]["pos"]) > rooms[0]["pos"].distance_to(rooms[y]["pos"]))
	far_two = far_two.slice(0, 2)    # TerrainCave makes these the predator's den and the exit beacon
	var refuges := 0
	for t in tunnels:
		if refuges >= int(prof["refuges"]):
			break
		var leaf: int = t["b"] if int(degree.get(t["b"], 0)) == 1 else (t["a"] if int(degree.get(t["a"], 0)) == 1 else -1)
		if leaf > 0 and rooms[leaf]["kind"] != "cavern" and not (leaf in far_two):
			t["r"] = rng.randf_range(0.55, 0.65)
			rooms[leaf]["kind"] = "refuge"
			refuges += 1
	# the start chamber: a leaf joined by ONE crawl tunnel to its nearest room
	var nb := 1
	while rooms[nb]["kind"] == "refuge" and nb < rooms.size() - 1:
		nb += 1
	for j in range(1, rooms.size()):
		if rooms[j]["kind"] != "refuge" and rooms[0]["pos"].distance_to(rooms[j]["pos"]) < rooms[0]["pos"].distance_to(rooms[nb]["pos"]):
			nb = j
	tunnels.append({"a": 0, "b": nb, "r": 0.7, "tree": false})
	# extra loops between non-adjacent rooms: a mix of wide shortcuts and crawl-only passages
	var have := {}
	for t in tunnels:
		have[Vector2i(mini(t["a"], t["b"]), maxi(t["a"], t["b"]))] = true
	for k in int(prof["loops"]):
		for attempt in 12:
			var a := 1 + rng.randi() % (rooms.size() - 1)
			var b := 1 + rng.randi() % (rooms.size() - 1)
			var key := Vector2i(mini(a, b), maxi(a, b))
			if a == b or have.has(key):
				continue
			var d: float = rooms[a]["pos"].distance_to(rooms[b]["pos"])
			if d > 28.0 or rooms[a]["kind"] == "refuge" or rooms[b]["kind"] == "refuge":
				continue
			have[key] = true
			var hw2: Vector2 = prof["hall"]
			tunnels.append({"a": a, "b": b, "r": rng.randf_range(0.5, 0.6) if rng.randf() < 0.5 else rng.randf_range(hw2.x, hw2.y), "tree": false})
			break
	# carve rooms with their shapes
	for i in rooms.size():
		_carve_room(vol, rng, i, prof)
	# carve winding tunnels; none may pass through the start chamber
	for t in tunnels:
		_carve_tunnel(vol, rng, t, prof)
	if prof["name"] == "deep":
		_carve_shafts(vol, rng)
	_carve_niches(vol, rng)

## THE DEEP (designed set piece): every big room gets a tall shaft up its middle and two or three PERCHES, small pockets high on
## the shaft wall (6.5 to 9.5 m up). A perch is out of the hunter's reach on foot: it takes a cling climb (slow) or a glide, and
## every hard landing is heard by everybody, so reaching a perch is a bet. The floor stays level so navigation and spawns are unchanged.
func _carve_shafts(vol: TerrainVolume, rng: RandomNumberGenerator) -> void:
	for i in range(1, rooms.size()):
		var rm: Dictionary = rooms[i]
		if rm["kind"] == "refuge" or float(rm["r"]) < 4.4:
			continue
		var p: Vector3 = rm["pos"]
		var rs := float(rm["r"]) * 0.55
		vol.carve_capsule(Vector3(p.x, p.y, p.z), Vector3(p.x, 13.5, p.z), rs, 99)
		rm["perches"] = []
		var base := rng.randf() * TAU
		var n := rng.randi_range(2, 3)
		for k in n:
			var ang := base + k * TAU / n + rng.randf_range(-0.3, 0.3)
			var h := rng.randf_range(6.5, 9.5)
			var c := Vector3(p.x + cos(ang) * (rs + 0.5), h, p.z + sin(ang) * (rs + 0.5))
			vol.carve_sphere(c, 1.5, 99)
			(rm["perches"] as Array).append(c)

func _carve_room(vol: TerrainVolume, rng: RandomNumberGenerator, i: int, prof: Dictionary) -> void:
	var rm: Dictionary = rooms[i]
	var p: Vector3 = rm["pos"]
	var r: float = rm["r"]
	vol.carve_sphere(p, r, 99)
	vol.carve_sphere(p + Vector3(rng.randf_range(-0.5, 0.5) * r, 0.0, rng.randf_range(-0.5, 0.5) * r), r * 0.85, 99)
	vol.fill_below(Vector2(p.x, p.z), r * 1.6, rm["floor"])
	if i == 0 or rng.randf() > float(prof["decor"]):
		_pillars(vol, rng, rm, prof)
		return
	# decoration: lobes (clover-shaped rooms) or a long gallery, always overlapping the core so the
	# room stays one space and its position stays a valid open spot for markers
	if prof["name"] == "galleries" or rng.randf() < 0.4:
		var ang := rng.randf() * TAU
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var half := r * rng.randf_range(1.6, 2.3)
		var gr := r * rng.randf_range(0.6, 0.8)
		var a := Vector3(p.x, rm["floor"] + 0.55 * gr, p.z) - dir * half
		var b := Vector3(p.x, rm["floor"] + 0.55 * gr, p.z) + dir * half
		vol.carve_capsule(a, b, gr, 99)
		for s in 5:
			var c := a.lerp(b, s / 4.0)
			vol.fill_below(Vector2(c.x, c.z), gr * 1.6, rm["floor"])
	else:
		for lobe in rng.randi_range(2, 3):
			var ang := rng.randf() * TAU
			var lr := r * rng.randf_range(0.7, 0.95)
			var c := p + Vector3(cos(ang), 0.0, sin(ang)) * r * rng.randf_range(0.9, 1.2)
			c.y = rm["floor"] + 0.55 * lr
			vol.carve_sphere(c, lr, 99)
			vol.fill_below(Vector2(c.x, c.z), lr * 1.6, rm["floor"])
	_pillars(vol, rng, rm, prof)

## Rock columns left standing in big rooms (never in the start chamber, never in the room centre,
## and spaced so creatures keep a gap of at least 1.5 m).
func _pillars(vol: TerrainVolume, rng: RandomNumberGenerator, rm: Dictionary, prof: Dictionary) -> void:
	var r: float = rm["r"]
	if rm["kind"] == "start" or r < 4.2 or rng.randf() > float(prof["pillars"]):
		return
	var n := rng.randi_range(2, 3)
	var base := rng.randf() * TAU
	for k in n:
		var ang := base + k * TAU / n
		var c := Vector2(rm["pos"].x, rm["pos"].z) + Vector2(cos(ang), sin(ang)) * r * 0.55
		var pr := rng.randf_range(0.6, 0.9)
		vol.fill_cylinder(c, pr, rm["floor"] - 0.5, rm["floor"] + 2.2 * r)
		_masonry_column(vol, c, pr + 0.2, rm["floor"] - 0.5, rm["floor"] + 2.2 * r)

## A column is a structure, so it is masonry (the material of everything that was built, not grown).
func _masonry_column(vol: TerrainVolume, c: Vector2, radius: float, y_lo: float, y_hi: float) -> void:
	var v := vol.voxel
	for z in range(maxi(floori((c.y - radius) / v), 0), mini(ceili((c.y + radius) / v), vol.nz) + 1):
		for x in range(maxi(floori((c.x - radius) / v), 0), mini(ceili((c.x + radius) / v), vol.nx) + 1):
			if Vector2(x * v, z * v).distance_to(c) > radius:
				continue
			for y in range(maxi(floori(y_lo / v), 0), mini(ceili(y_hi / v), vol.ny) + 1):
				var i := vol.idx(x, y, z)
				if vol.density[i] > 0.0:
					vol.material[i] = TerrainVolume.Mat.MASONRY

func _carve_tunnel(vol: TerrainVolume, rng: RandomNumberGenerator, t: Dictionary, prof: Dictionary) -> void:
	var ra: Dictionary = rooms[t["a"]]
	var rb: Dictionary = rooms[t["b"]]
	var rad: float = t["r"]
	var a := Vector3(ra["pos"].x, ra["floor"] + rad, ra["pos"].z)
	var b := Vector3(rb["pos"].x, rb["floor"] + rad, rb["pos"].z)
	var size := vol.size_m()
	var start: Vector3 = rooms[0]["pos"]
	var keep_away := float(rooms[0]["r"]) + rad + 1.2
	var pts: Array = []
	for attempt in 12:
		pts = [a]
		var n: int = 0 if (t["a"] == 0 or t["b"] == 0) else int(prof["winding"])   # the start tunnel stays straight: carcasses are pushed through it
		var wob := 2.0 + 0.6 * attempt
		for k in n:
			var f := (k + 1.0) / (n + 1.0)
			var q := a.lerp(b, f) + Vector3(rng.randf_range(-wob, wob), 0.0, rng.randf_range(-wob, wob))
			q.x = clampf(q.x, 4.0, size.x - 4.0)
			q.z = clampf(q.z, 4.0, size.z - 4.0)
			pts.append(q)
		pts.append(b)
		var ok := true
		if t["a"] != 0 and t["b"] != 0:
			for k in range(1, pts.size()):
				if _seg_dist_xz(start, pts[k - 1], pts[k]) < keep_away:
					ok = false
		if ok:
			break
		if attempt == 11:
			# last resort: a bent route whose elbow lies well off to the side of the start chamber
			var mid := a.lerp(b, 0.5)
			var away := Vector3(mid.x - start.x, 0.0, mid.z - start.z)
			away = away.normalized() if away.length() > 0.1 else Vector3.RIGHT
			var e := mid + away * (keep_away + 6.0)
			e.x = clampf(e.x, 4.0, size.x - 4.0)
			e.z = clampf(e.z, 4.0, size.z - 4.0)
			pts = [a, e, b]
			ok = true
			for k in range(1, pts.size()):
				if _seg_dist_xz(start, pts[k - 1], pts[k]) < keep_away:
					ok = false
			if not ok and not bool(t.get("tree", false)):
				return                       # an extra loop that cannot avoid the start chamber is dropped
	for k in range(1, pts.size()):
		vol.carve_capsule(pts[k - 1], pts[k], rad, 99)
