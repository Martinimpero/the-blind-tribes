extends Node3D
## Prey AI (Spec H). Host only. Hears TRIBE events with its own k values and reacts per the
## stimulus table. States: Unaware, Alert (freeze), Bolt, Hide, plus the Panic sub-state.
## A pounce lands in any state except Bolt and turns the prey into a food carcass.

const Tuning = preload("res://resources/tuning.gd")
const SE = preload("res://scripts/sensory_event.gd")
const Propagation = preload("res://scripts/propagation.gd")
const FoodScript = preload("res://scripts/food.gd")

enum S { UNAWARE, ALERT, BOLT, HIDE, PANIC }

var T := Tuning.get_default() as Tuning
var cave: Node3D
var start_spot: int = 0
var remote_id: int = 0          # guest side: the id the host gave this prey
## Test dummy: never moves or reacts, still feeds audibly and can be pounced.
var static_test: bool = false
var static_pos: Vector3 = Vector3.ZERO
var marker_color = null  # Color override for outlines and rings (null = faction colour)

# Entity interface used by SensoryBus
var entity_id: int = 0
var faction: int = SE.Faction.PREY
var size_class: int = SE.Size.S
var signature: int = SE.Signature.SMALL_QUICK

var state: int = S.UNAWARE
var _spots: Array = []
var _spot_i: int = 0
var _feeding: bool = false
var _feed_left: float = 0.0
var _timer: float = 0.0          # alert: time since last stimulus; hide: time hidden; panic: freeze time
var _acc: Dictionary = {}
var _loud_pos: Vector3 = Vector3.ZERO
var _loud_s: float = 0.0
var _loud_t: float = -100.0
var _entries: Array = []         # times we entered Alert or Bolt (escalation to Hide)
var _close: Array = []           # recent close-strength events {t, id, dir}
var _goal: Vector3 = Vector3.ZERO
var _bolt_time: float = 0.0
var _bolt_dist: float = 0.0
var _hid: bool = false

func _ready() -> void:
	entity_id = SensoryBus.register_entity_at(remote_id, self) if remote_id > 0 else SensoryBus.register_entity(self)
	if remote_id > 0:
		SensoryBus._next_entity_id = maxi(SensoryBus._next_entity_id, remote_id + 1)
	add_to_group("prey")
	_spots = cave.marker_positions("feeding_spot")
	_spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)
	_spot_i = start_spot % _spots.size()
	global_position = static_pos if static_test else _spots[_spot_i]
	_feeding = true
	_feed_left = randf_range(4.0, 8.0)
	SensoryBus.event_received.connect(_on_event)

func _exit_tree() -> void:
	SensoryBus.unregister_entity(entity_id, self)

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0

func dev_label() -> String:
	if static_test:
		return "PREY (static test)"
	var t: String = "PREY " + String(S.keys()[state]).capitalize()
	if state == S.HIDE and _hid:
		t += " (%ds left)" % maxi(0, int(T.prey_hide_time - _timer))
	return t

# ---- hearing --------------------------------------------------------------

## 0 = ignore, 1 = alert, 2 = bolt, for a stimulus band (1 far, 2 mid, 3 close).
func _reaction(ev, band: int) -> int:
	var table: Array
	match ev.type:
		SE.Type.STEP:
			match ev.mode:
				"creep", "crawl": table = [0, 0, 1]
				"walk": table = [0, 1, 2]
				"run": table = [1, 2, 2]
				_: return 0  # creature steps (prey, predator) are not tribe stimuli
		SE.Type.CARRY_DRAG:
			table = [1, 2, 2] if ev.mode == "carry" else [0, 1, 2]  # pushing is quieter
		SE.Type.CLICK:
			return 0  # the sonar click is a tribe-only sense: creatures never hear it
		SE.Type.TRIBE_CALL:
			table = [0, 1, 2]
		SE.Type.CALL, SE.Type.POUNCE, SE.Type.DODGE:
			table = [1, 2, 2]
		_:
			return 0
	return table[band - 1]

