extends Node3D
## Predator AI (Spec I, J). Host only. It punishes noise: it walks toward what it hears and
## only hunts when the player keeps giving themselves away. One individual, no interest in
## prey, too big for crawlspaces (it paths on the cave's clearance-aware grid).
##
## States: Patrol -> Investigate -> Search -> Hunt -> Attack.
## Hears only TRIBE events (k_air 1.0, k_ground 1.2). Keeps a target point and a suspicion
## meter (click +1, call +2, run/carry heard at s > 0.33 +0.5 at most every 2 s; decays
## -1 per 10 s starting 10 s after the last gain; 3 or more means Hunt).
## Time uses an internal clock advanced by physics deltas so tests can run it faster than real time.

const Tuning = preload("res://resources/tuning.gd")
const SE = preload("res://scripts/sensory_event.gd")
const Propagation = preload("res://scripts/propagation.gd")

enum S { PATROL, INVESTIGATE, SEARCH, HUNT, ATTACK }

var T := Tuning.get_default() as Tuning
var cave: Node3D

# Entity interface used by SensoryBus
var entity_id: int = 0
var faction: int = SE.Faction.PREDATOR
var size_class: int = SE.Size.L
var signature: int = SE.Signature.LARGE_HEAVY

var state: int = S.PATROL
var suspicion: float = 0.0
var target: Vector3 = Vector3.ZERO
var has_target: bool = false

var _t: float = 0.0                  # internal clock (s)
var _waypoints: Array = []
var _wp: int = 0
var _path: Array = []
var _path_goal: Vector3 = Vector3(INF, 0, INF)
var _acc: Dictionary = {}
var _last_gain: float = -1000.0
var _last_run_gain: float = -1000.0
var _last_standing: float = -1000.0  # last time an event from a standing player was perceived
var _last_perceived: float = -1000.0
var _state_t: float = 0.0            # time spent in the current state
var _search_goal: Vector3 = Vector3.ZERO
var _has_search_goal: bool = false
var _sniffing: bool = false
var _sniff_left: float = 0.0
var _attack_phase: int = 0           # 0 telegraph, 1 recover
var _attack_dir: Vector3 = Vector3.FORWARD
var _attack_pause: float = 0.0
var _lunge_ready_at: float = 0.0
var _blocked_t: float = 0.0           # time stuck outside a chamber target it cannot enter
var _chamber_ignore_until: float = -1.0
var _deaf_left: float = 0.0           # a screech overwhelmed its hearing: it hears nothing for a while
var _stomp_ready_at: float = 0.0
var _stomp_pause_left: float = 0.0    # standing still for the stomp wind-up
var _listen_left: float = 0.0         # ground listening: standing still, the ground sense is much sharper
var _listen_ready_at: float = 0.0
var _roar_ready_at: float = 0.0
var _tongue_ready_at: float = 0.0
var _trail_ready_at: float = 0.0
var _charge_ready_at: float = 0.0
var _rampage_left: float = 0.0        # pursuit dig in progress (the AI uses the same move, rules and cooldown as a human hunter)
var _narrow_checked_at: float = -10.0
var _narrow: bool = false             # the heard target is somewhere only a hider's narrow tunnel leads to
var _exit_goal := Vector3(INF, 0, INF)
var _exit_checked_at: float = -10.0
var _dig_tick: float = 0.0
const RAMPAGE_SPEED := 1.8            # m/s: the measured advance of a human pursuit dig (8.19 m in 4.5 s)
const LISTEN_GROUND_MULT := 2.5       # the same factor a human hunter gets
var frozen: bool = false              # round mode: held back during the hiding period (hears nothing, does not move)

func _ready() -> void:
	entity_id = SensoryBus.register_entity(self)
	add_to_group("predator")
	_waypoints = cave.marker_positions("predator_waypoint")
	if _waypoints.size() > 0:
		global_position = _waypoints[0]
	SensoryBus.event_received.connect(_on_event)

