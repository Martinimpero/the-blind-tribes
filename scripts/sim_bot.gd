extends Node
## Plays a whole session on the local player (used by tests/run_sim.ps1, one bot per peer).
## It uses only what a human has: the same controls (through the player's test hooks), the
## cave's walkable routes, and what is visible in the world. Priorities each tick:
## rescue a downed teammate > flee the predator > heal in the start chamber > carry food home >
## fetch a carcass > stalk and pounce prey. Logs a transcript; the host prints the result.

const TIMEOUT := 420.0

var p: Node
var cave: Node3D
var t: float = 0.0
var _path: Array = []
var _repath: float = 0.0
var _press: int = 0
var _pounce_wait: float = 0.0
var _log_t: float = 0.0
var _last_pos: Vector3 = Vector3.ZERO
var _stuck_t: float = 0.0
var _nudge: float = 0.0
var _call_t: float = 0.0
var _states: Dictionary = {}
var _kills: int = 0
var _done: bool = false
var _end_at: float = -1.0
var _dbg_t: float = 0.0

func _ready() -> void:
	cave = get_tree().get_first_node_in_group("cave")

func _label(pl: Node) -> String:
	return "P%d" % pl.entity_id

func _physics_process(delta: float) -> void:
	if _done:
		return
	if NetSession.bot_mode and NetSession.mode != "client" and t > 0.0:
		print("BOT: host gone, leaving")
		get_tree().quit(0)
		return
	if p == null:
		for q in get_tree().get_nodes_in_group("players"):
			if q.is_local:
				p = q
				p.test_drive = true
		return
	if multiplayer.is_server() and not SensoryBus.entities.has(2):
		return
	t += delta
	_track_states()
	var ch := get_tree().get_first_node_in_group("chamber")
	if ch != null and (ch.won or ch.lost) and _end_at < 0.0:
		_end_at = t + 2.0
		if multiplayer.is_server():
			_result("WON" if ch.won else "LOST", ch)
	if t > TIMEOUT and _end_at < 0.0 and not NetSession.bot_mode:
		_end_at = t + 1.0
		if multiplayer.is_server():
			_result("TIMEOUT", ch)
	if _end_at >= 0.0 and t >= _end_at:
		_done = true
		get_tree().quit(0)
		return
	_think(delta, ch)
	if t - _log_t >= 10.0:
		_log_t = t
		_status(ch)

func _result(what: String, ch: Node) -> void:
	print("SIM RESULT %s after %.0f s (wall %.0f s), food %d/%d" % [what, t, Time.get_ticks_msec() / 1000.0, ch.count if ch != null else -1, 2])
	for q in get_tree().get_nodes_in_group("players"):
		print("SIM FINAL %s %s hits=%d" % [_label(q), q.health.state_name(), q.hits])

func _status(ch: Node) -> void:
	var pred := get_tree().get_first_node_in_group("predator")
	var fs := ""
	for f in get_tree().get_nodes_in_group("food"):
		fs += " food@(%.1f,%.1f)" % [f.global_position.x, f.global_position.z]
	print("SIM   %s crawl=%s mode=%s dir=%s interact=%s%s" % [_label(p), p.crawling, p.current_mode, p.test_dir, p.test_interact, fs])
	print("SIM t=%3.0f %s at (%.1f,%.1f) %s%s food=%d preyleft=%d pred=%s d=%.1f" % [t, _label(p),
		p.global_position.x, p.global_position.z, p.health.state_name(),
		" carrying" if p.carrying else "", ch.count if ch != null else -1,
		get_tree().get_nodes_in_group("prey").size(),
		String(pred.S.keys()[pred.state]) if pred != null else "-",
		pred.global_position.distance_to(p.global_position) if pred != null else -1.0])

func _track_states() -> void:
	for q in get_tree().get_nodes_in_group("players"):
		var s: String = q.health.state_name()
		if _states.get(q.entity_id, "Healthy") != s:
			print("SIM EVENT t=%.1f %s -> %s" % [t, _label(q), s])
		_states[q.entity_id] = s

func _other() -> Node:
	for q in get_tree().get_nodes_in_group("players"):
		if q != p:
			return q
	return null

# ---- decisions ----------------------------------------------------------------------------

