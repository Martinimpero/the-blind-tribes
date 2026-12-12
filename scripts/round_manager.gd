extends CanvasLayer
## Round manager (stage 1 of the hide-and-seek transition): replaces the start chamber and the food session.
## One round: HIDING (hiders get away, the hunter is held back and hears nothing) -> HUNT (the hunter is released,
## hiders are caught or survive until the timer ends) -> ENDED (result screen). Host authoritative; the guest gets
## the state a few times a second. Solo play is a host with no client.
## All numbers are PROVISIONAL starting hypotheses, to be tuned in prototypes.
##
## Alone, the human is a hider and the AI predator is the hunter (a catch is one predator hit). With a second player,
## that player is a hider and the host is the HUNTER (a human hunter replaces the AI predator; a catch is a touch).
## Role rotation between rounds is later work. The hunter is the host for now, because the host validates catches.
## Hiding in the start chamber (a room the hunter cannot enter) is not allowed: after nest_grace_s the hider counts as caught.

enum S { HIDING, HUNT, ENDED }

var is_round := true                # SessionUI reads the round instead of the food count
var cave: Node3D
var hide_s := 20.0                  # PROVISIONAL
var hunt_s := 180.0                 # PROVISIONAL
var nest_grace_s := 8.0             # PROVISIONAL

var state: int = S.HIDING
var t_left := 0.0
var hunter_won := false
var caught := 0
var total := 0
var won := false                    # "the session is over" for SessionUI (either side may have won the round)
var lost := false
var result_title := ""
var result_stats := ""

var _started := false
var _elapsed := 0.0
var _nest := {}
var _sync_acc := 0.0
var _top := Label.new()
var _role := Label.new()
var _warn := Label.new()

func _ready() -> void:
	add_to_group("round")
	for l in [_top, _role, _warn]:
		l.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0))
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 5)
		add_child(l)
	_top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_top.offset_top = 14
	_top.add_theme_font_size_override("font_size", 22)
	_role.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_role.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_role.offset_left = 16
	_role.offset_top = -40
	_warn.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_warn.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_warn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_warn.offset_top = -90
	_warn.add_theme_color_override("font_color", Color(1.0, 0.8, 0.4))
	_role.text = "You are a HIDER"

func state_name() -> String:
	return S.keys()[state]

func _hunter() -> Node:
	return get_tree().get_first_node_in_group("predator")

## The human hunter, if there is one.
func _hunter_player() -> Node:
	for p in get_tree().get_nodes_in_group("players"):
		if p.role == "hunter":
			return p
	return null

func _hiders(players: Array) -> Array:
	return players.filter(func(p: Node) -> bool: return p.role != "hunter")

func _alive(players: Array) -> Array:
	return players.filter(func(p: Node) -> bool: return not p.dead)

## Hold the hunter (AI or human) back, or release it.
func _hold(on: bool) -> void:
	var ai := _hunter()
	if ai != null:
		ai.frozen = on
	var hp := _hunter_player()
	if hp != null:
		hp.held = on

func _apply_roles(hunter_id: int) -> void:
	for p in get_tree().get_nodes_in_group("players"):
		p.set_role("hunter" if p.entity_id == hunter_id else "hider")

@rpc("authority", "call_remote", "reliable")
func _rm_roles(hunter_id: int) -> void:
	_apply_roles(hunter_id)