func _exit_tree() -> void:
	SensoryBus.unregister_entity(entity_id, self)

func dev_label() -> String:
	return "HOSTILE %s (suspicion %.1f)" % [String(S.keys()[state]).capitalize(), suspicion]

# ---- hearing --------------------------------------------------------------

## A stone landing somewhere (M9): it walks over to look. It is a lure only: no suspicion, and a predator already
## hunting or attacking a player is not drawn away.
func _on_stone(ev) -> void:
	if frozen:
		return
	if state == S.HUNT or state == S.ATTACK:
		return
	if _t < _chamber_ignore_until and cave.in_start_chamber(ev.origin):
		return
	var r: Dictionary = Propagation.evaluate(ev, global_position + Vector3.UP * 0.6,
		global_position, T.predator_k_air, T.predator_k_ground)
	var s: float = maxf(r["s_air"], r["s_ground"])
	if s < T.stone_lure_s:
		return
	_last_perceived = _t
	_set_target(ev, s)
	if state == S.INVESTIGATE:
		_path_goal = Vector3(INF, 0, INF)   # re-plan towards the new sound
		_sniffing = false
	else:
		_enter(S.INVESTIGATE)

## A hider's screech: it hears nothing for a while (the screech's own noise is what it heard last).
func blind_for(secs: float) -> void:
	_deaf_left = maxf(_deaf_left, secs)
	_rampage_left = 0.0               # a screech cuts a pursuit dig short, for the AI too

func _on_event(ev) -> void:
	if frozen or _deaf_left > 0.0 or ev.source_id == entity_id:
		return
	if multiplayer.is_server() and ev.type == SE.Type.STONE:
		_on_stone(ev)
		return
	if not multiplayer.is_server() or ev.faction != SE.Faction.TRIBE:
		return
	if ev.type == SE.Type.CLICK:
		return  # the sonar click is a tribe-only sense: creatures never hear it
	if _t < _chamber_ignore_until and cave.in_start_chamber(ev.origin):
		return  # it gave up on the refuge: noise from inside no longer draws it
	var r: Dictionary = Propagation.evaluate(ev, global_position + Vector3.UP * 0.6,
		global_position, T.predator_k_air, T.predator_k_ground * (LISTEN_GROUND_MULT if _listen_left > 0.0 else 1.0))
	var sa: float = r["s_air"]
	var sg: float = r["s_ground"]
	var s: float = maxf(sa, sg)
	if s <= 0.0:
		return
	var src = SensoryBus.entities.get(ev.source_id)
	var source_downed: bool = src != null and is_instance_valid(src) and src.get("downed") == true
	var pulse: bool = ev.is_pulse() and sa > 0.0
	_last_perceived = _t

	# Suspicion (Spec E)
	if ev.type == SE.Type.CLICK and sa > 0.0:
		_gain(T.suspicion_click)
	elif ev.type == SE.Type.CALL and sa > 0.0:
		_gain(T.suspicion_call)
	elif (ev.mode == "run" or ev.mode == "carry") and s > T.band_mid \
			and _t - _last_run_gain >= T.suspicion_run_gap:
		_last_run_gain = _t
		_gain(T.suspicion_run)

	# Target selection (C4 / A7): standing players first; downed players' distress only when
	# no standing-player event was perceived recently.
	var counts_as_target := true
	if source_downed or ev.type == SE.Type.DISTRESS:
		counts_as_target = _t - _last_standing > T.predator_standing_memory
	else:
		_last_standing = _t
	var min_s: float = T.predator_s_hunt_update if state == S.HUNT or state == S.ATTACK \
		else (T.predator_s_patrol if state == S.PATROL else T.predator_s_retarget)
	if counts_as_target and (pulse or s > min_s):
		_set_target(ev, s)

	if not counts_as_target:
		return
	match state:
		S.PATROL:
			if pulse or s > T.predator_s_patrol:
				_enter(S.INVESTIGATE)
		S.SEARCH:
			if pulse or s > T.predator_s_retarget:
				_enter(S.INVESTIGATE)
		S.INVESTIGATE:
			if s > T.predator_s_retarget:
				_path_goal = Vector3(INF, 0, INF)  # retarget: re-plan
				_sniffing = false
	if state in [S.PATROL, S.INVESTIGATE, S.SEARCH]:
		if suspicion >= T.suspicion_hunt_threshold or s > T.predator_s_hunt_now:
			_enter(S.HUNT)