func _on_event(ev) -> void:
	if static_test or not multiplayer.is_server() or ev.faction != SE.Faction.TRIBE:
		return
	var r: Dictionary = Propagation.evaluate(ev, global_position + Vector3.UP * 0.1,
		global_position, T.prey_k_air, T.prey_k_ground)
	var sa: float = r["s_air"]
	var sg: float = r["s_ground"]
	var ground_only: bool = ev.type == SE.Type.POUNCE or ev.type == SE.Type.DODGE
	var s: float = sg if ground_only else maxf(sa, sg)
	var band := Propagation.band(s)
	if band == 0:
		return
	var level := _reaction(ev, band)
	if level == 0:
		return
	var now := _now()
	if s >= _loud_s or now - _loud_t > 3.0:
		_loud_s = s
		_loud_pos = ev.origin
		_loud_t = now
	# Cornered: two different tribe sources at close strength within 1.5 s, >90 deg apart.
	if band == 3:
		var flat: Vector3 = ev.origin - global_position
		flat.y = 0.0
		_close.append({"t": now, "id": ev.source_id, "dir": flat.normalized()})
		_close = _close.filter(func(c: Dictionary) -> bool: return now - float(c["t"]) <= 1.5)
		if state != S.BOLT and state != S.PANIC and _is_cornered():
			_enter(S.PANIC)
			return
	match state:
		S.HIDE:
			# Only a CLOSE sound keeps it hiding; in a grotto this small, mid-strength
			# footsteps would otherwise keep it in the crevice forever.
			if band >= 3:
				_timer = 0.0
		S.BOLT, S.PANIC:
			pass
		_:
			if level == 2:
				_trigger(true)
			elif state == S.ALERT:
				_timer = 0.0
			else:
				_trigger(false)

func _is_cornered() -> bool:
	for i in _close.size():
		for j in range(i + 1, _close.size()):
			if _close[i]["id"] != _close[j]["id"] \
					and (_close[i]["dir"] as Vector3).angle_to(_close[j]["dir"]) > PI * 0.5:
				return true
	return false

## Entering Alert or Bolt three times within 20 s sends the prey to Hide instead.
func _trigger(bolt: bool) -> void:
	var now := _now()
	_entries = _entries.filter(func(t: float) -> bool: return now - t <= 20.0)
	_entries.append(now)
	if _entries.size() >= 3:
		_enter(S.HIDE)
	else:
		_enter(S.BOLT if bolt else S.ALERT)

# ---- states ---------------------------------------------------------------

func _enter(next: int) -> void:
	state = next
	_timer = 0.0
	_feeding = false
	match next:
		S.UNAWARE:
			_spot_i = (_spot_i + 1) % _spots.size()
		S.ALERT:
			SensoryBus.emit_preset("prey_chirp", global_position, entity_id)
		S.BOLT:
			_bolt_time = 0.0
			_bolt_dist = 0.0
			_goal = _farthest_flee_node(_loud_pos if _loud_t > -50.0 else global_position)
		S.HIDE:
			_hid = false
			_goal = _nearest(cave.marker_positions("hide_crevice"))
		S.PANIC:
			_close.clear()

func _farthest_flee_node(from: Vector3) -> Vector3:
	var best: Vector3 = global_position
	var best_d := -1.0
	for p in cave.marker_positions("flee_node"):
		var d := (p as Vector3).distance_to(from)
		if d > best_d:
			best_d = d
			best = p
	return best

func _nearest(points: Array) -> Vector3:
	var best: Vector3 = global_position
	var best_d := INF
	for p in points:
		var d := (p as Vector3).distance_to(global_position)
		if d < best_d:
			best_d = d
			best = p
	return best

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	if static_test:
		_tick("prey_feed", delta)
		return
	match state:
		S.UNAWARE:
			if _feeding:
				_tick("prey_feed", delta)
				_feed_left -= delta
				if _feed_left <= 0.0:
					_spot_i = (_spot_i + 1) % _spots.size()
					_feeding = false
			else:
				_tick("prey_step", delta)
				if _move_toward(_spots[_spot_i], T.prey_walk_speed, delta):
					_feeding = true
					_feed_left = randf_range(4.0, 8.0)
		S.ALERT:
			_face(_loud_pos)
			_tick("prey_breath", delta)
			_timer += delta
			if _timer >= T.prey_alert_time:
				_enter(S.UNAWARE)
		S.BOLT:
			_tick("prey_scrabble", delta)
			var before := global_position
			var arrived := _move_toward(_goal, T.prey_bolt_speed, delta)
			_bolt_dist += before.distance_to(global_position)
			_bolt_time += delta
			if arrived or _bolt_time >= T.prey_bolt_time or _bolt_dist >= 15.0:
				_enter(S.ALERT)
		S.HIDE:
			if not _hid:
				_tick("prey_step", delta)
				if _move_toward(_goal, T.prey_walk_speed * 2.0, delta):
					_hid = true
			else:
				_tick("prey_hide_breath", delta)
				_timer += delta
				if _timer >= T.prey_hide_time:
					_entries.clear()
					_enter(S.UNAWARE)
		S.PANIC:
			_timer += delta
			if _timer >= T.prey_panic_time:
				_enter(S.BOLT)

