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
		var lo := 80 if NetSession.simulated_latency_ms >= 100 else 0
		check("click echo returns with the simulated round trip", _echo_ms >= lo and _echo_ms < 600, "%d ms (sim %d ms)" % [_echo_ms, NetSession.simulated_latency_ms])
		_p.global_position += Vector3(15, 0, 0)   # speed hack: should be rejected
	if _at(5.0):
		check("host rejects the teleport and snaps us back", _p.global_position.distance_to(_pos_strafed) < 2.0, str(_p.global_position.distance_to(_pos_strafed)))
	if _at(6.0):
		var pred := get_tree().get_first_node_in_group("predator")
		check("predator position replicates", pred != null and pred.global_position.distance_to(_pred0) > 0.5)
		check("snapshots arrive", NetSync.snapshots_received > 20, str(NetSync.snapshots_received))
		check("prey exist on the client", get_tree().get_nodes_in_group("prey").size() == 3)
	if _at(8.5):
		check("host-decided injuries reach the client", _p.downed and _p.health.state == _p.health.State.DOWNED, _p.health.state_name())
	if _at(9.5):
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
	if _at(6.5):
		puppet.take_hit(null)
		puppet.take_hit(null)
	if _at(9.0):
		check("host: puppet is downed", puppet.health.state == puppet.health.State.DOWNED)
	if _at(10.5):
		_finish()

func _finish() -> void:
	print("NETTEST DONE [%s] failed=%d" % [role, _failed])
	get_tree().quit(1 if _failed > 0 else 0)