func _gain(amount: float) -> void:
	suspicion += amount
	_last_gain = _t

func _set_target(ev, s: float) -> void:
	var p: Vector3 = ev.origin
	if not ev.exact_position:
		var j: float = (1.0 - s) * T.predator_target_jitter
		p += Vector3(randf_range(-j, j), 0.0, randf_range(-j, j))
	p.y = 0.0
	target = p
	has_target = true

# ---- states ---------------------------------------------------------------

func _enter(next: int) -> void:
	state = next
	_state_t = 0.0
	_path.clear()
	_path_goal = Vector3(INF, 0, INF)
	_sniffing = false
	_has_search_goal = false
	match next:
		S.HUNT:
			pass  # quiet ambusher: no growl announcing the hunt
		S.ATTACK:
			_attack_phase = 0
			_state_t = 0.0
			SensoryBus.emit_preset("predator_plant", global_position, entity_id)  # telegraph
		S.SEARCH:
			if not has_target:
				target = global_position

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or frozen:
		return
	_t += delta
	_state_t += delta
	_deaf_left = maxf(_deaf_left - delta, 0.0)
	if _stomp_pause_left > 0.0:
		_stomp_pause_left -= delta
		return                                   # winding up the stomp: it cannot move
	if _listen_left > 0.0:
		_listen_left -= delta
		return                                   # listening to the ground: it stands still
	# Suspicion decays 1 per period, starting decay_delay after the last gain.
	if suspicion > 0.0 and _t - _last_gain >= T.suspicion_decay_delay:
		suspicion = maxf(0.0, suspicion - delta / T.suspicion_decay_period)
	# Refuge rule: stuck at the mouth of the chamber it cannot enter, it gives up.
	if (state == S.INVESTIGATE or state == S.HUNT) and has_target and cave.in_start_chamber(target) and not cave.in_start_chamber(global_position):
		_blocked_t += delta
		if _blocked_t >= T.predator_chamber_giveup:
			_blocked_t = 0.0
			_chamber_ignore_until = _t + T.predator_chamber_ignore
			target = global_position
			_enter(S.SEARCH)
	else:
		_blocked_t = 0.0
	match state:
		S.PATROL: _patrol(delta)
		S.INVESTIGATE: _investigate(delta)
		S.SEARCH: _search(delta)
		S.HUNT: _hunt(delta)
		S.ATTACK: _attack(delta)
	_climb(delta)

## The hunter clings too: when a hider hangs on a wall or the ceiling close by, it climbs the rock after it (claws on stone, loud)
## and drops back to the floor once nobody is up there. Its strike already ignores height; this is the visible, audible side.
const CLIMB_SPEED := 2.6          # m/s up the wall
const CLIMB_RANGE := 4.0          # m on the floor plan: how far it will go for a clinger
var climb_y: float = 0.0

func _climb(delta: float) -> void:
	var want := 0.0
	if state == S.HUNT or state == S.ATTACK:
		var best := CLIMB_RANGE
		for p in get_tree().get_nodes_in_group("players"):
			if p.get("dead") == true or not (p.get("clinging") == true or p.get("net_clinging") == true):
				continue
			var d := Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length()
			if d < best and p.global_position.y > 0.8:
				best = d
				want = p.global_position.y - 0.3
	var before := climb_y
	climb_y = move_toward(climb_y, want, (CLIMB_SPEED if want > climb_y else 9.0) * delta)
	global_position.y = climb_y
	if climb_y > 0.3 and want > 0.0 and climb_y != before:
		_tick("hunter_cling", delta, 0.45)

