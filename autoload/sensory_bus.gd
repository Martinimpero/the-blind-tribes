extends Node
## Autoload. The host creates every sensory event, delivers it to its own listeners
## (AI brains, its player perception) and broadcasts it to clients (Spec B, L).
## Events are never stored after delivery.

const SE = preload("res://scripts/sensory_event.gd")
const Tuning = preload("res://resources/tuning.gd")
const Propagation = preload("res://scripts/propagation.gd")

## Fired on every peer for every event: on the host at creation, on clients at receipt.
signal event_received(ev)

## entity id -> Node3D (players, prey, predator, scripted emitters).
## Entities expose: faction, size_class, signature (and optionally get_ear_position()).
var entities: Dictionary = {}

var _next_event_id: int = 1
var _next_entity_id: int = 10  # 1 and 2 are reserved for the two players (same on every peer)
var _ready_at: Dictionary = {}

## Forget the previous session; both peers call this when the world is built, so entity
## ids (10, 11, ...) stay identical on every peer.
func reset() -> void:
	entities.clear()
	_next_event_id = 1
	_next_entity_id = 10
	_ready_at.clear()
	_predicted.clear()

func now() -> float:
	return Time.get_ticks_msec() / 1000.0

func register_entity(node: Node3D) -> int:
	var id := _next_entity_id
	_next_entity_id += 1
	entities[id] = node
	return id

## Players use fixed ids so every peer agrees on who a source_id is.
func register_entity_at(id: int, node: Node3D) -> int:
	entities[id] = node
	return id

## Only removes the entry if it still belongs to `node`: after a session restart the old
## world's nodes are freed late and must not erase the new world's entities.
func unregister_entity(id: int, node: Node = null) -> void:
	if node == null or entities.get(id) == node:
		entities.erase(id)

## Host only. Creates, delivers and broadcasts one event from a named preset.
func emit_preset(preset: String, origin: Vector3, source_id: int, radius_mult: float = 1.0) -> RefCounted:
	if not multiplayer.is_server():
		return null
	var T := Tuning.get_default() as Tuning
	var p: Array = SE.PRESETS[preset]
	var r: Vector2 = T.radii[preset]
	var ev = SE.new()
	ev.type = p[0]
	ev.faction = p[1]
	ev.signature = p[2]
	ev.size_class = p[3]
	ev.variant = p[4]
	if preset.begins_with("player_wade_"):
		ev.mode = preset.trim_prefix("player_wade_")     # a wade is a creep, walk or run in water
	elif preset == "player_splash":
		ev.mode = "run"
	elif preset.begins_with("player_"):
		ev.mode = preset.trim_prefix("player_")
	elif preset == "carry_drag":
		ev.mode = "carry"
	elif preset == "push_drag":
		ev.mode = "push"
	ev.origin = origin
	ev.source_id = source_id
	ev.air_radius = r.x * radius_mult
	ev.ground_radius = r.y * radius_mult
	_publish(ev)
	return ev

## Any peer. Pulses, tribe calls, pounce and dodge are requests the host validates (Spec L).
func request_action(entity_id: int, action: String) -> void:
	if multiplayer.is_server():
		_host_action(entity_id, action)
	else:
		if action == "click" or action == "call":
			_predict_pulse(entity_id, action == "click")
		NetSession.later(func() -> void:
			if NetSession.has_remote_peer():
				_rpc_action.rpc_id(1, entity_id, action))

@rpc("any_peer", "call_remote", "reliable")
func _rpc_action(entity_id: int, action: String) -> void:
	if multiplayer.is_server():
		_host_action(entity_id, action)

func _host_action(entity_id: int, action: String) -> void:
	var ent: Node3D = entities.get(entity_id)
	if ent == null or not is_instance_valid(ent):
		return
	var T := Tuning.get_default() as Tuning
	var t := now()
	var key := "%d:%s" % [entity_id, action]
	if t < float(_ready_at.get(key, 0.0)):
		return
	match action:
		"click":
			_ready_at[key] = t + T.click_recovery
			_emit_pulse(ent, entity_id, true)
		"call":
			_ready_at[key] = t + T.call_recovery
			_emit_pulse(ent, entity_id, false)
		"tribe_here", "tribe_danger":
			_ready_at[key] = t + T.tribe_call_cooldown
			emit_preset(action, ent.global_position, entity_id)
		"pounce":
			_ready_at[key] = t + T.pounce_cooldown
			emit_preset("pounce", ent.global_position, entity_id)
		"melee":
			_ready_at[key] = t + 0.6
			emit_preset("melee", ent.global_position, entity_id)
		"dodge":
			_ready_at[key] = t + T.dodge_cooldown
			emit_preset("dodge", ent.global_position, entity_id)
		"dig_earth", "dig_sediment", "dig_rock", "dig_fail":
			_ready_at[key] = t + (0.7 if action == "dig_fail" else 0.25)
			emit_preset("player_" + action, ent.global_position, entity_id)

