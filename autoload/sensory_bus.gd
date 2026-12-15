extends Node
## Autoload. The host creates every sensory event, delivers it to its own listeners
## (AI brains, its player perception) and broadcasts it to clients (Spec B, L).
## Events are never stored after delivery.

const SE = preload("res://scripts/sensory_event.gd")
const Tuning = preload("res://resources/tuning.gd")
const Propagation = preload("res://scripts/propagation.gd")
const ThrownStone = preload("res://scripts/thrown_stone.gd")

## Fired on every peer for every event: on the host at creation, on clients at receipt.
signal event_received(ev)

## entity id -> Node3D (players, prey, predator, scripted emitters).
## Entities expose: faction, size_class, signature (and optionally get_ear_position()).
var entities: Dictionary = {}

## Countermeasures (PROVISIONAL numbers, host rules). The hider's screech overwhelms a hunter who can hear it; the hunter's
## stomp (committed wind-up, then a blow into the ground) drops clingers and staggers hiders nearby. Both give the user away.
const SCREECH_COOLDOWN := 25.0
const SCREECH_OVERLOAD_S := 3.5       # how long a hunter who heard it is overwhelmed (white screen, hears nothing)
const STOMP_COOLDOWN := 14.0
const STOMP_WINDUP := 0.8             # the tell: everybody in range hears the plant, the hunter is slowed
const STOMP_RANGE := 14.0
const STAGGER_S := 1.2                # hiders hit by the stomp move at a fraction of their speed and make a noise

## The other countermeasures (PROVISIONAL): action -> {role, cooldown, label}. Slot order = key order (R, V, B, T).
const ROLE_ABILITIES := {"hider": ["screech", "decoy", "burst", "hush"], "hunter": ["stomp", "roar", "listen", "trail", "charge"]}
const ABILITY_KEYS := {"hider": ["2", "3", "4", "5"], "hunter": ["3", "4", "5", "6", "7"]}   # the numbered bar: 1 is the quiet sonar, the hunter's 2 is the strike
const COOLDOWNS := {"screech": 25.0, "stomp": 14.0, "decoy": 10.0, "burst": 30.0, "roar": 18.0, "listen": 10.0, "trail": 20.0, "charge": 22.0, "hush": 20.0}
const ABILITY_LABELS := {"screech": "SCREECH", "stomp": "STOMP", "decoy": "FALSE CALL", "burst": "BURROW", "roar": "ROAR", "listen": "LISTEN", "trail": "TRAIL", "charge": "PURSUIT DIG", "hush": "HUSH"}
## Pursuit dig (PROVISIONAL): the hunter's way through a hider's narrow tunnel. For RAMPAGE_S its claws break through several
## times faster than a hider digs and the tunnel it opens is wide enough for its body; it stays rooted while it digs, plants with
## a tell when it starts, and every bite is much louder. 22 s before the next.
const RAMPAGE_S := 5.0
const RAMPAGE_LOUD := 1.8
const HUNTER_DIG_RADIUS_AI := 0.95    # the hunter's bore, as in player_controller.HUNTER_DIG_RADIUS (kept here for the AI)
## Tunnel collapse (PROVISIONAL): a stomp makes recently dug narrow tunnel sections near the hunter creak, and 1.4 s later they
## fill with loose rubble (soft: a hider digs through it in a bite or two, and the hunter's own claws still tear it open). Never
## within COLLAPSE_SAFE_M of any player when it falls, so nobody is buried: the warning is the creak, the way out is to move.
const COLLAPSE_WARN_S := 1.4
const COLLAPSE_SAFE_M := 3.0
const COLLAPSE_MAX := 3
const COLLAPSE_SPACING := 3.5
const COLLAPSE_MAX_AGE := 90.0
const COLLAPSE_RADIUS := 0.85
## Hush (PROVISIONAL): a hider who keeps absolutely still makes a fifth of the noise for HUSH_S (steps, breath, scrabbling: the
## hunter's ears and the ground sense both). It ends the moment the hider moves or digs, cannot be started while moving, and
## does nothing about sonar, calls or the screech: it is a way to disappear while the hunter is passing, not to travel.
const HUSH_S := 7.0
const HUSH_MULT := 0.2
const HUSH_MOVE_M := 0.5
const DECOY_RANGE := 14.0             # a false call lands up to this far ahead of the hider, at the first wall
const BURST_S := 5.0                  # emergency burrow: digs much faster for this long (and is loud)
const ROAR_RANGE := 10.0              # hiders this close blurt out a call
const LISTEN_S := 4.0                 # ground listening: the hunter cannot move, its ground sense is much sharper
const TRAIL_RANGE := 14.0             # trail investigation: recent digging within this distance of the hunter
const TRAIL_MIN_AGE := 6.0            # younger digging is still heard; the trail shows what was done earlier
const TRAIL_MAX_AGE := 120.0
const TRAIL_JITTER := 1.5             # traces are old: they are shown slightly off