func _begin(players: Array) -> void:
	_started = true
	state = S.HIDING
	t_left = hide_s
	if players.size() >= 2:
		_apply_roles(1)                       # a human hunter: the host
		if NetSession.has_remote_peer():
			_rm_roles.rpc(1)
	var hiders := _hiders(players)
	total = hiders.size()
	_hold(true)
	var hunter: Node = _hunter()
	var hunter_pos := Vector3.ZERO
	var hp := _hunter_player()
	if hp != null:
		var wps: Array = cave.marker_positions("predator_waypoint") if cave != null and cave.has_method("marker_positions") else []
		if not wps.is_empty():
			hp.global_position = (wps[0] as Vector3) + Vector3.UP * 0.05
		hunter_pos = hp.global_position
	elif hunter != null:
		hunter_pos = hunter.global_position
	# Hiders start in different places far from the hunter and outside the nest (the start chamber).
	var spots: Array = []
	if cave != null and cave.has_method("marker_positions"):
		for p in cave.marker_positions("feeding_spot"):
			if not cave.in_start_chamber(p):
				spots.append(p)
	if spots.is_empty():
		return
	var from: Vector3 = hunter_pos
	spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_to(from) > b.distance_to(from))
	var chosen: Array = []
	for s in spots:
		var apart := true
		for c in chosen:
			if (c as Vector3).distance_to(s) < 8.0:
				apart = false
		if apart:
			chosen.append(s)
		if chosen.size() >= hiders.size():
			break
	hiders.sort_custom(func(a: Node, b: Node) -> bool: return a.entity_id < b.entity_id)
	for i in hiders.size():
		var pos: Vector3 = chosen[i % chosen.size()]
		var p: Node = hiders[i]
		p.global_position = pos + Vector3.UP * 0.05
		p.velocity = Vector3.ZERO
		var peer := NetSession.peer_of_slot(p.entity_id)
		if p.entity_id > 1 and peer > 1:
			_rm_place.rpc_id(peer, pos + Vector3.UP * 0.05)

@rpc("authority", "call_remote", "reliable")
func _rm_place(pos: Vector3) -> void:
	var p := NetSync._local_player()
	if p != null:
		p.snap_to(pos)

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	var players := get_tree().get_nodes_in_group("players")
	if players.is_empty():
		return
	if not _started:
		_begin(players)
	if state == S.ENDED:
		return
	_elapsed += delta
	t_left -= delta
	var hiders := _hiders(players)
	for p in hiders:
		if p.dead:
			continue
		if p.hits > 0 or p.downed:
			p.health.catch_now()
			continue
		if cave != null and cave.in_start_chamber(p.global_position):
			_nest[p] = float(_nest.get(p, 0.0)) + delta
			if float(_nest[p]) > nest_grace_s:
				p.health.catch_now()
		else:
			_nest[p] = 0.0
	var alive := _alive(hiders)
	caught = hiders.size() - alive.size()
	total = hiders.size()
	if state == S.HIDING:
		if t_left <= 0.0:
			state = S.HUNT
			t_left = hunt_s
			_hold(false)
	elif alive.is_empty():
		_end(true)
	elif t_left <= 0.0:
		_end(false)
	_sync_acc += delta
	if _sync_acc >= 0.25 and NetSession.has_remote_peer():
		_sync_acc = 0.0
		_rm_sync.rpc(state, t_left, hunter_won, caught, total)

func _end(hunter_wins: bool) -> void:
	state = S.ENDED
	hunter_won = hunter_wins
	_apply_end()
	if NetSession.has_remote_peer():
		_rm_sync.rpc(state, t_left, hunter_won, caught, total)

func _apply_end() -> void:
	won = true
	result_title = "THE HUNTER WINS" if hunter_won else "THE HIDERS SURVIVE"
	var m := int(_elapsed) / 60
	var s := int(_elapsed) % 60
	result_stats = "Hunt %d:%02d      Caught %d / %d" % [m, s, caught, total]

@rpc("authority", "call_remote", "unreliable")
func _rm_sync(st: int, tl: float, hw: bool, c: int, tot: int) -> void:
	state = st
	t_left = tl
	hunter_won = hw
	caught = c
	total = tot
	if st == S.ENDED and not won:
		_apply_end()

func _process(_delta: float) -> void:
	var secs := int(ceil(maxf(t_left, 0.0)))
	match state:
		S.HIDING:
			_top.text = "HIDE  %d s      the hunter is held back: get away and stay quiet" % secs
		S.HUNT:
			_top.text = "HUNT  %d:%02d      caught %d / %d" % [secs / 60, secs % 60, caught, total]
		S.ENDED:
			_top.text = result_title
	_warn.text = ""
	var me := NetSync._local_player()
	if me != null and cave != null and state != S.ENDED and cave.in_start_chamber(me.global_position):
		_warn.text = "Leave the nest: hiding here counts as caught"
	if me != null and me.dead and state != S.ENDED:
		_warn.text = "You were caught. The round goes on without you."
	if me != null:
		_role.text = "You are the HUNTER" if me.role == "hunter" else "You are a HIDER"
		if me.role == "hunter" and state == S.HIDING:
			_top.text = "HIDING PERIOD  %d s      you are held back and cannot hear: the hunt starts soon" % secs
