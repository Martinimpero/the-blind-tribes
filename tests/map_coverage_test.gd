extends Node
## Coverage bots. On every map a hider body and a hunter body (one after the other, each with its own real physics body: same capsule,
## slopes, steps and collision as in the game) are sent to walk everywhere without digging, steering only with the movement inputs.
## The "surface" is every spot of the map the role's walking graph says it can stand on, in the part connected to its start. The
## test passes when each bot really walked over at least 95% of it, and reports every place a body got stuck.
## Run: godot --headless --path . res://tests/map_coverage_test.tscn
##   MAP_SEEDS="1000,2000" chooses maps, MAP_ROLES="hider" or "hunter" one role, MAP_MAX_S the simulated time limit per bot.
const CELL := 1.0                 # m: the size of one coverage cell
const NEED := 0.95
var seeds: Array = [1000, 2000, 3000, 4000, 1, 2, 3, 4]
var roles: Array = ["hider", "hunter"]
var max_s := 1200.0       # 20 minutes of game time per bot and map: not 95% by then means the map is at fault
var failed := 0
var world: Node
var cave: Node
var pl: CharacterBody3D
var results: Array = []
var crawl_cells := {}

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("COVERAGE %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.my_loadout = NetSession.DEFAULT_LOADOUT.duplicate(true)
	if OS.get_environment("MAP_SEEDS") != "":
		seeds = []
		for s in OS.get_environment("MAP_SEEDS").split(","):
			seeds.append(int(s))
	if OS.get_environment("MAP_ROLES") != "":
		roles = [OS.get_environment("MAP_ROLES")]
	if OS.get_environment("MAP_MAX_S") != "":
		max_s = float(OS.get_environment("MAP_MAX_S"))
	Engine.physics_ticks_per_second = 360      # six times faster than real time, but every physics step is still 1/60 s of game time
	Engine.time_scale = 6.0
	Engine.max_physics_steps_per_frame = 16
	await _run()

func _key(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / CELL), floori(p.y / 1.5), floori(p.z / CELL))