signal trail_shown(points)            # on the hunter's machine: [{pos, age}]

var _hush := {}                       # host: hider id -> {until, anchor}
## Sonar glimpses (round mode): a pulse that bounces off a creature in line of sight shows it for a moment, unless it is completely
## still. "Moving" = it travelled more than SEEN_MOVE_M in the last SEEN_WINDOW_S, or it did something loud and busy (dig, burrow).
const SEEN_WINDOW_S := 0.7
const SEEN_MOVE_M := 0.3
const SEEN_SOLID_S := 0.9             # how long the glimpse follows the creature
const SEEN_GHOST_S := 0.9             # and how long it lingers where it was, fading
var _hist := {}                       # host: entity id -> [{t, pos}] over the last SEEN_WINDOW_S
var _busy_at := {}                    # host: entity id -> clock of its last dig/burrow sound
var _hist_t := 0.0

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_hist_t += delta
	if _hist_t < 0.1:
		return
	_hist_t = 0.0
	var t := now()
	for eid in entities:
		var e: Node3D = entities[eid]
		if not is_instance_valid(e):
			continue
		var h: Array = _hist.get(eid, [])
		h.append({"t": t, "pos": e.global_position})
		while h.size() > 1 and t - float(h[0]["t"]) > SEEN_WINDOW_S:
			h.pop_front()
		_hist[eid] = h

## Host: is this creature doing anything a sonar could catch (moving, digging)? A creature that is completely still is not seen.
func is_active(eid: int) -> bool:
	if now() - float(_busy_at.get(eid, -10.0)) < SEEN_WINDOW_S + 0.3:
		return true
	var h: Array = _hist.get(eid, [])
	if h.size() < 2:
		return false
	var a: Vector3 = h[0]["pos"]
	var b: Vector3 = h[h.size() - 1]["pos"]
	return a.distance_to(b) > SEEN_MOVE_M
var uses := {}                        # host: entity id -> number of countermeasures used this round
var _trail: Array = []                # host: {pos, t} of every dig bite a hider made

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
	_trail.clear()
	_hush.clear()
	uses.clear()
	_predicted.clear()

func _ready() -> void:
	event_received.connect(func(ev) -> void:
		# host: remember where hiders dug (for the hunter's trail investigation)
		var src: Node = entities.get(ev.source_id)
		if multiplayer.is_server() and ev.type == SE.Type.DIG and ev.faction == SE.Faction.TRIBE and ev.variant <= 2 \
				and not (src != null and is_instance_valid(src) and _is_hunter(src)):
			_trail.append({"pos": ev.origin, "t": now()})
			if _trail.size() > 120:
				_trail.pop_front())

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
func emit_preset(preset: String, origin: Vector3, source_id: int, radius_mult: float = 1.0, mode: String = "") -> RefCounted:
	if not multiplayer.is_server():
		return null
	var T := Tuning.get_default() as Tuning
	var p: Array = SE.PRESETS[preset]
	var r: Vector2 = T.radii[preset]
	radius_mult *= _hush_factor(preset, origin, source_id)
	if preset.begins_with("player_dig") or preset == "hider_burst" or preset == "predator_plant":
		_busy_at[source_id] = now()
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
	if mode != "":
		ev.mode = mode
	ev.origin = origin
	ev.source_id = source_id
	ev.air_radius = r.x * radius_mult
	ev.ground_radius = r.y * radius_mult
	_publish(ev)
	return ev

## Stones (M9): the pouch is counted on the host. Any peer asks to throw; the host checks the pouch and the cooldown,
## then launches the stone from where the thrower's head is, along their view.
var _pouch: Dictionary = {}     # entity id -> {n: int, next: float (time the next stone is found)}

func stones_left(id: int) -> int:
	var T := Tuning.get_default() as Tuning
	var p: Dictionary = _pouch.get(id, {"n": T.stone_pouch, "next": 0.0})
	var t := now()
	while int(p["n"]) < T.stone_pouch and t >= float(p["next"]):
		p["n"] = int(p["n"]) + 1
		p["next"] = float(p["next"]) + T.stone_regain_s
	if int(p["n"]) >= T.stone_pouch:
		p["next"] = t + T.stone_regain_s
	_pouch[id] = p
	return int(p["n"])