func _think(delta: float, ch: Node) -> void:
	p.test_interact = _press > 0
	_press = maxi(_press - 1, 0)
	_pounce_wait = maxf(_pounce_wait - delta, 0.0)
	if p.dead:
		_stop()
		return
	if p.downed:
		_stop()
		_call_t -= delta
		if _call_t <= 0.0:
			_call_t = 6.0
			SensoryBus.request_action(p.entity_id, "tribe_danger")
		return
	var mate := _other()
	var pred := get_tree().get_first_node_in_group("predator")
	var deposit: Vector3 = cave.get_node("deposit").global_position
	# 1. rescue
	if mate != null and mate.downed and not mate.dead and not p.carrying:
		if _dist(mate.global_position) > 0.8:
			_go(mate.global_position, "walk")
		else:
			_stop()
			p.test_interact = true
		return
	# 2. flee
	if pred != null and pred.state >= pred.S.HUNT and _dist(pred.global_position) < 6.0:
		if _dist(deposit) > 1.5:
			_go(deposit, "walk")
		else:
			_stop()  # sit still in the chamber: no footsteps for it to hear
		return
	# 3. heal
	if p.injured and not p.carrying:
		if cave.in_start_chamber(p.global_position):
			_stop()
		else:
			_go(deposit, "walk")
		return
	# 4. carry home (standing). At the mouth of a crawlspace, put it down: from there it is pushed.
	if p.carrying:
		if _low_ahead(deposit, 1.0 if cave.has_method("is_terrain") else 2.5):   # drop at the real mouth
			_stop()
			if _press == 0:
				_press = 3
		else:
			_go(deposit, "walk")
		return
	# 4b. Leaving the chamber: wait until the predator is on patrol and far from the tunnel mouth.
	if cave.in_start_chamber(p.global_position) and pred != null and not p.carrying:
		var mouth := Vector3(6.0, 0.0, -12.0)
		if cave.get("mouth") != null:
			mouth = cave.get("mouth")
		if pred.state != pred.S.PATROL or pred.global_position.distance_to(mouth) < (10.0 if cave.has_method("is_terrain") else 22.0):
			_stop()
			return
	# 5. carcass: carry it while the way home is walkable, push it (crawling) where it is not.
	var best_food: Node3D = null
	for f in get_tree().get_nodes_in_group("food"):
		if best_food == null or _dist(f.global_position) < _dist(best_food.global_position):
			best_food = f
	if best_food != null:
		var fp: Vector3 = best_food.global_position
		var fpath: Array = cave.path_points(fp, deposit, false)
		var must_push: bool = _is_low(fp) or (p.crawling and _dist(fp) < 1.6)  # still in the tunnel: keep pushing
		for i in mini(fpath.size(), 8):
			if _is_low(fpath[i]):
				must_push = true
		if t - _dbg_t > 5.0:
			_dbg_t = t
			print("SIM DBG %s food (%.1f,%.1f) low=%s pathlen=%d must_push=%s crawling=%s carrying=%s" % [_label(p), fp.x, fp.z, _is_low(fp), fpath.size(), must_push, p.crawling, p.carrying])
		# Pushing needs room behind the carcass; against a wall (or in rock) carry it instead.
		if must_push and not _is_low(fp) and not p.crawling and fpath.size() > 0:
			var w2: Vector3 = fpath[mini(fpath.size() - 1, 2)]
			var d2 := Vector3(w2.x - fp.x, 0.0, w2.z - fp.z).normalized()
			var bc: Vector2i = cave.world_to_cell(fp - d2 * 0.8)
			if not cave.is_open(bc.x, bc.y):
				must_push = false
		if must_push and fpath.size() > 0:
			_push(best_food, fpath)
		elif _dist(fp) < 0.9:
			_stop()
			if _press == 0:
				_press = 3
		else:
			_go(fp, "walk")
		return
	# 6. prey
	var target: Node3D = null
	for q in get_tree().get_nodes_in_group("prey"):
		if q.state == 3:
			continue  # hiding in a crawl-only crevice: leave it be
		if target == null or _dist(q.global_position) < _dist(target.global_position):
			target = q
	if target == null:
		_stop()
		return
	var d := _dist(target.global_position)
	if d <= 3.2 and _pounce_wait <= 0.0 and target.state != 2:
		_face(target.global_position)
		p.test_dir = Vector2.ZERO
		p.test_pounce = true
		_pounce_wait = 2.5
		return
	_go(target.global_position, "creep" if (d < 9.0 or _pred_near(25.0)) else "walk")

func _pred_near(r: float) -> bool:
	var pred := get_tree().get_first_node_in_group("predator")
	return pred != null and _dist(pred.global_position) < r

func _dist(v: Vector3) -> float:
	return Vector2(v.x - p.global_position.x, v.z - p.global_position.z).length()

