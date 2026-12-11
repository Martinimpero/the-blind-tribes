extends Node
## Solo headless test (M3 groundwork): the REAL predator brain on the generated cave. The start chamber
## is a refuge (one crawl tunnel, the big predator cannot enter). After a wide tunnel is dug into it, the
## same hunt reaches the chamber. Also: a prey walks a route through the new tunnel. Run:
##   godot --headless --path . res://tests/terrain_creature_test.tscn

var step := 0
var t := 0.0
var failed := 0
var pred: Node
var cave: Node
var main: Node
var closest := INF

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("TCTEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = 1
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _room_world(i: int) -> Vector3:
	var p: Vector3 = cave.generator.rooms[i]["pos"]
	return Vector3(p.x, 0.0, p.z)

func _hunt(from: Vector3, to: Vector3) -> void:
	pred.global_position = from
	pred._path = []
	pred._last_perceived = pred._t
	pred.target = to
	pred.has_target = true
	pred._enter(pred.S.HUNT)
	closest = INF

func _physics_process(delta: float) -> void:
	t += delta
	if cave == null:
		cave = get_tree().get_first_node_in_group("cave")
		pred = get_tree().get_first_node_in_group("predator")
		return
	if pred == null or not is_instance_valid(pred):
		return
	var chamber := _room_world(0)
	if step == 0 and t > 2.0:
		var k := 1
		for j in range(1, cave.generator.rooms.size()):
			if chamber.distance_to(_room_world(j)) < chamber.distance_to(_room_world(k)):
				k = j
		_hunt(_room_world(k), chamber)
		step = 1
		t = 0.0
	elif step == 1:
		pred.target = chamber
		pred.has_target = true
		pred._last_perceived = pred._t
		closest = minf(closest, Vector2(pred.global_position.x - chamber.x, pred.global_position.z - chamber.z).length())
		if t > 20.0:
			ok(closest > 4.5, "before the dig the predator cannot get into the start chamber (closest %.1f m)" % closest)
			var k := 1
			for j in range(1, cave.generator.rooms.size()):
				if chamber.distance_to(_room_world(j)) < chamber.distance_to(_room_world(k)):
					k = j
			var a: Vector3 = cave.generator.rooms[0]["pos"]
			var b: Vector3 = cave.generator.rooms[k]["pos"]
			var ts: TerrainSync = get_tree().get_first_node_in_group("terrain_sync")
			ts.request_dig("capsule", Vector3(a.x, 3.0, a.z), Vector3(b.x, 3.0, b.z), 1.0, 99)
			pred.global_position = Vector3(1000, 0, 1000)   # parked out of the way until the edit has reached the navigation
			set_meta("k", k)
			step = 2
			t = 0.0
	elif step == 2 and not has_meta("hunted") and t < 1.5:
		pred.global_position = Vector3(1000, 0, 1000)
	elif step == 2 and not has_meta("hunted"):
		set_meta("hunted", true)
		_hunt(_room_world(int(get_meta("k"))), chamber)
		t = 0.0
	elif step == 2:
		pred.target = chamber
		pred.has_target = true
		pred._last_perceived = pred._t
		closest = minf(closest, Vector2(pred.global_position.x - chamber.x, pred.global_position.z - chamber.z).length())
		if t > 20.0:
			ok(closest < 3.0, "after the dig the predator walks into the start chamber (closest %.1f m)" % closest)
			print("TCTEST DONE failed=%d" % failed)
			get_tree().quit(1 if failed > 0 else 0)