func request_throw(entity_id: int, origin: Vector3, dir: Vector3) -> void:
	if multiplayer.is_server():
		_host_throw(entity_id, origin, dir)
	else:
		NetSession.later(func() -> void:
			if NetSession.has_remote_peer():
				_rpc_throw.rpc_id(1, entity_id, origin, dir))

@rpc("any_peer", "call_remote", "reliable")
func _rpc_throw(entity_id: int, origin: Vector3, dir: Vector3) -> void:
	if multiplayer.is_server():
		_host_throw(entity_id, origin, dir)

## Returns the stone (or null when refused) so tests can follow it.
func _host_throw(entity_id: int, origin: Vector3, dir: Vector3):
	var ent: Node3D = entities.get(entity_id)
	if ent == null or not is_instance_valid(ent) or dir.length() < 0.1:
		return null
	if ent.get("downed") == true or ent.get("dead") == true:
		return null
	if origin.distance_to(ent.global_position) > 3.0:
		return null   # a stone starts at the thrower's head, not across the map
	var T := Tuning.get_default() as Tuning
	var t := now()
	var key := "%d:throw" % entity_id
	if t < float(_ready_at.get(key, 0.0)):
		return null
	if stones_left(entity_id) <= 0:
		return null
	_ready_at[key] = t + T.stone_cooldown
	var p: Dictionary = _pouch[entity_id]
	p["n"] = int(p["n"]) - 1
	return ThrownStone.launch(ent.get_parent(), origin, dir, entity_id)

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
		if (action == "screech" or action == "stomp") and NetSession.slot_of(multiplayer.get_remote_sender_id()) != entity_id:
			return         # nobody uses somebody else's ability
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
			Telemetry.ability("hunter" if _is_hunter(ent) else "hider", "loud_sonar")
			_emit_pulse(ent, entity_id, true)
		"call":
			_ready_at[key] = t + T.call_recovery
			Telemetry.ability("hunter" if _is_hunter(ent) else "hider", "quiet_sonar")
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
		"hunter_windup":
			_ready_at[key] = t + 1.0
			emit_preset("predator_plant", ent.global_position, entity_id)
		"dodge":
			_ready_at[key] = t + T.dodge_cooldown
			emit_preset("dodge", ent.global_position, entity_id)
		"land":
			_ready_at[key] = t + 0.4
			emit_preset("hunter_land" if _is_hunter(ent) else "player_land", ent.global_position, entity_id)
		"decoy":
			if _is_hunter(ent) or ent.get("dead") == true:
				return
			_ready_at[key] = t + float(COOLDOWNS["decoy"])
			_count_use(entity_id, action)
			var decoy_at := _decoy_origin(ent)
			emit_preset("decoy_call", decoy_at, entity_id)
			_fake_chatter(entity_id, decoy_at)
		"burst":
			if _is_hunter(ent) or ent.get("dead") == true:
				return
			_ready_at[key] = t + float(COOLDOWNS["burst"])
			_count_use(entity_id, action)
			emit_preset("hider_burst", ent.global_position, entity_id)
			apply_effect_to(ent, "burst", BURST_S)
		"roar":
			if not _is_hunter(ent):
				return
			_ready_at[key] = t + float(COOLDOWNS["roar"])
			_count_use(entity_id, action)
			emit_preset("hunter_roar", ent.global_position, entity_id)
			for eid in entities.keys():
				var p: Node3D = entities[eid]
				if not is_instance_valid(p) or not p.is_in_group("players") or _is_hunter(p) or p.get("dead") == true:
					continue
				if p.global_position.distance_to(ent.global_position) <= ROAR_RANGE:
					emit_preset("tribe_danger", p.global_position, eid)       # an involuntary cry
					apply_effect_to(p, "stagger", 0.5)
		"listen":
			if not _is_hunter(ent):
				return
			_ready_at[key] = t + float(COOLDOWNS["listen"])
			_count_use(entity_id, action)
			apply_effect_to(ent, "listen", LISTEN_S)
		"trail":
			if not _is_hunter(ent):
				return
			_ready_at[key] = t + float(COOLDOWNS["trail"])
			_count_use(entity_id, action)
			_investigate_trail(ent)
		"screech":
			if _is_hunter(ent) or ent.get("dead") == true:
				return
			_ready_at[key] = t + SCREECH_COOLDOWN
			_count_use(entity_id, action)
			var sev = emit_preset("hider_screech", ent.global_position, entity_id)
			_overwhelm_hunters(sev)
		"stomp":
			if not _is_hunter(ent):
				return
			_ready_at[key] = t + STOMP_COOLDOWN
			_count_use(entity_id, action)
			emit_preset("predator_plant", ent.global_position, entity_id)
			get_tree().create_timer(STOMP_WINDUP).timeout.connect(_stomp_impact.bind(entity_id))
		"dig_earth", "dig_sediment", "dig_rock", "dig_fail":
			_ready_at[key] = t + (0.7 if action == "dig_fail" else 0.25)
			var loud := RAMPAGE_LOUD if float(ent.get("_rampage_left")) > 0.0 else 1.0
			emit_preset("player_" + action, ent.global_position, entity_id, loud)
		"hush":
			if _is_hunter(ent) or ent.get("dead") == true:
				return
			if _hush.has(entity_id) or float(ent.get("velocity").length() if ent.get("velocity") != null else 0.0) > 0.4 or float(ent.get("_dig_acc")) > 0.0:
				return                # not while moving or digging
			_ready_at[key] = t + float(COOLDOWNS["hush"])
			_count_use(entity_id, action)
			_hush[entity_id] = {"until": t + HUSH_S, "anchor": ent.global_position}
			apply_effect_to(ent, "hush", HUSH_S)
		"charge":
			if not _is_hunter(ent):
				return
			_ready_at[key] = t + float(COOLDOWNS["charge"])
			_count_use(entity_id, action)
			emit_preset("predator_plant", ent.global_position, entity_id)       # the tell: a heavy plant, then the claws
			if not ent.is_in_group("predator"):          # the AI runs its own rampage (apply_effect_to would blind it)
				apply_effect_to(ent, "rampage", RAMPAGE_S)