func _stop() -> void:
	p.test_dir = Vector2.ZERO
	_path.clear()
	p.test_crawl = false

func _face(pos: Vector3) -> void:
	var to: Vector3 = pos - p.global_position
	if Vector2(to.x, to.z).length() > 0.05:
		p.rotation.y = atan2(-to.x, -to.z)

func _is_low(v: Vector3) -> bool:
	var c: Vector2i = cave.world_to_cell(v)
	return not cave.is_open_big(c.x, c.y)

## True if the route from here to goal goes through a crawlspace within the next `metres`.
func _low_ahead(goal: Vector3, metres: float) -> bool:
	var path: Array = cave.path_points(p.global_position, goal, false)
	var walked := 0.0
	var prev: Vector3 = p.global_position
	for q in path:
		walked += Vector2(q.x - prev.x, q.z - prev.z).length()
		prev = q
		if walked > metres:
			break
		if _is_low(q):
			return true
	return false

## Pushing a carcass: crawl behind it, face along the route, hold interact and move forward.
const PUSH_LOOKAHEAD := 2.5

func _push(food: Node3D, fpath: Array) -> void:
	p.test_crawl = true
	p.test_mode = "crawl"
	var fp: Vector3 = food.global_position
	var w: Vector3 = fp
	# Aim at a point a few metres down the route, not at the next cell: the carcass follows
	# where the pusher faces, so a short, diagonal aim jams it against the tunnel mouth corner.
	for q in fpath:
		w = q
		if Vector2(q.x - fp.x, q.z - fp.z).length() > PUSH_LOOKAHEAD:
			break
	# Handcrafted cave: the crawl tunnel is 1.5 m wide and the carcass follows the pusher's
	# facing, so first slide it sideways onto the tunnel axis, then push it straight in.
	if not cave.has_method("is_terrain") and fp.z > -12.1 and fp.z < -6.0 and Vector2(fp.x - 6.0, fp.z + 12.0).length() < 8.0:
		if absf(fp.x - 6.0) > 0.25:
			w = Vector3(6.0, 0.0, fp.z) if fp.z < -11.3 else Vector3(6.0, 0.0, -11.4)
		else:
			w = Vector3(6.0, 0.0, -15.0)
	var dir := Vector3(w.x - fp.x, 0.0, w.z - fp.z).normalized()
	var behind: Vector3 = fp - dir * 0.6
	if not p.crawling:
		p.test_dir = Vector2.ZERO  # wait for the crawl toggle to take effect
		return
	if _dist(behind) > 0.3:
		p.test_interact = false  # get behind it first, without pushing
		if _dist(behind) < 2.5:
			_face(behind)
			p.test_dir = Vector2(0, -1)
		else:
			_go(behind, "crawl")
		return
	_face(w)
	p.test_dir = Vector2(0, -1)
	p.test_interact = true

func _go(goal: Vector3, mode: String) -> void:
	_repath -= get_physics_process_delta_time()
	if _path.is_empty() or _repath <= 0.0:
		_path = cave.path_points(p.global_position, goal, false)
		_repath = 0.6
	while not _path.is_empty() and _dist(_path[0]) < 0.45:
		_path.pop_front()
	if _path.is_empty():
		p.test_dir = Vector2.ZERO
		if t - _dbg_t > 5.0:
			_dbg_t = t
			print("SIM DBG %s no route from (%.1f,%.1f) to (%.1f,%.1f) mode=%s" % [_label(p), p.global_position.x, p.global_position.z, goal.x, goal.z, mode])
		return
	# Crawl through anything the standing body cannot pass (here or two metres ahead).
	var low := _is_low(p.global_position)
	var walked := 0.0
	var prev: Vector3 = p.global_position
	for q in _path:
		walked += Vector2(q.x - prev.x, q.z - prev.z).length()
		prev = q
		if walked > 2.0:
			break
		if _is_low(q):
			low = true
	p.test_crawl = low and not p.carrying
	p.test_mode = "crawl" if p.test_crawl else mode
	_face(_path[0])
	p.test_dir = Vector2(0, -1)
	_stuck_t += get_physics_process_delta_time()
	if _stuck_t >= 2.0:
		if p.global_position.distance_to(_last_pos) < 0.3:
			_nudge = 0.5
		_last_pos = p.global_position
		_stuck_t = 0.0
	if _nudge > 0.0:
		_nudge -= get_physics_process_delta_time()
		p.test_dir = Vector2(1, -0.3)