## Client: show the player's own click or call at once instead of waiting a round trip. The
## host stays authoritative; its echo of this pulse is dropped in _rx_event (reconciled).
var _predicted: Array = []   # [{click: bool, t: float}]

func _predict_pulse(id: int, click: bool) -> void:
	var ent: Node3D = entities.get(id)
	if ent == null or not is_instance_valid(ent) or ent.get("is_local") != true:
		return
	var T := Tuning.get_default() as Tuning
	var t := now()
	var key := "%d:%s" % [id, "click" if click else "call"]
	if t < float(_ready_at.get(key, 0.0)):
		return
	_ready_at[key] = t + (T.click_recovery if click else T.call_recovery)
	var ev = _build_pulse(ent, id, click)
	ev.time = t
	_predicted.append({"click": click, "t": t})
	event_received.emit(ev)

func _emit_pulse(ent: Node3D, id: int, click: bool) -> void:
	_publish(_build_pulse(ent, id, click))

func _build_pulse(ent: Node3D, id: int, click: bool) -> RefCounted:
	var T := Tuning.get_default() as Tuning
	var ev = SE.new()
	var preset := "click" if click else "call"
	ev.type = SE.Type.CLICK if click else SE.Type.CALL
	ev.faction = SE.Faction.TRIBE
	ev.signature = SE.Signature.TRIBE_RHYTHM
	ev.size_class = SE.Size.M
	ev.source_id = id
	ev.air_radius = (T.radii[preset] as Vector2).x
	ev.exact_position = true
	ev.reveal_radius = T.click_reveal_radius if click else T.call_reveal_radius
	ev.pulse_fade = T.click_fade if click else T.call_fade
	var origin: Vector3 = ent.global_position + Vector3.UP * 0.3
	if ent.has_method("get_ear_position"):
		origin = ent.get_ear_position()
	ev.origin = origin
	for eid in entities:
		if eid == id:
			continue
		var e: Node3D = entities[eid]
		if not is_instance_valid(e):
			continue
		var d := origin.distance_to(e.global_position)
		if d > ev.reveal_radius:
			continue
		if e.get("faction") == SE.Faction.TRIBE:
			ev.reveal_receivers.append(eid)
		if e.get("faction") == SE.Faction.WORLD:
			continue
		if Propagation.has_los(origin, e.global_position + Vector3.UP * 0.3):
			ev.revealed.append({
				"id": eid,
				"faction": e.get("faction"),
				"color": e.get("marker_color"),
				"pos": e.global_position,
				"size": e.get("size_class"),
				"sig": e.get("signature"),
			})
	ev.reveal_receivers.append(id)
	return ev

func _publish(ev) -> void:
	ev.id = _next_event_id
	_next_event_id += 1
	ev.time = now()
	event_received.emit(ev)
	if NetSession.has_remote_peer():
		var d: Dictionary = ev.to_dict()
		NetSession.later(func() -> void:
			if NetSession.has_remote_peer():
				_rx_event.rpc(d))

@rpc("authority", "call_remote", "reliable")
func _rx_event(d: Dictionary) -> void:
	var ev = SE.new()
	ev.fill(d)
	if ev.is_pulse():
		var own = entities.get(ev.source_id)
		if own != null and is_instance_valid(own) and own.get("is_local") == true:
			var now_t := now()
			_predicted = _predicted.filter(func(p: Dictionary) -> bool: return now_t - float(p["t"]) < 3.0)
			for i in _predicted.size():
				if _predicted[i]["click"] == (ev.type == SE.Type.CLICK):
					_predicted.remove_at(i)
					return  # the host's echo of a pulse we already showed
	event_received.emit(ev)
