extends Node
## Autoload. State replication for two peers (Spec L).
##
## Authority: each client predicts its OWN player's movement and streams it to the host, which
## validates the speed and keeps the position of the puppet. Everything else is host
## authoritative: AI, food, health, rescue, deposits. The host streams a snapshot at 20 Hz.
## All sends go through NetSession.later() so the latency simulation covers them.

const Tuning = preload("res://resources/tuning.gd")
const FoodScript = preload("res://scripts/food.gd")

const SEND_HZ := 20.0

var T := Tuning.get_default() as Tuning
var corrections: int = 0          # host: how many client moves were rejected
var wall_rejections: int = 0      # host: ... of which because the step crossed a wall
var snapshots_received: int = 0   # client

var _acc: float = 0.0
var _next_food_id: int = 1
var _targets: Dictionary = {}     # Node -> [pos, yaw] smoothed toward on clients
var _last_c_time: Dictionary = {}   # player slot -> time of its last move packet
var _foods: Dictionary = {}       # net id -> food node

func _ready() -> void:
	NetSession.peer_joined.connect(_on_peer_joined)

## Forget everything about the previous session (the world scene is built again).
func reset() -> void:
	_foods.clear()
	_targets.clear()
	_next_food_id = 1
	_acc = 0.0

func _local_player() -> Node:
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_local:
			return p
	return null

func _player_by_id(id: int) -> Node:
	var e = SensoryBus.entities.get(id)
	return e if e != null and is_instance_valid(e) else null

func _on_peer_joined(id: int) -> void:
	var main := get_tree().get_first_node_in_group("world")
	if main != null and main.has_method("spawn_player_for_slot"):
		main.spawn_player_for_slot(NetSession.slot_of(id))

# ---- client -> host: own movement, validated -----------------------------------------------

func _physics_process(delta: float) -> void:
	if not NetSession.has_remote_peer() or get_tree().get_first_node_in_group("world") == null:
		return
	_acc += delta
	if _acc < 1.0 / SEND_HZ:
		return
	_acc = 0.0
	if multiplayer.is_server():
		_send_snapshot()
	else:
		_send_own_state()

func _send_own_state() -> void:
	var p := _local_player()
	if p == null:
		return
	var flags := 0
	flags |= 1 if p.is_moving else 0
	flags |= 2 if p.crawling else 0
	flags |= 4 if p.is_lunging() else 0
	flags |= 8 if p.interact_held() else 0
	flags |= ["creep", "walk", "run", "crawl"].find(p.current_mode) << 4
	flags |= 64 if p.clinging else 0
	flags |= 128 if p.gliding else 0
	var pos: Vector3 = p.global_position
	var yaw: float = p.rotation.y
	var pitch: float = p._pitch
	var up: Vector3 = p.cling_up
	var fwd: Vector3 = -p.global_transform.basis.z
	NetSession.later(func() -> void:
		if NetSession.has_remote_peer():
			_c_state.rpc_id(1, pos, yaw, pitch, flags, up, fwd))

## A guest hunter's melee strike: the host decides what it hits.
func send_melee(dir: Vector3) -> void:
	NetSession.later(func() -> void:
		if NetSession.has_remote_peer():
			_c_melee.rpc_id(1, dir))

