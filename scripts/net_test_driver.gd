extends Node
## Scripted two-instance test (run by tests/run_net_test.ps1). The client drives its own
## player as if keys were held; both sides assert what they should see and print
## "NETTEST PASS|FAIL <name>". Exit code is 1 if any check failed.

const SE = preload("res://scripts/sensory_event.gd")

var role: String = "host"
var _t: float = 0.0
var _failed: int = 0
var _step: int = 0
var _p: Node
var _pos0: Vector3
var _pos_strafed: Vector3
var _pred0: Vector3
var _click_sent_ms: int = 0
var _echo_ms: int = -1
var _clicks_seen: int = 0
var _test_prey: Node3D = null
var _food_count0: int = 0
var _carry_to_deposit: bool = false

func _chamber_count() -> int:
	var ch := get_tree().get_first_node_in_group("chamber")
	return ch.count if ch != null else -1

func _ready() -> void:
	role = NetSession.mode
	SensoryBus.event_received.connect(func(ev) -> void:
		if ev.type == SE.Type.CLICK and ev.source_id == 2:
			_clicks_seen += 1
			if _echo_ms < 0 and _click_sent_ms > 0:
				_echo_ms = Time.get_ticks_msec() - _click_sent_ms)

func check(name: String, ok: bool, detail: String = "") -> void:
	print("NETTEST %s [%s] %s %s" % ["PASS" if ok else "FAIL", role, name, detail])
	if not ok:
		_failed += 1

func _puppet_or_local() -> Node:
	return get_tree().get_first_node_in_group("players") if role == "client" else SensoryBus.entities.get(2)

func _physics_process(delta: float) -> void:
	if role == "host" and not SensoryBus.entities.has(2):
		return  # the timeline starts when the client has joined
	_t += delta
	if role == "client":
		_client()
	else:
		_host()

func _at(t: float) -> bool:
	if _t >= t and _step_t < t:
		_step_t = t
		return true
	return false
var _step_t: float = -1.0