func _patrol(delta: float) -> void:
	if _waypoints.is_empty():
		_idle(delta)
		return
	_step_sound("predator_walk", delta)
	if _move_to(_waypoints[_wp], T.predator_speed_patrol, delta):
		_wp = (_wp + 1) % _waypoints.size()

func _investigate(delta: float) -> void:
	if NetSession.is_round() and has_target and _tunnel_tactics(delta):
		_sniffing = false
		return
	if _sniffing:
		_tick("predator_sniff", delta, 0.5)
		_sniff_left -= delta
		if _sniff_left <= 0.0:
			_enter(S.SEARCH)
		return
	_step_sound("predator_walk", delta)
	if _move_to(target, T.predator_speed_investigate, delta):
		_sniffing = true
		_sniff_left = T.predator_sniff_time

func _search(delta: float) -> void:
	if _state_t >= T.predator_search_time:
		_enter(S.PATROL)
		return
	_step_sound("predator_walk", delta)
	if not _has_search_goal:
		_search_goal = _pick_search_point()
		_has_search_goal = true
	if _trail_ready_at <= _t and NetSession.is_round():
		_trail_ready_at = _t + SensoryBus.COOLDOWNS["trail"]
		var pts: Array = SensoryBus.trail_points(self)         # old digging nearby, as a human hunter would be shown
		if not pts.is_empty():
			var best: Dictionary = pts[0]
			for p in pts:
				if (p["pos"] as Vector3).distance_to(global_position) < (best["pos"] as Vector3).distance_to(global_position):
					best = p
			target = best["pos"]
			has_target = true
			_enter(S.INVESTIGATE)
			return
	if _move_to(_search_goal, T.predator_speed_patrol, delta):
		_has_search_goal = false
		if _t >= _listen_ready_at and NetSession.is_round():      # at the end of a search leg: stop and feel the ground
			_listen_ready_at = _t + SensoryBus.COOLDOWNS["listen"]
			_listen_left = SensoryBus.LISTEN_S

func _hunt(delta: float) -> void:
	if _t - _last_perceived >= T.predator_lose_track:
		_enter(S.SEARCH)
		return
	var victim := _attack_candidate()
	if victim != null and _t >= _lunge_ready_at:
		_attack_dir = victim.global_position - global_position
		_attack_dir.y = 0.0
		_attack_dir = _attack_dir.normalized() if _attack_dir.length() > 0.05 else Vector3.FORWARD
		_enter(S.ATTACK)
		return
	# close to where it heard somebody and nobody is in reach: stomp, to shake whoever is clinging or crouching nearby
	if _t >= _stomp_ready_at and has_target and global_position.distance_to(target) < 9.0 and NetSession.is_round():
		_stomp_ready_at = _t + SensoryBus.STOMP_COOLDOWN
		_stomp_pause_left = SensoryBus.STOMP_WINDUP
		SensoryBus.request_action(entity_id, "stomp")
		return
	# the stomp is recharging and the sound is close: roar, to make whoever is hiding nearby cry out
	if _t >= _roar_ready_at and has_target and global_position.distance_to(target) < 7.0 and NetSession.is_round():
		_roar_ready_at = _t + SensoryBus.COOLDOWNS["roar"]
		SensoryBus.request_action(entity_id, "roar")
	# a hider within tongue range and about in front: flick the tongue to reel it in
	if _t >= _tongue_ready_at and has_target and NetSession.is_round() and global_position.distance_to(target) < 8.0 and global_position.distance_to(target) > 2.2:
		_tongue_ready_at = _t + SensoryBus.COOLDOWNS["tongue"]
		var aim := target - global_position            # aim at what it heard (the sensed position), not at where it is walking
		aim.y = 0.0
		if aim.length() > 0.1:
			rotation.y = atan2(-aim.x, -aim.z)
		SensoryBus.request_action(entity_id, "tongue")
	if NetSession.is_round() and has_target and _tunnel_tactics(delta):
		return
	_step_sound("predator_run", delta)
	_move_to(target, T.predator_speed_hunt, delta)

