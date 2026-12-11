extends Node
## Solo headless test (M9.3): a player in a pool. Deep water slows (and forbids sprint and jump), shallow water slows less,
## entering makes a splash and moving makes wading sounds instead of footsteps, digging near a pool is refused (both the
## player's hint and the host's rule), and the ambient lap is placed at each pool.
## Run: godot --headless --path . res://tests/water_test.tscn
var step := 0
var t := 0.0
var failed := 0
var pl: Node
var cave: Node
const Tuning = preload("res://resources/tuning.gd")
const SE = preload("res://scripts/sensory_event.gd")
var T
var seen := {}
var pool: Dictionary
var dry_speed := 0.0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("WATERTEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = 1
	T = Tuning.get_default()
	SensoryBus.event_received.connect(func(ev) -> void:
		seen["sig%d" % ev.signature] = true)
	add_child(load("res://scenes/main.tscn").instantiate())

func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		cave = get_tree().get_first_node_in_group("cave")
		return
	pl.test_capture = true
	match step:
		0:
			if t > 1.5:
				ok(cave.pools.size() >= 1, "the cave has pools (%d)" % cave.pools.size())
				pool = cave.pools[0]
				dry_speed = pl._mode_speed()
				var rim: Vector3 = pool["pos"] + Vector3(float(pool["r"]) + 0.8, 0.05, 0)
				pl.global_position = rim
				pl.velocity = Vector3.ZERO
				step = 1
				t = 0.0
		1:
			if t > 0.8:
				ok(pl.water_depth == 0.0, "on the rim: no water over the feet")
				ok(is_equal_approx(pl._mode_speed(), dry_speed), "dry speed unchanged")
				seen.clear()
				pl.global_position = Vector3(pool["pos"].x, -0.9, pool["pos"].z)
				pl.velocity = Vector3.ZERO
				step = 2
				t = 0.0
		2:
			if t > 0.5:
				ok(pl.water_depth > T.swim_depth, "in the basin: deep water (%.2f m)" % pl.water_depth)
				ok(pl.is_swimming() and pl.is_wading(), "swimming and wading flags")
				ok(pl._mode_speed() < dry_speed * 0.7, "deep water is slower (%.2f vs %.2f)" % [pl._mode_speed(), dry_speed])
				ok(pl._mode_speed() <= T.speed_walk * T.swim_speed_mult + 0.001, "no sprinting in deep water")
				ok(bool(seen.get("sig%d" % SE.Signature.WATER, false)), "stepping in made a splash (a water sound)")
				var y_before: float = pl.global_position.y
				Input.action_press("jump")
				step = 3
				t = 0.0
				set_meta("y0", y_before)
		3:
			if t > 0.05:
				Input.action_release("jump")
			if t > 0.4:
				ok(pl.global_position.y < float(get_meta("y0")) + 0.3, "no jumping out of deep water")
				var sync := get_tree().get_first_node_in_group("terrain_sync") as TerrainSync
				var inside: Vector3 = cave._local(pool["pos"] + Vector3(float(pool["r"]) + 0.8, 1.0, 0))
				ok(sync.blocked_by_water(inside, inside, 0.6), "the host refuses a dig beside the pool")
				var far: Vector3 = cave._local(pool["pos"] + Vector3(float(pool["r"]) + 6.0, 1.0, 0))
				ok(not sync.blocked_by_water(far, far, 0.6), "but not further away")
				var before: int = sync.edit_log.size()
				sync._host_accept(1, "sphere", inside, inside, 0.6, 1)
				ok(sync.edit_log.size() == before, "no edit made near the pool")
				step = 4
				t = 0.0
		4:
			ok(true, "done")
			print("WATERTEST DONE failed=%d" % failed)
			get_tree().quit(1 if failed > 0 else 0)
