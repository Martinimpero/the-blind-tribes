extends Node
## Solo headless test (M9): throwable stones. A pouch of stones with a cooldown and a slow refill; a stone flies an arc,
## clacks where it lands (a weaker second clack after one bounce), plops in water; the predator walks over to look but is
## not made suspicious and is not drawn away from a hunt; nothing else reacts.
## Run: godot --headless --path . res://tests/stone_test.tscn
const Tuning = preload("res://resources/tuning.gd")
const SE = preload("res://scripts/sensory_event.gd")
var t := 0.0
var step := 0
var failed := 0
var cave: Node
var pred: Node
var player: Node3D
var T
var seen: Array = []
var stones: Array = []

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("STONETEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = 1
	T = Tuning.get_default()
	SensoryBus.event_received.connect(func(ev) -> void:
		if ev.type == SE.Type.STONE:
			seen.append(ev))
	add_child(load("res://scenes/main.tscn").instantiate())

func _physics_process(delta: float) -> void:
	t += delta
	if cave == null:
		cave = get_tree().get_first_node_in_group("cave")
		pred = get_tree().get_first_node_in_group("predator")
		player = SensoryBus.entities.get(1)
		return
	if step == 0 and t > 2.0:
		ok(SensoryBus.stones_left(1) == T.stone_pouch, "the pouch starts full (%d)" % SensoryBus.stones_left(1))
		var ear: Vector3 = player.global_position + Vector3.UP * 1.2
		var dir := Vector3(1, 0.2, 0)
		var s1 = SensoryBus._host_throw(1, ear, dir)
		ok(s1 != null, "a throw launches a stone")
		stones.append(s1)
		ok(SensoryBus._host_throw(1, ear, dir) == null, "a second throw at once is refused (cooldown)")
		ok(SensoryBus._host_throw(1, ear + Vector3(20, 0, 0), dir) == null, "a throw from far away from the thrower is refused")
		SensoryBus._ready_at.clear()
		ok(SensoryBus._host_throw(1, ear, Vector3(0, 0.3, 1)) != null, "after the cooldown another can be thrown")
		SensoryBus._ready_at.clear()
		ok(SensoryBus._host_throw(1, ear, Vector3(0, 0.3, -1)) != null, "a third")
		SensoryBus._ready_at.clear()
		ok(SensoryBus._host_throw(1, ear, dir) == null and SensoryBus.stones_left(1) == 0, "an empty pouch refuses")
		SensoryBus._pouch[1]["next"] = SensoryBus.now() - 1.0
		ok(SensoryBus.stones_left(1) == 1, "one stone is found again after the refill time")
		step = 1
		t = 0.0
	elif step == 1 and t > 5.0:
		ok(seen.size() >= 3, "the stones landed and made sound events (%d)" % seen.size())
		var bad := 0
		for ev in seen:
			if ev.faction != SE.Faction.WORLD or ev.source_id != 0:
				bad += 1
		ok(bad == 0, "a landing belongs to nobody (world faction, no source)")
		var full: float = (T.radii["stone_impact"] as Vector2).x
		var n_full := 0
		var n_half := 0
		for ev in seen:
			if is_equal_approx(ev.air_radius, full):
				n_full += 1
			elif is_equal_approx(ev.air_radius, full * T.stone_second_clack):
				n_half += 1
		ok(n_full >= 3 and n_half >= 1, "a landing has the tuned radius (%d) and a bounce a weaker second clack (%d)" % [n_full, n_half])
		ok(is_instance_valid(stones[0]) == false or stones[0].landings >= 1, "the stone stopped after landing")
		# water: a stone dropped into a pool plops
		var pool: Dictionary = cave.pools[0]
		var c: Vector3 = pool["pos"]
		seen.clear()
		SensoryBus._pouch[1] = {"n": 3, "next": SensoryBus.now() + 100.0}
		SensoryBus._ready_at.clear()
		var s = SensoryBus._host_throw(1, player.global_position + Vector3.UP * 1.2, Vector3.DOWN)    # to prove a straight-down throw lands near the thrower
		ok(s != null, "a stone thrown straight down")
		# and a stone placed above the pool centre
		var w = load("res://scripts/thrown_stone.gd").launch(self, c + Vector3(0, 1.5, 0), Vector3.DOWN, 1)
		stones.append(w)
		step = 2
		t = 0.0
	elif step == 2 and t > 2.5:
		ok(seen.any(func(ev): return ev.variant == 1 and ev.signature == SE.Signature.WATER), "a stone in a pool makes a plop (water sound)")
		ok(seen.any(func(ev): return ev.variant == 0), "and one on dry rock makes a clack")
		# the predator: lured, no suspicion
		pred.set_physics_process(false)
		pred.global_position = pred.global_position
		pred._enter(pred.S.PATROL)
		pred.suspicion = 0.0
		seen.clear()
		var near: Vector3 = pred.global_position + Vector3(3.0, 0, 0)
		SensoryBus.emit_preset("stone_impact", near, 0)
		ok(pred.state == pred.S.INVESTIGATE, "the predator goes to look at a clack near it (state %d)" % pred.state)
		ok(pred.has_target and Vector2(pred.target.x - near.x, pred.target.z - near.z).length() < 4.0, "its target is the sound")
		ok(pred.suspicion == 0.0, "a stone raises no suspicion")
		pred._enter(pred.S.HUNT)
		var tgt: Vector3 = pred.target
		SensoryBus.emit_preset("stone_impact", pred.global_position + Vector3(-3.0, 0, 0), 0)
		ok(pred.state == pred.S.HUNT and pred.target == tgt, "a hunting predator is not drawn away")
		pred._enter(pred.S.PATROL)
		SensoryBus.emit_preset("stone_impact", pred.global_position + Vector3(120.0, 0, 0), 0)
		ok(pred.state == pred.S.PATROL, "a clack far beyond hearing changes nothing")
		step = 3
		t = 0.0
	elif step == 3:
		print("STONETEST DONE failed=%d" % failed)
		get_tree().quit(1 if failed > 0 else 0)