## TUNNEL TACTICS (the AI uses the same moves, cooldowns and senses as a human hunter; the map's connectivity is knowledge of the
## cave, and `target` is only where it HEARD something). When what it hears is somewhere only a narrow passage leads to:
##  1. stomp first, if it is close enough: a stomp collapses recent hider tunnels (and shakes cling-ers);
##  2. otherwise pursuit dig straight at the sound, for as long as the move lasts (a screech ends it);
##  3. otherwise go to the exit of that passage it can reach before the hider could (an interception), and wait there.
func _tunnel_tactics(delta: float) -> bool:
	if _rampage_left > 0.0:
		_rampage_step(delta)
		return true
	if cave == null or not cave.has_method("reachable_for"):
		return false
	if _t - _narrow_checked_at >= 0.6:
		_narrow_checked_at = _t
		var near_ok: bool = cave.reachable_for(global_position, target, false)
		_narrow = near_ok and not cave.reachable_for(global_position, target, true)
	if not _narrow:
		_exit_goal = Vector3(INF, 0, INF)
		return false
	var d := global_position.distance_to(target)
	if _t >= _stomp_ready_at and d < SensoryBus.STOMP_RANGE and d > 2.0:
		_stomp_ready_at = _t + SensoryBus.STOMP_COOLDOWN
		_stomp_pause_left = SensoryBus.STOMP_WINDUP
		SensoryBus.request_action(entity_id, "stomp")
		return true
	if _t >= _charge_ready_at and d < 22.0:
		_charge_ready_at = _t + SensoryBus.COOLDOWNS["charge"]
		SensoryBus.request_action(entity_id, "charge")
		_rampage_left = SensoryBus.RAMPAGE_S
		return true
	if _t - _exit_checked_at >= 2.0:
		_exit_checked_at = _t
		var exits: Array = cave.narrow_exits(target, global_position)
		_exit_goal = (exits[0]["pos"] as Vector3) if not exits.is_empty() else Vector3(INF, 0, INF)
	if _exit_goal.x != INF and global_position.distance_to(_exit_goal) > 1.5:
		_step_sound("predator_run", delta)
		_move_to(_exit_goal, T.predator_speed_hunt, delta)
		return true
	return false

## Pursuit dig, one tick: it stands in its own tunnel and claws towards the sound at RAMPAGE_SPEED, carving a body-wide bore and
## making the loud dig noise a human pursuit dig makes.
func _rampage_step(delta: float) -> void:
	_rampage_left -= delta
	var dir := target - global_position
	dir.y = 0.0
	if dir.length() < 1.2:
		_rampage_left = 0.0
		return
	dir = dir.normalized()
	var step := RAMPAGE_SPEED * delta
	var from := global_position
	global_position += dir * step
	_face(dir)
	_dig_tick -= delta
	if _dig_tick <= 0.0:
		_dig_tick = 0.45
		var ts := cave.get_parent().get_node_or_null("TerrainSync") if cave.get_parent() != null else null
		if ts != null:
			var a: Vector3 = from + Vector3.UP * 0.5
			ts.request_dig("capsule", cave._local(a), cave._local(a + dir * 1.2), SensoryBus.HUNTER_DIG_RADIUS_AI, 2)
		SensoryBus.emit_preset("player_dig_earth", global_position + Vector3.UP * 0.5, entity_id, SensoryBus.RAMPAGE_LOUD)

