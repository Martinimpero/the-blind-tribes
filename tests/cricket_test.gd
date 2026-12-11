extends Node
## Solo headless test (M9.2): ambient crickets. They exist, sit on open ground away from the start chamber,
## chirp as ordinary AMBIENT events (with their own sound), hop between spots, fall silent when something
## loud happens near them (a tribe member running, the predator), start again afterwards, and neither the
## predator nor the prey react to them. Run: godot --headless --path . res://tests/cricket_test.tscn
const SE = preload("res://scripts/sensory_event.gd")
const SoundBank = preload("res://scripts/sound_bank.gd")
const Tuning = preload("res://resources/tuning.gd")
var t := 0.0
var step := 0
var failed := 0
var pl: Node
var pred: Node
var cave: Node
var T: Tuning
var chirp_events: Array = []     # origins
var target: Node3D
var start_pos := Vector3.ZERO

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("CRICKETTEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = 1
	T = Tuning.get_default() as Tuning
	T.cricket_chirp_min_s = 0.4
	T.cricket_chirp_max_s = 0.8
	T.cricket_hop_min_s = 2.0
	T.cricket_hop_max_s = 3.0
	T.cricket_silence_s = 4.0
	T.cricket_silence_predator_s = 6.0
	add_child(load("res://scenes/main.tscn").instantiate())
	SensoryBus.event_received.connect(func(ev) -> void:
		if ev.type == SE.Type.AMBIENT and ev.signature == SE.Signature.CRICKET:
			chirp_events.append(ev.origin))

func _chirps_near(p: Vector3, since: int) -> int:
	var n := 0
	for i in range(since, chirp_events.size()):
		if Vector2(chirp_events[i].x - p.x, chirp_events[i].z - p.z).length() < 1.0:
			n += 1
	return n

func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		pred = get_tree().get_first_node_in_group("predator")
		cave = get_tree().get_first_node_in_group("cave")
		return
	var crickets := get_tree().get_nodes_in_group("cricket")
	match step:
		0:
			if t < 1.0:
				return
			# the real predator would walk by and hush crickets at random: park it far away until step 4
			pred.set_physics_process(false)
			pred.global_position = pl.global_position + Vector3(0, 0, 80.0)
			ok(crickets.size() == T.cricket_count, "%d crickets in the cave (%d)" % [T.cricket_count, crickets.size()])
			var bad := 0
			for c in crickets:
				var cell: Vector2i = cave.world_to_cell(c.global_position)
				if not cave.is_open(cell.x, cell.y) or cave.in_start_chamber(c.global_position):
					bad += 1
			ok(bad == 0, "all on open ground outside the start chamber (%d not)" % bad)
			var ev := SE.new()
			ev.type = SE.Type.AMBIENT
			ev.signature = SE.Signature.CRICKET
			var s := SoundBank.stream_for(ev)
			ok(s == SoundBank.get_stream("cricket") and s != SoundBank.get_stream("drip") and s.data.size() > 1000, "the chirp has its own sound")
			ok(float(T.radii["ambient_cricket"].y) == 0.0 and float(T.radii["ambient_cricket"].x) > 0.0, "chirps carry through the air only")
			step = 1
			t = 0.0
		1:
			if t > 6.0:
				ok(chirp_events.size() >= 10, "calm crickets chirp as ordinary events (%d in 6 s)" % chirp_events.size())
				step = 2
				t = 0.0
				target = crickets[0]
				start_pos = target.global_position
		2:
			# a tribe member runs next to one cricket: it goes quiet, the others far away carry on
			if t > 0.1 and not has_meta("hushed"):
				set_meta("hushed", true)
				pl.global_position = target.global_position + Vector3(1.0, 0.0, 0.0)
				var far_chirps_before := chirp_events.size()
				set_meta("mark", far_chirps_before)
				SensoryBus.emit_preset("player_run", pl.global_position, pl.entity_id)
				set_meta("c0", target.chirps)
				for c in crickets:
					c.set_meta("c0", c.chirps)
			if t > 3.0:
				var since: int = get_meta("mark")
				ok(target.is_silent(), "the cricket next to a running player is silent")
				ok(target.chirps == int(get_meta("c0")), "and does not chirp while hushed (%d chirps)" % (target.chirps - int(get_meta("c0"))))
				var others := 0
				for c in crickets:
					if c != target and Vector2(c.global_position.x - pl.global_position.x, c.global_position.z - pl.global_position.z).length() > 12.0:
						others += c.chirps - int(c.get_meta("c0", c.chirps))
				ok(others >= 2, "crickets farther away carry on chirping (%d chirps in 3 s)" % others)
				set_meta("c1", target.chirps)
				step = 3
				t = 0.0
		3:
			if t > 4.5:
				ok(not target.is_silent(), "it chirps again after the silence")
				var n: int = target.chirps - int(get_meta("c1"))
				ok(n >= 1, "and does (%d chirps)" % n)
				step = 4
				t = 0.0
		4:
			# the predator walking near: a longer silence, and the predator itself ignores the chirps
			if pred == null:
				ok(false, "predator found")
				_done()
				return
			pl.global_position = cave.get_node("deposit").global_position + Vector3(0, 0.05, 0)    # far from the cricket: no tribe noise near the predator
			pred.global_position = target.global_position + Vector3(2.5, 0, 0)
			SensoryBus.emit_preset("predator_walk", pred.global_position, pred.entity_id)
			set_meta("p_before", pred._last_perceived)
			step = 5
			t = 0.0
		5:
			if t > 0.3:
				ok(target.is_silent() and target.silent_until - Time.get_ticks_msec() / 1000.0 > 4.5, "a predator close by silences it for longer")
				SensoryBus.emit_preset("ambient_cricket", pred.global_position + Vector3(1, 0, 0), 0)
				step = 6
				t = 0.0
		6:
			if t > 0.3:
				ok(pred._last_perceived == get_meta("p_before"), "the predator does not react to chirps (no special case)")
				var prey_state_ok := true
				for p in get_tree().get_nodes_in_group("prey"):
					if p.state != 0 and p.state != 1:
						prey_state_ok = false
				ok(prey_state_ok, "nor do the prey")
				pred.global_position = pl.global_position + Vector3(0, 0, 60.0)
				step = 7
				t = 0.0
				for c in crickets:
					c.set_meta("home", c.global_position)
		7:
			if t > 20.0:
				var hopped := 0
				for c in crickets:
					if c.global_position.distance_to(c.get_meta("home", c.global_position)) > 1.0:
						hopped += 1
				ok(hopped >= 1, "crickets hop between spots (%d of %d moved more than 1 m in 20 s)" % [hopped, crickets.size()])
				var bad := 0
				for c in crickets:
					var cell: Vector2i = cave.world_to_cell(c.global_position)
					if not cave.is_open(cell.x, cell.y):
						bad += 1
				ok(bad == 0, "and are still on open ground afterwards (%d not)" % bad)
				_done()

func _done() -> void:
	print("CRICKETTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