@rpc("any_peer", "call_remote", "reliable")
func _c_melee(dir: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var puppet := _player_by_id(NetSession.slot_of(multiplayer.get_remote_sender_id()))
	if puppet != null and puppet.role == "hunter" and not puppet.incapacitated:
		puppet._check_melee_hit(dir)

## Interact press is an edge, so it is reliable.
func send_interact_press() -> void:
	NetSession.later(func() -> void:
		if NetSession.has_remote_peer():
			_c_interact.rpc_id(1))

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _c_state(pos: Vector3, yaw: float, pitch: float, flags: int, up: Vector3 = Vector3.UP, fwd: Vector3 = Vector3.FORWARD) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var slot := NetSession.slot_of(sender)
	var puppet := _player_by_id(slot)
	if puppet == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var dt := clampf(now - float(_last_c_time.get(slot, 0.0)), 0.016, 0.5)
	_last_c_time[slot] = now
	if puppet.incapacitated:
		_maybe_correct(sender, puppet, pos, 0.4)
		return
	# Validation: the fastest legal motion is a lunge or dodge (~8 m/s), with slack for jitter.
	var from: Vector3 = puppet.global_position
	var flat := Vector2(pos.x - from.x, pos.z - from.z).length()
	if flat > 8.0 * dt * 1.6 + 0.4 or absf(pos.y - from.y) > 3.0:
		corrections += 1
		_send_correction(sender, from)
		return
	# Walls: the step may not cross solid cave geometry (layer 1).
	var lift := (up.normalized() if (flags & 64) != 0 and up.length() > 0.5 else Vector3.UP) * 0.3   # a clinger's body stands on its surface, not on the floor
	var q := PhysicsRayQueryParameters3D.create(from + lift, pos + lift, 1)
	if not puppet.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		corrections += 1
		wall_rejections += 1
		_send_correction(sender, from)
		return
	puppet.global_position = pos
	puppet.apply_net_orientation((flags & 64) != 0, up, fwd, yaw)
	puppet.net_pitch = pitch
	puppet.net_gliding = (flags & 128) != 0
	puppet.is_moving = (flags & 1) != 0
	puppet.crawling = (flags & 2) != 0
	puppet.net_lunging = (flags & 4) != 0
	puppet.net_interact_held = (flags & 8) != 0
	puppet.current_mode = ["creep", "walk", "run", "crawl"][(flags >> 4) & 3]

func _maybe_correct(peer: int, puppet: Node, pos: Vector3, tol: float) -> void:
	if Vector2(pos.x - puppet.global_position.x, pos.z - puppet.global_position.z).length() > tol:
		_send_correction(peer, puppet.global_position)

func _send_correction(peer: int, pos: Vector3) -> void:
	NetSession.later(func() -> void:
		if NetSession.has_remote_peer() and peer in multiplayer.get_peers():
			_h_correct.rpc_id(peer, pos))

@rpc("any_peer", "call_remote", "reliable")
func _c_interact() -> void:
	if multiplayer.is_server():
		var puppet := _player_by_id(NetSession.slot_of(multiplayer.get_remote_sender_id()))
		if puppet != null:
			puppet.net_interact_pressed = true

@rpc("authority", "call_remote", "reliable")
func _h_correct(pos: Vector3) -> void:
	var p := _local_player()
	if p != null:
		p.snap_to(pos)

# ---- host -> client: world snapshot ------------------------------------------------------------

func _send_snapshot() -> void:
	var creatures := {}
	for g in ["prey", "predator"]:
		for n in get_tree().get_nodes_in_group(g):
			creatures[n.entity_id] = [n.global_position, n.rotation.y, n.state]
	var players := {}
	for p in get_tree().get_nodes_in_group("players"):
		var h: Node = p.health
		var rescuing_id: int = p.rescuing.entity_id if p.rescuing != null and is_instance_valid(p.rescuing) else 0
		var held_id: int = p.held_food.net_id if p.held_food != null and is_instance_valid(p.held_food) else 0
		players[p.entity_id] = [p.global_position, p.rotation.y, h.state, p.hits, h.bleed_left,
			h.revive_progress, h.rest_progress, p.carrying, held_id, rescuing_id, p.pushing,
			p.is_moving, p.crawling, p.current_mode, p.clinging, p.cling_up, -p.global_transform.basis.z]
	var foods := {}
	for f in get_tree().get_nodes_in_group("food"):
		foods[f.net_id] = f.global_position
	var count := 0
	var won := false
	var ch := get_tree().get_first_node_in_group("chamber")
	if ch != null:
		count = ch.count
		won = ch.won
	var snap := {"c": creatures, "p": players, "f": foods, "n": count, "w": won}
	NetSession.later(func() -> void:
		if NetSession.has_remote_peer():
			_h_snapshot.rpc(snap))

@rpc("authority", "call_remote", "unreliable_ordered")
func _h_snapshot(s: Dictionary) -> void:
	if get_tree().get_first_node_in_group("cave") == null:
		return  # still loading the world (or back in the lobby)
	snapshots_received += 1
	for id in s["c"]:
		var n := _player_by_id(id)
		if n != null:
			var e: Array = s["c"][id]
			_targets[n] = [e[0], e[1]]
			n.state = e[2]
	for fid in s["f"]:
		var f: Node = _foods.get(fid)
		if f == null or not is_instance_valid(f):
			f = _spawn_food(fid, s["f"][fid])
		_targets[f] = [s["f"][fid], 0.0]
	for id in s["p"]:
		var p := _player_by_id(id)
		if p == null:
			continue
		var e: Array = s["p"][id]
		var h: Node = p.health
		h.state = e[2]
		p.hits = e[3]
		h.bleed_left = e[4]
		h.revive_progress = e[5]
		h.rest_progress = e[6]
		p.injured = e[2] == h.State.INJURED or e[2] == h.State.DOWNED
		p.downed = e[2] == h.State.DOWNED
		p.dead = e[2] == h.State.DEAD
		p.carrying = e[7]
		p.held_food = _foods.get(e[8]) if e[8] != 0 else null
		p.rescuing = _player_by_id(e[9]) if e[9] != 0 else null
		p.pushing = e[10]
		if not p.is_local:
			_targets[p] = [e[0], e[1], e[14], e[15], e[16]]
			p.is_moving = e[11]
			p.crawling = e[12]
			p.current_mode = e[13]
	var ch := get_tree().get_first_node_in_group("chamber")
	if ch != null and (ch.count != s["n"] or ch.won != s["w"]):
		ch.count = s["n"]
		ch.won = s["w"]
		ch._refresh()

func _process(delta: float) -> void:
	if multiplayer.is_server():
		return
	var k := clampf(delta * 14.0, 0.0, 1.0)
	for n in _targets.keys():
		if not is_instance_valid(n) or not n.is_inside_tree():
			_targets.erase(n)
			continue
		var t: Array = _targets[n]
		var pos: Vector3 = t[0]
		if n.global_position.distance_to(pos) > 4.0:
			n.global_position = pos
		else:
			n.global_position = n.global_position.lerp(pos, k)
		if n.is_in_group("players") and t.size() > 4:
			n.apply_net_orientation(t[2], t[3], t[4], t[1], k)
		elif n is Node3D and not (n.is_in_group("food")):
			n.rotation.y = lerp_angle(n.rotation.y, t[1], k)

# ---- spawn / remove (reliable) -------------------------------------------------------------

## Host: every carcass gets a net id when it is created.
func food_register(f: Node3D) -> void:
	if f.net_id == 0 and multiplayer.is_server():
		f.net_id = _next_food_id
		_next_food_id += 1
	if f.net_id != 0:
		_foods[f.net_id] = f

## Host: tells the client a carcass appeared (called once it has its position).
func food_added(f: Node3D) -> void:
	food_register(f)
	if multiplayer.is_server() and NetSession.has_remote_peer():
		var id: int = f.net_id
		var pos: Vector3 = f.global_position
		NetSession.later(func() -> void:
			if NetSession.has_remote_peer():
				_h_food_spawn.rpc(id, pos))

func food_removed(f: Node3D) -> void:
	if multiplayer.is_server() and NetSession.has_remote_peer():
		var id: int = f.net_id
		NetSession.later(func() -> void:
			if NetSession.has_remote_peer():
				_h_food_remove.rpc(id))

## Host: tells the guest a new prey exists (it was just created and has its start position).
func prey_added(prey: Node3D) -> void:
	if multiplayer.is_server() and NetSession.has_remote_peer():
		var id: int = prey.entity_id
		var spot: int = prey.start_spot
		NetSession.later(func() -> void:
			if NetSession.has_remote_peer():
				_h_prey_spawn.rpc(id, spot))

@rpc("authority", "call_remote", "reliable")
func _h_prey_spawn(id: int, spot: int) -> void:
	var cave := get_tree().get_first_node_in_group("cave")
	var world := get_tree().get_first_node_in_group("world")
	if cave == null or world == null or _player_by_id(id) != null:
		return
	var prey: Node3D = load("res://scripts/prey_brain.gd").new()
	prey.cave = cave
	prey.start_spot = spot
	prey.remote_id = id
	world.add_child(prey)

func entity_removed(entity_id: int) -> void:
	if multiplayer.is_server() and NetSession.has_remote_peer():
		NetSession.later(func() -> void:
			if NetSession.has_remote_peer():
				_h_entity_gone.rpc(entity_id))

func _spawn_food(id: int, pos: Vector3) -> Node:
	var cave := get_tree().get_first_node_in_group("cave")
	var f: Node3D = FoodScript.new()
	f.cave = cave
	f.net_id = id
	cave.get_parent().add_child(f)
	f.global_position = pos
	_foods[id] = f
	return f

@rpc("authority", "call_remote", "reliable")
func _h_food_spawn(id: int, pos: Vector3) -> void:
	if not _foods.has(id) or not is_instance_valid(_foods[id]):
		_spawn_food(id, pos)

@rpc("authority", "call_remote", "reliable")
func _h_food_remove(id: int) -> void:
	var f: Node = _foods.get(id)
	_foods.erase(id)
	if f != null and is_instance_valid(f):
		f.remove_from_group("food")
		f.queue_free()

@rpc("authority", "call_remote", "reliable")
func _h_entity_gone(id: int) -> void:
	var n := _player_by_id(id)
	if n != null:
		n.remove_from_group("prey")
		n.queue_free()