## Host: where a false call lands: along the hider's facing, up to DECOY_RANGE, stopping short of the first wall.
## Host: 1.0, or HUSH_MULT for the quiet sounds of a hushed hider. Moving, digging or running out the clock ends the hush.
func _hush_factor(preset: String, origin: Vector3, source_id: int) -> float:
	if not _hush.has(source_id):
		return 1.0
	var h: Dictionary = _hush[source_id]
	var ent: Node3D = entities.get(source_id)
	var ended: bool = now() > float(h["until"]) or preset.begins_with("player_dig") or preset == "hider_burst" \
		or origin.distance_to(h["anchor"]) > HUSH_MOVE_M or (ent != null and is_instance_valid(ent) and ent.global_position.distance_to(h["anchor"]) > HUSH_MOVE_M)
	if ended:
		_hush.erase(source_id)
		if ent != null and is_instance_valid(ent):
			apply_effect_to(ent, "hush", 0.0)
		return 1.0
	if preset.begins_with("player_") or preset == "carry_drag" or preset == "prey_scrabble":
		return HUSH_MULT
	return 1.0

## Host: is this hider hushed right now (its voice is then quiet and makes no chitter)?
func is_hushed(id: int) -> bool:
	return _hush.has(id) and now() <= float((_hush[id] as Dictionary)["until"])