## Telegraph (plant + inhale), then a lunge hitting players within the attack range and cone.
## Facing is locked at the start of the telegraph, so a sidestep or dodge avoids it.
func _attack(delta: float) -> void:
	_face(_attack_dir)
	if _attack_phase == 0:
		_tick("predator_breath", delta, 0.25)
		if _state_t >= T.predator_telegraph:
			_lunge()
			_attack_phase = 1
			_state_t = 0.0
	else:
		if _state_t >= _attack_pause:
			_enter(S.HUNT)

func _lunge() -> void:
	_lunge_ready_at = _t + T.predator_lunge_cooldown
	_attack_pause = 0.0
	var half := deg_to_rad(T.predator_attack_cone_deg) * 0.5
	for p in get_tree().get_nodes_in_group("players"):
		if p.get("dead") == true or cave.in_start_chamber(p.global_position):
			continue  # the start chamber is a refuge
		var to: Vector3 = p.global_position - global_position
		to.y = 0.0
		if to.length() > T.predator_attack_range:
			continue
		if to.length() > 0.05 and _attack_dir.angle_to(to.normalized()) > half:
			continue
		if p.get("downed") == true and _t - _last_standing <= T.predator_standing_memory:
			continue  # A7: leaves a downed player alone while a standing one is around
		if p.has_method("take_hit"):
			p.take_hit(self)
			_attack_pause = T.predator_hit_pause

## A player within attack range to start a telegraph on (A7: standing players first).
func _attack_candidate() -> Node3D:
	var best: Node3D = null
	var best_d := T.predator_attack_range
	var standing_recent := _t - _last_standing <= T.predator_standing_memory
	for p in get_tree().get_nodes_in_group("players"):
		if p.get("dead") == true or cave.in_start_chamber(p.global_position):
			continue
		var d: float = Vector2(p.global_position.x - global_position.x,
			p.global_position.z - global_position.z).length()
		if d > best_d:
			continue
		if p.get("downed") == true and standing_recent:
			continue
		best = p
		best_d = d
	return best

func _idle(delta: float) -> void:
	_tick("predator_breath", delta, 0.5)

# ---- movement and sound ---------------------------------------------------

func _pick_search_point() -> Vector3:
	for i in 14:
		var a := randf() * TAU
		var d := randf_range(2.0, T.predator_search_radius)
		var p: Vector3 = target + Vector3(cos(a) * d, 0.0, sin(a) * d)
		var c: Vector2i = cave.world_to_cell(p)
		if cave.is_open_big(c.x, c.y):
			return p
	return target

## Walks toward goal on the clearance-aware route. True once there (or as near as it can get).
func _move_to(goal: Vector3, speed: float, delta: float) -> bool:
	if _path.is_empty() or goal.distance_to(_path_goal) > 0.6:
		_path = cave.path_points(global_position, goal, true)
		_path_goal = goal
		if _path.is_empty():
			return true
	var step := speed * delta
	if cave.has_method("in_pool") and cave.in_pool(global_position):
		step *= T.predator_wade_mult       # slowed by the water
	while step > 0.0 and not _path.is_empty():
		var next: Vector3 = _path[0]
		var to: Vector3 = next - global_position
		to.y = 0.0
		if to.length() <= step:
			global_position = Vector3(next.x, 0.0, next.z)
			step -= to.length()
			_path.pop_front()
		else:
			global_position += to.normalized() * step
			_face(to)
			step = 0.0
	if _path.is_empty():
		return true
	return false

func _face(dir: Vector3) -> void:
	if dir.length() > 0.01:
		rotation.y = atan2(-dir.x, -dir.z)

func _step_sound(preset: String, delta: float) -> void:
	if cave.has_method("in_pool") and cave.in_pool(global_position):
		preset = "predator_wade"             # sloshing, and further than a dry step through the air
	_tick(preset, delta, float(T.intervals.get(preset, 0.7)))

func _tick(preset: String, delta: float, interval: float) -> void:
	_acc[preset] = float(_acc.get(preset, 0.0)) + delta
	if _acc[preset] >= interval:
		_acc[preset] = 0.0
		SensoryBus.emit_preset(preset, global_position, entity_id)
