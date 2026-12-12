extends Node
## Solo headless test (M9.5): creatures in water. A pool is crossable but costs more for path-finding (a route round it
## is preferred); prey and the predator are slowed in it, and their steps become wading sounds that carry further through
## the air and less through the ground.
## Run: godot --headless --path . res://tests/creature_water_test.tscn
const Tuning = preload("res://resources/tuning.gd")
const SE = preload("res://scripts/sensory_event.gd")
var t := 0.0
var step := 0
var failed := 0
var cave: Node
var prey: Node
var pred: Node
var T
var seen: Array = []

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("CREATUREWATER %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = 1
	T = Tuning.get_default()
	SensoryBus.event_received.connect(func(ev) -> void:
		seen.append([ev.faction, ev.signature, ev.type]))
	add_child(load("res://scenes/main.tscn").instantiate())

func _physics_process(delta: float) -> void:
	t += delta
	if cave == null:
		cave = get_tree().get_first_node_in_group("cave")
		prey = get_tree().get_first_node_in_group("prey")
		pred = get_tree().get_first_node_in_group("predator")
		return
	if step == 0 and t > 2.0:
		var pool: Dictionary = cave.pools[0]
		var c: Vector3 = pool["pos"]
		var wl: float = cave.waterline_radius(pool)
		ok(wl > 0.5 and wl < float(pool["r"]), "waterline radius %.2f m" % wl)
		ok(cave.in_pool(c) and not cave.in_pool(c + Vector3(wl + 0.5, 0, 0)), "in_pool: the centre yes, just outside no")
		# navigation: a node in the pool costs more; the pool can still be entered
		var lc: Vector3 = cave._local(c + Vector3(0, -0.8, 0))
		var id: int = cave.volume.idx(roundi(lc.x / 0.5), roundi(lc.y / 0.5), roundi(lc.z / 0.5))
		var found := false
		for dy in range(-3, 4):
			var id2: int = cave.volume.idx(roundi(lc.x / 0.5), roundi(lc.y / 0.5) + dy, roundi(lc.z / 0.5))
			if cave.nav.small_grid().has_point(id2):
				found = true
				ok(is_equal_approx(cave.nav.small_grid().get_point_weight_scale(id2), T.pool_nav_weight), "a pool node costs %.1fx" % T.pool_nav_weight)
				break
		ok(found, "the basin has walkable nodes (creatures can wade in)")
		# a route across the pool goes round it when the way round is short
		var rm: Vector3 = cave._room_pos(0)
		var away: Vector3 = (c - rm).normalized()
		var a: Vector3 = c - away * (wl + 0.8)
		var b: Vector3 = c + away * (wl + 0.8)
		var path: Array = cave.path_points(a, b, false)
		var wet := 0
		for p in path:
			if cave.in_pool(p):
				wet += 1
		ok(path.size() > 0 and wet == 0, "the route from one side of the pool to the other keeps out of the water (%d wet points of %d)" % [wet, path.size()])
		# speed: prey walking the same distance in a pool and out of it
		if prey != null:
			prey.set_physics_process(false)
			prey._path = []
			prey.global_position = c + Vector3(-0.3, 0, 0)
			var p0: Vector3 = prey.global_position
			prey._path = [c + Vector3(5.0, 0, 0)]
			prey._path_goal = c + Vector3(5.0, 0, 0)
			prey._follow_nav_path(c + Vector3(5.0, 0, 0), 2.0, 0.25)
			var wet_d: float = p0.distance_to(prey.global_position)
			var dry_start: Vector3 = c + Vector3(wl + 1.0, 0, 0)
			prey.global_position = dry_start
			prey._path = [dry_start + Vector3(5.0, 0, 0)]
			prey._path_goal = dry_start + Vector3(5.0, 0, 0)
			prey._follow_nav_path(dry_start + Vector3(5.0, 0, 0), 2.0, 0.25)
			var dry_d: float = dry_start.distance_to(prey.global_position)
			ok(wet_d < dry_d * 0.75, "prey are slowed in water (%.2f m against %.2f m in the same time)" % [wet_d, dry_d])
			seen.clear()
			prey.global_position = c
			prey._tick("prey_step", 1.0)
			ok(seen.any(func(e): return e[0] == SE.Faction.PREY and e[1] == SE.Signature.WATER and e[2] == SE.Type.STEP), "a wading prey makes a water step sound")
			seen.clear()
			prey.global_position = c + Vector3(wl + 2.0, 0, 0)
			prey._tick("prey_step", 1.0)
			ok(seen.any(func(e): return e[0] == SE.Faction.PREY and e[1] == SE.Signature.SMALL_QUICK), "and an ordinary step out of the water")
		if pred != null:
			pred.set_physics_process(false)
			seen.clear()
			pred.global_position = c
			pred._step_sound("predator_walk", 2.0)
			ok(seen.any(func(e): return e[0] == SE.Faction.PREDATOR and e[1] == SE.Signature.WATER), "a wading predator makes a water step sound")
			pred._path = []
			pred.global_position = c + Vector3(-0.3, 0, 0)
			var q0: Vector3 = pred.global_position
			pred._move_to(c + Vector3(6.0, 0, 0), 2.0, 0.25)
			ok(q0.distance_to(pred.global_position) < 2.0 * 0.25 * 0.95, "the predator is slowed in water (%.2f m)" % q0.distance_to(pred.global_position))
		var r: Dictionary = T.radii
		ok(r["predator_wade"].x > r["predator_walk"].x and r["predator_wade"].y < r["predator_walk"].y, "predator wading carries further in the air, less through the ground")
		step = 1
		t = 0.0
	elif step == 1:
		print("CREATUREWATER DONE failed=%d" % failed)
		get_tree().quit(1 if failed > 0 else 0)