func _client() -> void:
	if _p == null:
		_p = SensoryBus.entities.get(2)
		_pos0 = _p.global_position
		var pred := get_tree().get_first_node_in_group("predator")
		_pred0 = pred.global_position if pred != null else Vector3.ZERO
		_p.test_drive = true
		_p.test_dir = Vector2(1, 0)
	if _at(1.5):
		_p.test_dir = Vector2.ZERO
		check("client predicts its own movement", _p.global_position.distance_to(_pos0) >= 1.0, str(_p.global_position.distance_to(_pos0)))
		_pos_strafed = _p.global_position
	if _at(2.0):
		_click_sent_ms = Time.get_ticks_msec()
		SensoryBus.request_action(2, "click")
	if _at(3.0):
		check("own click shows at once (predicted), not a round trip later", _echo_ms >= 0 and _echo_ms < 60, "%d ms (sim round trip %d ms)" % [_echo_ms, NetSession.simulated_latency_ms])
		check("... and the host echo is reconciled, not shown twice", _clicks_seen == 1, str(_clicks_seen))
		_p.global_position += Vector3(15, 0, 0)   # speed hack: should be rejected
	if _at(5.0):
		check("host rejects the teleport and snaps us back", _p.global_position.distance_to(_pos_strafed) < 2.0, str(_p.global_position.distance_to(_pos_strafed)))
	if _at(5.2):
		_pos_strafed = _p.global_position
		_p.global_position += Vector3(0.9, 0, 0)  # a small step that crosses the chamber wall
	if _at(5.9):
		check("host rejects a step through a wall and snaps us back", _p.global_position.distance_to(_pos_strafed) < 0.5, str(_p.global_position.distance_to(_pos_strafed)))
	if _at(6.0):
		var pred := get_tree().get_first_node_in_group("predator")
		check("predator position replicates", pred != null and pred.global_position.distance_to(_pred0) > 0.5)
		check("snapshots arrive", NetSync.snapshots_received > 20, str(NetSync.snapshots_received))
		check("prey exist on the client", get_tree().get_nodes_in_group("prey").size() == 3)
	if _at(8.5):
		check("host-decided injuries reach the client", _p.downed and _p.health.state == _p.health.State.DOWNED, _p.health.state_name())
	# Phase B: the client rescues the host's downed player (host downs itself at 11.0).
	if _at(11.5):
		_p.test_interact = true
	if _at(17.0):
		var p1: Node = SensoryBus.entities.get(1)
		check("rescue reaches the client: teammate is Injured again", p1.health.state == p1.health.State.INJURED, p1.health.state_name())
		_p.test_interact = false
		_food_count0 = _chamber_count()
	# Phase C: pick up the carcass the host drops next to us, carry it to the deposit.
	if _at(18.0):
		_p.test_interact = true
	if _at(18.3):
		_p.test_interact = false
	if _at(20.0):
		check("pickup: client sees itself carrying", _p.carrying)
		_carry_to_deposit = true
	if _carry_to_deposit:
		var c: Vector3 = get_tree().get_first_node_in_group("cave").get_node("deposit").global_position
		var d := Vector2(c.x - _p.global_position.x, c.z - _p.global_position.z)
		_p.test_dir = d.normalized() if d.length() > 1.5 else Vector2.ZERO
	if _at(27.0):
		_carry_to_deposit = false
		check("deposit counted on the client's HUD", _chamber_count() == _food_count0 + 1, "%d -> %d" % [_food_count0, _chamber_count()])
		check("carcass is gone on the client", get_tree().get_nodes_in_group("food").is_empty())
		check("client no longer carrying", not _p.carrying)
	# Phase D: the client pounces on a prey the host placed 1.5 m ahead.
	if _at(28.6):
		_p.test_pounce = true
	if _at(31.8):
		check("client's HUD counts the pounced prey's carcass", _chamber_count() == _food_count0 + 2, str(_chamber_count()))
	# Phase E: the host's predator lunges at the client's player.
	# Phase F (profiling): both players pulse alternately; each peer reports the CPU cost of
	# the pulses it processed (its own, predicted, and its teammate's).
	if _at(35.8):
		check("client in the chamber was not hurt by the adjacent predator (refuge)", not _p.injured and _p.hits == 0, _p.health.state_name())
	# Phase F (profiling): both players pulse alternately; every peer logs the CPU cost of the
	# pulses it processed (its own predicted ones and its teammate's).
	for pt in [38.5, 44.5]:
		if _at(pt):
			SensoryBus.request_action(2, "call")
	for pt in [41.5, 47.5]:
		if _at(pt):
			SensoryBus.request_action(2, "click")
	if _at(50.0):
		_profile_report()
		_finish()