func _tick(preset: String, delta: float) -> void:
	if preset == "prey_step" and cave.has_method("in_pool") and cave.in_pool(global_position):
		preset = "prey_wade"
	var interval: float = float(T.intervals.get(preset, 0.5))
	_acc[preset] = float(_acc.get(preset, 0.0)) + delta
	if _acc[preset] >= interval:
		_acc[preset] = 0.0
		SensoryBus.emit_preset(preset, global_position, entity_id)

func _face(p: Vector3) -> void:
	var to: Vector3 = p - global_position
	to.y = 0.0
	if to.length() > 0.1:
		rotation.y = atan2(-to.x, -to.z)

## Generated terrain: the straight-line shortcut can clip a wall corner the walkable grid does
## not contain, which froze prey in place. Follow the navigation path (always on open cells).
var _path: Array = []
var _path_goal := Vector3(INF, 0.0, INF)

func _follow_nav_path(goal: Vector3, speed: float, delta: float) -> bool:
	if _path.is_empty() or goal.distance_to(_path_goal) > 0.6:
		_path = cave.path_points(global_position, goal, false)
		_path_goal = goal
		if _path.is_empty():
			return true
	var step := speed * delta
	if cave.has_method("in_pool") and cave.in_pool(global_position):
		step *= T.prey_wade_mult
	while step > 0.0 and not _path.is_empty():
		var nxt: Vector3 = _path[0]
		var to: Vector3 = nxt - global_position
		to.y = 0.0
		if to.length() <= step:
			global_position = Vector3(nxt.x, 0.0, nxt.z)
			step -= to.length()
			_path.pop_front()
		else:
			global_position += to.normalized() * step
			rotation.y = atan2(-to.x, -to.z)
			step = 0.0
	return _path.is_empty()

func _open_at(p: Vector3) -> bool:
	var c: Vector2i = cave.world_to_cell(p)
	return cave.is_open(c.x, c.y)

## Walks toward goal along the cave's route. Returns true on arrival.
func _move_toward(goal: Vector3, speed: float, delta: float) -> bool:
	var to: Vector3 = goal - global_position
	to.y = 0.0
	if to.length() < 0.1:
		return true
	if cave.has_method("is_terrain"):
		return _follow_nav_path(goal, speed, delta)
	var eye := Vector3.UP * 0.2
	var step_goal: Vector3 = goal
	if not Propagation.has_los(global_position + eye, goal + eye):
		step_goal = cave.air_path(global_position, goal)["first"]
	var dir: Vector3 = step_goal - global_position
	dir.y = 0.0
	if dir.length() < 0.01:
		return true
	dir = dir.normalized()
	var next: Vector3 = global_position + dir * minf(speed * delta, to.length())
	if _open_at(next):
		global_position = next
	else:
		# Blocked by a wall corner (smooth generated rock cuts corners): slide along an axis
		# instead of freezing, and failing that step toward the middle of the standing cell.
		var moved := false
		for alt in [Vector3(next.x, 0.0, global_position.z), Vector3(global_position.x, 0.0, next.z)]:
			if _open_at(alt) and alt.distance_to(global_position) > 0.001:
				global_position = alt
				moved = true
				break
		if not moved:
			var c: Vector2i = cave.world_to_cell(global_position)
			var mid: Vector3 = cave.cell_center(c)
			var back := Vector3(mid.x - global_position.x, 0.0, mid.z - global_position.z)
			if back.length() > 0.02:
				global_position += back.normalized() * minf(speed * delta, back.length())
	rotation.y = atan2(-dir.x, -dir.z)
	return false

# ---- being caught ---------------------------------------------------------

## Called by the player's pounce hit check. Returns true if it landed.
func on_pounced(_player: Node3D) -> bool:
	if state == S.BOLT:
		return false
	SensoryBus.emit_preset("prey_chirp", global_position, entity_id)
	var f: Node3D = FoodScript.new()
	f.cave = cave
	get_parent().add_child(f)
	f.global_position = global_position
	NetSync.food_added(f)  # again, now that it has its position
	remove_from_group("prey")
	NetSync.entity_removed(entity_id)
	queue_free()
	return true