## Host: the false call also sounds like hiders chattering to the hunter (two bursts of made-up chitter codes).
func _fake_chatter(source_id: int, at: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	emit_preset("hider_chitter", at, source_id, 1.0, VoiceDsp.fake_codes(8, rng))
	get_tree().create_timer(0.35).timeout.connect(func() -> void:
		if multiplayer.multiplayer_peer != null and multiplayer.is_server():
			emit_preset("hider_chitter", at, source_id, 1.0, VoiceDsp.fake_codes(8, rng)))

func _count_use(eid: int, action: String = "") -> void:
	uses[eid] = int(uses.get(eid, 0)) + 1
	var who = entities.get(eid)
	if who != null and is_instance_valid(who):
		Telemetry.ability("hunter" if _is_hunter(who) else "hider", action)

## Host: where a false call lands: along the hider's facing, up to DECOY_RANGE, stopping short of the first wall.
func _decoy_origin(ent: Node3D) -> Vector3:
	var fwd := -ent.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.05 else Vector3.FORWARD
	var from := ent.global_position + Vector3.UP * 0.8
	var q := PhysicsRayQueryParameters3D.create(from, from + fwd * DECOY_RANGE)
	q.exclude = [ent.get_rid()] if ent is CollisionObject3D else []
	var hit := ent.get_world_3d().direct_space_state.intersect_ray(q)
	var d := DECOY_RANGE
	if not hit.is_empty():
		d = maxf(from.distance_to(hit["position"]) - 1.0, 1.5)
	return ent.global_position + fwd * d

## Host: the hunter reads disturbed ground around it. Old digging only (new digging is heard anyway), shown slightly off, never
## a live position. The result goes to the hunter's own machine.
## What a trail investigation shows a hunter standing here: old digging nearby, slightly off. A human hunter gets it drawn on the map;
## the AI hunter gets exactly the same list (no exact positions, nothing the human could not have).
func trail_points(hunter: Node3D) -> Array:
	var now_t := now()
	var out: Array = []
	for e in _trail:
		var age: float = now_t - float(e["t"])
		if age < TRAIL_MIN_AGE or age > TRAIL_MAX_AGE:
			continue
		if (e["pos"] as Vector3).distance_to(hunter.global_position) > TRAIL_RANGE:
			continue
		var jit := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * TRAIL_JITTER
		out.append({"pos": (e["pos"] as Vector3) + jit, "age": age})
	return out

func _investigate_trail(hunter: Node3D) -> void:
	var out := trail_points(hunter)
	if hunter.get("is_local") == true or not NetSession.has_remote_peer() or NetSession.peer_of_slot(int(hunter.get("entity_id"))) <= 1:
		trail_shown.emit(out)
	else:
		_rpc_trail.rpc_id(NetSession.peer_of_slot(int(hunter.get("entity_id"))), out)

@rpc("authority", "call_remote", "reliable")
func _rpc_trail(points: Array) -> void:
	trail_shown.emit(points)

func _is_hunter(ent: Node) -> bool:
	return ent.get("role") == "hunter" or ent.is_in_group("predator")

## Host: every hunter who can hear the screech is overwhelmed for a while.
func _overwhelm_hunters(ev) -> void:
	if ev == null:
		return
	var T := Tuning.get_default() as Tuning
	for eid in entities:
		var h: Node3D = entities[eid]
		if not is_instance_valid(h) or not _is_hunter(h) or h.get("held") == true:
			continue
		var r: Dictionary
		if h.is_in_group("predator"):
			r = Propagation.evaluate(ev, h.global_position + Vector3.UP * 0.6, h.global_position, T.predator_k_air, T.predator_k_ground)
		else:
			r = Propagation.evaluate(ev, h.get_ear_position(), h.listen_ground_position(), T.k_air_player, h.get_k_ground())
		if float(r["s_air"]) > 0.05:
			apply_effect_to(h, "overload", SCREECH_OVERLOAD_S)

## Host: the stomp lands (the hunter must still be able to act): a blow into the ground heard far and wide, a shock to every hider
## within range. Clingers lose their grip; everyone hit staggers and makes a noise. It shows where the hunter is.
func _stomp_impact(hunter_id: int) -> void:
	var hunter: Node3D = entities.get(hunter_id)
	if hunter == null or not is_instance_valid(hunter) or hunter.get("dead") == true or hunter.get("incapacitated") == true:
		return
	emit_preset("hunter_stomp", hunter.global_position, hunter_id)
	for eid in entities.keys():
		var p: Node3D = entities[eid]
		if not is_instance_valid(p) or not p.is_in_group("players") or _is_hunter(p) or p.get("dead") == true:
			continue
		if p.global_position.distance_to(hunter.global_position) > STOMP_RANGE:
			continue
		if p.get("clinging") == true or p.get("net_clinging") == true:
			apply_effect_to(p, "drop", STAGGER_S)
			emit_preset("player_slip", p.global_position, eid)      # the grip goes: claws scrabbling on the stone
		else:
			apply_effect_to(p, "stagger", STAGGER_S)
		emit_preset("player_run", p.global_position, eid)       # the involuntary scramble
	_collapse_tunnels(hunter)

## Host: the stomp shakes the narrow tunnels dug near the hunter. Each chosen section creaks first (heard far and wide), then fills.
func _collapse_tunnels(hunter: Node3D) -> void:
	var picks: Array = []
	var now_t := now()
	for i in range(_trail.size() - 1, -1, -1):
		var e: Dictionary = _trail[i]
		if now_t - float(e["t"]) > COLLAPSE_MAX_AGE:
			continue
		var p: Vector3 = e["pos"]
		var d := p.distance_to(hunter.global_position)
		if d > STOMP_RANGE or d < 2.0 or _player_within(p, COLLAPSE_SAFE_M):
			continue
		var spaced := true
		for q in picks:
			if (q as Vector3).distance_to(p) < COLLAPSE_SPACING:
				spaced = false
		if spaced:
			picks.append(p)
		if picks.size() >= COLLAPSE_MAX:
			break
	for p in picks:
		emit_preset("tunnel_crack", p, 0)
		get_tree().create_timer(COLLAPSE_WARN_S).timeout.connect(_collapse_at.bind(p))

func _player_within(p: Vector3, r: float) -> bool:
	for eid in entities:
		var e: Node3D = entities[eid]
		if is_instance_valid(e) and e.is_in_group("players") and e.global_position.distance_to(p) < r:
			return true
	return false

func _collapse_at(p: Vector3) -> void:
	if not multiplayer.is_server() or _player_within(p, COLLAPSE_SAFE_M):
		return              # somebody came close in the meantime: the section holds
	var cave := get_tree().get_first_node_in_group("cave")
	var sync := get_tree().get_first_node_in_group("terrain_sync")
	if cave == null or sync == null or not cave.has_method("_local"):
		return
	sync.request_fill(cave._local(p + Vector3.UP * 0.45), COLLAPSE_RADIUS)
	emit_preset("tunnel_collapse", p, 0)

## Host: apply a countermeasure effect to whoever controls this entity (directly, or by message to its owner's machine).
func apply_effect_to(ent: Node3D, kind: String, secs: float) -> void:
	if ent.is_in_group("predator"):
		if ent.has_method("blind_for"):
			ent.blind_for(secs)
		return
	var eid: int = int(ent.get("entity_id"))
	var peer := NetSession.peer_of_slot(eid)
	if ent.get("is_local") == true or peer <= 1 or not NetSession.has_remote_peer():
		if ent.has_method("apply_effect"):
			ent.apply_effect(kind, secs)
	else:
		_rpc_effect.rpc_id(peer, eid, kind, secs)

@rpc("authority", "call_remote", "reliable")
func _rpc_effect(eid: int, kind: String, secs: float) -> void:
	var ent: Node3D = entities.get(eid)
	if ent != null and is_instance_valid(ent) and ent.has_method("apply_effect"):
		ent.apply_effect(kind, secs)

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

## Seconds until this entity may use `action` again (a pulse, here); the HUD shows it.
func cooldown_left(id: int, action: String) -> float:
	return maxf(0.0, float(_ready_at.get("%d:%s" % [id, action], 0.0)) - now())

func _emit_pulse(ent: Node3D, id: int, click: bool) -> void:
	_publish(_build_pulse(ent, id, click))

func _build_pulse(ent: Node3D, id: int, click: bool) -> RefCounted:
	var T := Tuning.get_default() as Tuning
	var ev = SE.new()
	var preset := "click" if click else "call"
	ev.type = SE.Type.CLICK if click else SE.Type.CALL
	ev.faction = ent.get("faction") if ent.get("faction") != null else SE.Faction.TRIBE      # a hunter's pulse is not a tribe pulse
	ev.signature = ent.get("signature") if ent.get("signature") != null else SE.Signature.TRIBE_RHYTHM
	ev.size_class = ent.get("size_class") if ent.get("size_class") != null else SE.Size.M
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
		if e.get("faction") == ev.faction:
			ev.reveal_receivers.append(eid)      # a pulse shows its surroundings to its own kind only
		if e.get("faction") == SE.Faction.WORLD:
			continue
		if NetSession.is_round():
			# hide-and-seek: no radar. A pulse that bounces off a creature in line of sight shows it for a moment, but only if it is
			# moving or busy: a creature that is completely still (hush, a held breath) gives the sonar nothing to catch.
			if e.get("dead") == true or e.get("held") == true or not is_active(eid) or not Propagation.has_los(origin, e.global_position + Vector3.UP * 0.3):
				continue
			var dly := d / maxf(T.reveal_wave_speed, 1.0)      # the glimpse arrives with the wave
			ev.revealed.append({"id": eid, "faction": e.get("faction"), "color": e.get("marker_color"), "pos": e.global_position,
				"size": e.get("size_class"), "sig": e.get("signature"), "solid": SEEN_SOLID_S, "ghost": SEEN_GHOST_S, "delay": dly})
			if _is_hunter(ent):
				Telemetry.detected(eid, "sonar_glimpse")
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