func _host() -> void:
	var puppet: Node = SensoryBus.entities.get(2)
	if _at(0.5):
		_pos0 = puppet.global_position
	if _at(2.5):
		check("host sees the client's player move", puppet.global_position.distance_to(_pos0) >= 1.0, str(puppet.global_position.distance_to(_pos0)))
		_pos_strafed = puppet.global_position
	if _at(3.5):
		check("host received the client's click request", _clicks_seen >= 1, str(_clicks_seen))
	if _at(5.5):
		check("host rejected the speed hack", NetSync.corrections >= 1, str(NetSync.corrections))
		check("... and kept the puppet where it was", puppet.global_position.distance_to(_pos_strafed) < 2.0)
	if _at(6.2):
		check("host: the wall step was rejected as a wall violation", NetSync.wall_rejections >= 1, str(NetSync.wall_rejections))
	if _at(6.5):
		puppet.take_hit(null)
		puppet.take_hit(null)
	if _at(9.0):
		check("host: puppet is downed", puppet.health.state == puppet.health.State.DOWNED)
	if _at(11.0):
		# Phase B setup: reset the client's player, down the host's player right next to it.
		puppet.health.reset()
		var p1: Node = SensoryBus.entities.get(1)
		p1.global_position = puppet.global_position + Vector3(-0.6, 0, 0)  # inside the chamber, not in the wall
		p1.take_hit(null)
		p1.take_hit(null)
	if _at(16.8):
		var p1: Node = SensoryBus.entities.get(1)
		check("host: 4 s of held interact revived the teammate", p1.health.state == p1.health.State.INJURED, p1.health.state_name())
		_food_count0 = _chamber_count()
	if _at(17.6):
		# Phase C setup: a carcass right next to the client's player.
		var f: Node3D = load("res://scripts/food.gd").new()
		f.cave = get_tree().get_first_node_in_group("cave")
		get_parent().add_child(f)
		f.global_position = puppet.global_position + Vector3(0, 0, 0.5)
		NetSync.food_added(f)
	if _at(19.2):
		check("host: client picked up the food", puppet.carrying and puppet.held_food != null)
	if _at(27.0):
		check("host: deposit counted once and food consumed", _chamber_count() == _food_count0 + 1 and get_tree().get_nodes_in_group("food").is_empty(), "%d -> %d" % [_food_count0, _chamber_count()])
	if _at(28.0):
		check("host: carry state cleared", not puppet.carrying)
	if _at(28.2):
		var prey: Node3D = load("res://scripts/prey_brain.gd").new()
		prey.cave = get_tree().get_first_node_in_group("cave")
		prey.static_test = true
		prey.static_pos = puppet.global_position + Vector3(0, 0, -1.5)
		get_parent().add_child(prey)
		_test_prey = prey
	if _at(31.5):
		check("host: client's pounce killed the prey", _test_prey == null or not is_instance_valid(_test_prey) or _test_prey.is_queued_for_deletion())
		check("host: ... the carcass it left was deposited (chamber is next to it)", _chamber_count() == _food_count0 + 2, str(_chamber_count()))
	if _at(32.0):
		for f in get_tree().get_nodes_in_group("food"):
			f.remove_from_group("food")
			f.queue_free()
		var pred: Node3D = get_tree().get_first_node_in_group("predator")
		pred.global_position = puppet.global_position + Vector3(0, 0, -1.0)
		pred._last_perceived = pred._t
		pred.target = puppet.global_position
		pred.has_target = true
		pred._enter(pred.S.HUNT)
	if _at(35.0):
		check("host: the predator at the chamber mouth cannot hurt the player inside", puppet.health.state == puppet.health.State.HEALTHY, puppet.health.state_name())
		var pred: Node3D = get_tree().get_first_node_in_group("predator")
		pred._enter(pred.S.PATROL)
	for pt in [37.0, 43.0]:
		if _at(pt):
			SensoryBus.request_action(1, "click")
	for pt in [40.0, 46.0]:
		if _at(pt):
			SensoryBus.request_action(1, "call")
	if _at(50.5):
		_profile_report()
		_finish()

func _finish() -> void:
	print("NETTEST DONE [%s] failed=%d" % [role, _failed])
	get_tree().quit(1 if _failed > 0 else 0)

func _profile_report() -> void:
	var rend: Node = null
	for n in get_parent().get_children():
		if n.get("pulse_log") != null:
			rend = n
	if rend == null:
		return
	var clicks: Array = []
	var calls: Array = []
	for e in rend.pulse_log:
		(clicks if float(e[0]) < 15.0 else calls).append(float(e[1]))
	var by_src := {}
	for e in rend.pulse_log:
		by_src[int(e[2])] = int(by_src.get(int(e[2]), 0)) + 1
	print("NETTEST PROFILE sources [%s] %s" % [role, by_src])
	print("NETTEST PROFILE [%s] pulses processed: %d clicks (avg %.2f ms, max %.2f), %d calls (avg %.2f ms, max %.2f)" % [
		role, clicks.size(), _avg(clicks), _max(clicks), calls.size(), _avg(calls), _max(calls)])

func _avg(a: Array) -> float:
	var t := 0.0
	for x in a:
		t += float(x)
	return t / maxf(a.size(), 1)

func _max(a: Array) -> float:
	var m := 0.0
	for x in a:
		m = maxf(m, float(x))
	return m