func _run() -> void:
	for s in seeds:
		for role in roles:
			NetSession.terrain_seed = s          # a fresh world and body for every bot, so one bot's leftovers never matter
			world = load("res://scenes/main.tscn").instantiate()
			add_child(world)
			await get_tree().physics_frame
			await get_tree().physics_frame
			cave = get_tree().get_first_node_in_group("cave")
			pl = get_tree().get_first_node_in_group("players")
			var pred := get_tree().get_first_node_in_group("predator")
			if pred != null:
				pred.queue_free()
			await _walk_all(s, role)
			world.queue_free()
			await get_tree().process_frame
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	print("COVERAGE ---- summary")
	for r in results:
		print("COVERAGE map %s %s: %.1f%% of %d cells, %d stuck, %d fell, %.0f s" % [str(r["seed"]), r["role"], r["pct"], r["cells"], r["stuck"], r["fell"], r["time"]])
	print("COVERAGE DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)

## The cells (1 m x 1 m, one per walking height) the role's graph can stand on, connected to the spot the body starts from.
func _surface(big: bool, start: Vector3, role_name: String) -> Dictionary:
	var nav = cave.nav
	var grid: AStar3D = nav._grids[1 if big else 0]
	var ia: int = nav._nearest_node(grid, cave._local(start), 6)
	var cells := {}
	if ia < 0:
		return cells
	var seen := {ia: true}
	var stack := [ia]
	while not stack.is_empty():
		var id: int = stack.pop_back()
		var w: Vector3 = cave._world(grid.get_point_position(id))
		var k := _key(w)
		if not cells.has(k):
			cells[k] = w
		for n in grid.get_point_connections(id):
			if not seen.has(n):
				seen[n] = true
				stack.append(n)
	# keep only the places a body of this role can really stand: gentle ground and room for the capsule (the walking graph also lists
	# the very foot of steep walls, which no body can stand on)
	var dims: Vector2 = pl.stand_dims()
	var shape := CapsuleShape3D.new()
	shape.radius = dims.x
	shape.height = dims.y
	var cshape := CapsuleShape3D.new()      # a hider can crawl where it cannot stand
	cshape.radius = 0.2
	cshape.height = 0.4
	var space := pl.get_world_3d().direct_space_state
	var out := {}
	crawl_cells.clear()
	var dropped := 0
	for k in cells.keys():
		var w: Vector3 = cells[k]
		var rq := PhysicsRayQueryParameters3D.create(w + Vector3.UP * 0.8, w + Vector3.DOWN * 1.7, 1)
		var h := space.intersect_ray(rq)
		var good := false
		if not h.is_empty() and (h["normal"] as Vector3).y >= cos(deg_to_rad(38.0)):
			var gp: Vector3 = h["position"]
			var sq := PhysicsShapeQueryParameters3D.new()
			sq.collision_mask = 1
			sq.shape = shape
			sq.transform = Transform3D(Basis.IDENTITY, gp + Vector3.UP * (dims.y * 0.5 + 0.04))
			good = space.intersect_shape(sq, 1).is_empty()
			if not good and role_name == "hider":
				sq.shape = cshape
				sq.transform = Transform3D(Basis.IDENTITY, gp + Vector3.UP * (0.2 + 0.04))
				good = space.intersect_shape(sq, 1).is_empty()
				if good:
					crawl_cells[k] = true
			if good:
				out[k] = gp
		if not good:
			dropped += 1
	print("COVERAGE   %s graph cells %d, of which %d are not standable ground (steep wall feet, too tight)" % [role_name, cells.size(), dropped])
	return out

func _walk_all(seed_v: int, role: String) -> void:
	pl.set_role(role)
	pl.held = false
	pl.test_drive = true
	var start_pos: Vector3 = cave.get_node("spawn_1").global_position
	if role == "hunter":
		var wps: Array = cave.marker_positions("predator_waypoint")      # the hunter starts out of the hiders' start chamber
		if not wps.is_empty():
			start_pos = wps[0]
	pl.global_position = cave.grounded(start_pos) + Vector3.UP * 0.05
	pl.velocity = Vector3.ZERO
	for i in 20:
		await get_tree().physics_frame
	var big := role == "hunter"
	var cells := _surface(big, pl.global_position, role)
	var todo := cells.duplicate()
	var total := cells.size()
	var stuck := 0
	var fell := 0
	var stuck_at: Array = []
	var failed_cells := {}
	var t := 0.0
	var goal_k = null
	var goal_t := 0.0
	var retries := 0
	var route: Array = []
	var last_pos := pl.global_position
	var last_move_t := 0.0
	var safe := pl.global_position
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var step_i := 0
	while t < max_s and not todo.is_empty():
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		step_i += 1
		if step_i % 3600 == 0:
			print("COVERAGE   .. t=%.0f at (%.1f, %.1f, %.1f) goal %s route %d todo %d failed %d idle %.1f vel %s floor %s dir %s" % [t, pl.global_position.x, pl.global_position.y, pl.global_position.z, str(goal_k), route.size(), todo.size(), failed_cells.size(), t - last_move_t, str(pl.velocity), str(pl.is_on_floor()), str(pl.test_dir)])
		var p := pl.global_position
		# the cells under the body (and its immediate surroundings) count as walked
		var kk := _key(p)
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				todo.erase(Vector3i(kk.x + dx, kk.y, kk.z + dz))
				todo.erase(Vector3i(kk.x + dx, kk.y - 1, kk.z + dz))
		if p.y < -3.0:
			fell += 1
			print("COVERAGE   fell off the map at ", p, " (map %s %s)" % [str(seed_v), role])
		elif pl.is_on_floor() and t - last_move_t < 0.3:
			safe = p
		# pick the nearest unwalked cell that the walking graph can reach
		if goal_k == null or not todo.has(goal_k) or route.is_empty():
			goal_k = null
			var best := INF
			for k in todo.keys():
				if failed_cells.has(k):
					continue
				var d: float = (todo[k] as Vector3).distance_squared_to(p)
				if d < best:
					best = d
					goal_k = k
			if goal_k == null:
				if retries < 2 and not failed_cells.is_empty() and t < max_s:
					retries += 1                  # a second try at the places given up on, from wherever the body is now
					failed_cells.clear()
					continue
				break
			var local_route: Array = cave.nav.path_points(cave._local(p), cave._local(todo[goal_k]), big)
			route = []
			for q in local_route:
				route.append(cave._world(q))
			if route.size() < 2:
				failed_cells[goal_k] = true
				goal_k = null
				route = []
				continue
			goal_t = t
		# steer to the next route point
		while route.size() > 1 and Vector2(route[0].x - p.x, route[0].z - p.z).length() < 0.55:
			route.pop_front()
		var nxt: Vector3 = route[0]
		# look ahead along the route to the farthest point in a clear straight line (a player cuts the zigzag of a grid path too)
		var space := pl.get_world_3d().direct_space_state
		for li in range(mini(route.size() - 1, 4), 0, -1):
			var cand: Vector3 = route[li]
			if cand.distance_to(p) > 1.9:
				continue
			var rq := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.3, cand + Vector3.UP * 0.3, 1)
			if space.intersect_ray(rq).is_empty():
				nxt = cand
				break
		var to := Vector3(nxt.x - p.x, 0.0, nxt.z - p.z)
		if to.length() < 0.55 and route.size() <= 1:
			route = []
			todo.erase(goal_k)
			continue
		if to.length() < 0.7 and p.y - nxt.y > 0.5:
			pl.rotation.y += 0.08                     # standing right above the next point (on top of a ledge): walk off sideways
		else:
			pl.rotation.y = atan2(-to.x, -to.z)
		pl.test_dir = Vector2(0, -1)
		pl.test_drive = true
		var low := false
		if role == "hider":
			for q in [p, p + (nxt - p).normalized() * 0.7, nxt]:
				var uq := PhysicsRayQueryParameters3D.create(q + Vector3.UP * 0.05, q + Vector3.UP * 0.95, 1)
				if not space.intersect_ray(uq).is_empty():
					low = true
		pl.test_crawl = low or crawl_cells.has(_key(nxt)) or crawl_cells.has(_key(p))
		var idle := t - last_move_t
		if idle > 1.8 and idle < 3.4:
			pl.test_dir = Vector2(1.0 if int(idle * 2.0) % 2 == 0 else -1.0, -0.6).normalized()      # slide off a corner, as a player would
		# stuck detection: no progress for a while -> hop, then give the cell up and put the body back on a known ground
		if p.distance_to(last_pos) > 0.6:
			last_pos = p
			last_move_t = t
		elif t - last_move_t > 0.6 and fmod(t - last_move_t, 0.9) < 0.03:
			pl.test_jump = true               # a ledge in the way: hop (a player would too)
		elif t - last_move_t > 3.5 and t - last_move_t < 3.6 and goal_k != null:
			route = []                       # first try a fresh route from where the body really is
		elif t - last_move_t > 5.0 or t - goal_t > 60.0:
			stuck += 1
			stuck_at.append(p)
			if stuck > 25:
				break
			var nrm := ""
			for ci in pl.get_slide_collision_count():
				nrm += str(pl.get_slide_collision(ci).get_normal().snappedf(0.1)) + " "
			print("COVERAGE   .. crawling %s capsule h %.2f route %s normals %s" % [str(pl.crawling), pl._capsule.height, str(route.slice(0, 4)), nrm])
			print("COVERAGE   stuck at (%.1f, %.1f, %.1f) going to (%.1f, %.1f, %.1f) [map %s %s]" % [p.x, p.y, p.z, nxt.x, nxt.y, nxt.z, str(seed_v), role])
			var gpos: Vector3 = todo[goal_k]
			for k in todo.keys():
				if (todo[k] as Vector3).distance_to(gpos) < 3.0:
					failed_cells[k] = true      # the whole neighbourhood is reported as one blocked place
			failed_cells[goal_k] = true
			goal_k = null
			route = []
			pl.global_position = safe + Vector3.UP * 0.1
			pl.velocity = Vector3.ZERO
			last_move_t = t
			last_pos = pl.global_position
	pl.test_dir = Vector2.ZERO
	var clusters := {}
	for k in todo.keys():
		var w: Vector3 = todo[k]
		var ck := Vector3i(floori(w.x / 6.0), floori(w.y / 1.5), floori(w.z / 6.0))
		clusters[ck] = int(clusters.get(ck, 0)) + 1
	for ck in clusters.keys():
		if int(clusters[ck]) >= 3:
			print("COVERAGE   not walked: %d cells around (%.0f, %.1f, %.0f)" % [clusters[ck], (ck.x + 0.5) * 6.0, ck.y * 1.5, (ck.z + 0.5) * 6.0])
	var walked := total - todo.size()
	var pct := 100.0 * float(walked) / float(maxi(total, 1))
	results.append({"seed": seed_v, "role": role, "pct": pct, "cells": total, "stuck": stuck, "fell": fell, "time": t})
	ok(pct >= NEED * 100.0, "map %s, %s bot walked %.1f%% of %d surface cells (%d stuck, %d falls, %.0f s)" % [str(seed_v), role, pct, total, stuck, fell, t])
	ok(fell == 0, "map %s, %s bot never fell off the map" % [str(seed_v), role])
