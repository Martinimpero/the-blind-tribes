extends CanvasLayer
class_name RoundManager
## Round manager (stage 1 of the hide-and-seek transition): replaces the start chamber and the food session.
## One round: HIDING (hiders get away, the hunter is held back and hears nothing) -> HUNT (the hunter is released,
## hiders are caught or survive until the timer ends) -> ENDED (result screen). Host authoritative; the guest gets
## the state a few times a second. Solo play is a host with no client.
## All numbers are PROVISIONAL starting hypotheses, to be tuned in prototypes.
##
## Alone, the human is a hider and the AI predator is the hunter (a catch is one predator hit). With two or more players,
## one human is the HUNTER (it replaces the AI predator; a catch is a touch) and the rest are hiders. The hunter changes every
## round (NetSession.hunter_slot_for_round); a guest hunter's strikes are validated by the host (NetSync.send_melee).
## Scoring (PROVISIONAL): the hunter gets 1 point per hider caught, every hider still free at the end gets 2.
## Hiding in the start chamber (a room the hunter cannot enter) is not allowed: after nest_grace_s the hider counts as caught.

const SoundBank = preload("res://scripts/sound_bank.gd")
const Tuning = preload("res://resources/tuning.gd")
const SE = preload("res://scripts/sensory_event.gd")
const Propagation = preload("res://scripts/propagation.gd")

enum S { HIDING, HUNT, ENDED }

var is_round := true                # SessionUI reads the round instead of the food count
var cave: Node3D
var hide_s := 20.0                  # PROVISIONAL
var hunt_s := 240.0                 # PROVISIONAL: 4 minutes (the lead asked for 3 to 5)
var nest_grace_s := 8.0             # PROVISIONAL

var state: int = S.HIDING
var t_left := 0.0
var hunter_won := false
var caught := 0
var total := 0
var hunter_slot := 1
var _human_round := false
var scores_text := ""
var won := false                    # "the session is over" for SessionUI (either side may have won the round)
var lost := false
var result_title := ""
var result_stats := ""
var report: Array = []              # one entry per player for the summary: {slot, hunter, fate, pts}
var next_votes := {}                # slot -> true: players who say they are ready for the next round (host reads it)
var _caught_at := {}                # hider slot -> seconds into the round when it was caught

var _started := false
var _elapsed := 0.0
var _nest := {}
var still_s := 30.0                 # PROVISIONAL: a hider who has not moved for this long gives itself away (lobby option, off by default)
var still_period_s := 5.0           # while it stays still, it calls this often
var _still := {}                    # hider -> {anchor, t, next_call}
var _sync_acc := 0.0
var _top := Label.new()
var _intro := Label.new()               # who brought what: shown while the hiders hide (loadouts are fixed once the round starts)
var _intro_t := 0.0
var _reveal := RoleReveal.new()          # the round-start card (role, map, brought abilities)
var _reveal_shown := false
var _role := Label.new()
var _warn := Label.new()
var _coach := Label.new()             # first-rounds coaching: one short tip at a time, only until the abilities are known
var _coach_t: float = 0.0
var _round_counted: int = -1
var _ability := Label.new()
var _bar := AbilityBar.new()
const ICONS := {"screech": "screech", "stomp": "stomp", "decoy": "decoy", "burst": "burst", "roar": "roar", "listen": "listen", "trail": "trail", "charge": "charge", "hush": "hush", "tongue": "tongue"}
var _vignette := ColorRect.new()      # red edges while wounded
var _was_dead := false
var _sting: AudioStreamPlayer
var _hitfx := HitFx.new()             # strike results are drawn and heard, not written (see hit_fx.gd)
var _hit_snd: AudioStreamPlayer
var _voice := VoiceHud.new()          # the talk cue (voice_hud.gd)
var _status := StatusFx.new()         # hush, nest and out-of-round cues (status_fx.gd)
var _cue: AudioStreamPlayer           # status sounds: heartbeat, hush in/out, listening hum, nest alarm
var _beat_t := 0.0
var _nest_t := 0.0
var _hush_prev := false
var _listen_prev := false
var _hit_prev: float = 0.0
const HIT_SOUNDS := {"hit_taken": "hit_flesh", "hit_caught": "caught_boom", "strike_hit": "strike_connect", "strike_caught": "caught_boom", "strike_miss": "whoosh_short"}
const VIGNETTE_SHADER := """shader_type canvas_item;
uniform float amount = 0.0;
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float v = smoothstep(0.5, 1.3, length(uv));
	COLOR = vec4(0.75, 0.08, 0.06, v * amount);
}"""

## Listening to the ground: cool blue edges and slow rings that spread from the middle of the screen (the ground carrying
## vibration to the hunter). It only colours the edges; the sensory view is not touched.
const LISTEN_SHADER := """shader_type canvas_item;
uniform float amount = 0.0;
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	float edge = smoothstep(0.45, 1.3, r);
	float rings = 0.5 + 0.5 * sin(r * 16.0 - TIME * 2.5);
	COLOR = vec4(0.35, 0.55, 1.0, amount * (edge * 0.28 + 0.07 * rings * smoothstep(1.15, 0.4, r)));
}"""
var _listen_rect := ColorRect.new()

func _ready() -> void:
	add_to_group("round")
	SensoryBus.event_received.connect(_score_event)
	if NetSession.autoplay != "":
		hide_s = 3.0                    # unattended smoke run: a very short round
		hunt_s = 8.0
		_smoke_watch()
	_intro.add_theme_stylebox_override("normal", UiTheme.hud_box())
	_intro.add_theme_color_override("font_color", UiTheme.TEXT)
	_intro.add_theme_font_size_override("font_size", 15)
	_intro.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_intro.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_intro.offset_top = 64
	_intro.visible = false
	add_child(_intro)
	add_child(_reveal)
	for l in [_top, _role, _warn, _ability]:
		l.add_theme_color_override("font_color", UiTheme.TEXT)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 3)
		l.add_theme_font_size_override("font_size", 15)
		add_child(l)
	_top.add_theme_stylebox_override("normal", UiTheme.hud_box())
	_role.add_theme_stylebox_override("normal", UiTheme.hud_box())
	_warn.add_theme_stylebox_override("normal", UiTheme.hud_box(UiTheme.ACCENT))
	_ability.add_theme_stylebox_override("normal", UiTheme.hud_box(UiTheme.ACCENT))
	_top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_top.offset_top = 14
	_top.add_theme_font_size_override("font_size", 20)
	_top.add_theme_color_override("font_color", UiTheme.ACCENT)
	_role.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_role.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_role.offset_left = 16
	_role.offset_top = -40
	var vs := Shader.new()
	vs.code = VIGNETTE_SHADER
	var vm := ShaderMaterial.new()
	vm.shader = vs
	_vignette.material = vm
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.color = Color(1, 1, 1, 1)
	add_child(_vignette)
	move_child(_vignette, 0)
	var lsh := Shader.new()
	lsh.code = LISTEN_SHADER
	var lm := ShaderMaterial.new()
	lm.shader = lsh
	_listen_rect.material = lm
	_listen_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_listen_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_listen_rect.color = Color(1, 1, 1, 1)
	add_child(_listen_rect)
	move_child(_listen_rect, 1)
	add_child(_hitfx)
	add_child(_status)
	add_child(_voice)
	_cue = AudioStreamPlayer.new()
	add_child(_cue)
	_hit_snd = AudioStreamPlayer.new()
	add_child(_hit_snd)
	_sting = AudioStreamPlayer.new()
	_sting.stream = SoundBank.get_stream("capture")
	add_child(_sting)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	_ability.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_ability.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_ability.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_ability.offset_right = -16
	_ability.offset_bottom = -136
	_ability.offset_top = -165
	_ability.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_warn.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_warn.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_warn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_warn.offset_top = -90
	_warn.add_theme_color_override("font_color", UiTheme.ACCENT)
	_role.text = "You are a HIDER"
	_coach.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_coach.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_coach.offset_top = 52
	_coach.add_theme_font_size_override("font_size", 17)
	_coach.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0))
	_coach.add_theme_stylebox_override("normal", UiTheme.hud_box(Color(0.45, 0.7, 1.0)))
	_coach.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_coach)

## Unattended smoke run: log the round's progress, then leave when it has ended.
func _smoke_watch() -> void:
	var last := -1
	while is_inside_tree():
		if state != last:
			last = state
			print("SMOKE: %s round %d state %s (hunter slot %d, local role %s)" % ["host" if multiplayer.is_server() else "guest", NetSession.round_no, state_name(), hunter_slot, str(NetSync._local_player().role) if NetSync._local_player() != null else "?"])
			if state == S.ENDED:
				print("SMOKE: result %s, scores %s" % [result_title, str(NetSession.scores)])
				await get_tree().create_timer(2.0).timeout
				print("SMOKE: done")
				get_tree().quit(0)
				return
		await get_tree().create_timer(0.2).timeout

## How strongly the red edge shows: a hider who has been hit once and is still free (pulsing a little), nothing otherwise.
func wounded_amount(me: Node) -> float:
	if me == null or me.dead or me.role == "hunter" or me.hits < 1 or state == S.ENDED:
		return 0.0
	return 0.55 + 0.15 * sin(Time.get_ticks_msec() / 1000.0 * 4.0)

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
	if NetSession.has_remote_peer():
		_rm_hold.rpc(on)

@rpc("authority", "call_remote", "reliable")
func _rm_hold(on: bool) -> void:
	var hp := _hunter_player()
	if hp != null:
		hp.held = on

func _apply_roles(hunter_id: int) -> void:
	for p in get_tree().get_nodes_in_group("players"):
		p.set_role("hunter" if p.entity_id == hunter_id else "hider")

@rpc("authority", "call_remote", "reliable")
func _rm_roles(hunter_id: int) -> void:
	NetSession.audio_room = hunter_id < 0         # the host says this round is the dev audio room
	_apply_roles(hunter_id)

## DEV audio test room (NetSession.audio_room): no hunter, no AI predator, no timer, nobody can be caught; everybody is a hider, spread
## over the map, so the voices can be tested with a second copy of the game on the same PC.
var _room_set := false
func _audio_room_step(players: Array, delta: float) -> void:
	if not _room_set:
		_room_set = true
		_started = true
		_human_round = true
		hunter_slot = 0
		_apply_roles(-1)
		if NetSession.has_remote_peer():
			_rm_roles.rpc(-1)
		var pred := get_tree().get_first_node_in_group("predator")
		if pred != null:
			pred.queue_free()
		var spots: Array = []
		if cave != null and cave.has_method("marker_positions"):
			for p in cave.marker_positions("feeding_spot"):
				if not cave.in_start_chamber(p):
					spots.append(p)
		if not spots.is_empty():
			var chosen: Array = pick_hider_spots(spots, Vector3.ZERO, players.size(), cave)
			var sorted := players.duplicate()
			sorted.sort_custom(func(a: Node, b: Node) -> bool: return a.entity_id < b.entity_id)
			for i in sorted.size():
				var p: Node = sorted[i]
				var pos: Vector3 = _grounded(chosen[i % chosen.size()] as Vector3) + Vector3.UP * 0.05
				p.global_position = pos
				p.velocity = Vector3.ZERO
				var peer := NetSession.peer_of_slot(p.entity_id)
				if p.entity_id > 1 and peer > 1:
					_rm_place.rpc_id(peer, pos)
	state = S.HUNT
	t_left = 3600.0
	total = players.size()
	caught = 0
	_sync_acc += delta
	if _sync_acc >= 0.25 and NetSession.has_remote_peer():
		_sync_acc = 0.0
		_rm_sync.rpc(state, t_left, hunter_won, caught, total)

func _begin(players: Array) -> void:
	_started = true
	_reveal_shown = false
	state = S.HIDING
	t_left = hide_s
	_human_round = players.size() >= 2
	_bonus.clear()
	_pending_calls.clear()
	_decoys.clear()
	if _human_round:
		hunter_slot = NetSession.hunter_slot_for_round()
		_apply_roles(hunter_slot)
		if NetSession.has_remote_peer():
			_rm_roles.rpc(hunter_slot)
	var hiders := _hiders(players)
	total = hiders.size()
	var hider_slots: Array = []
	for h in hiders:
		hider_slots.append(h.entity_id)
	Telemetry.begin(NetSession.round_no, NetSession.terrain_seed, TerrainGenerator.theme_of(NetSession.terrain_seed)["theme"] if NetSession.terrain_seed >= 0 else "", hunter_slot if _human_round else 0, not _human_round, hide_s, hunt_s, hider_slots)
	_hold(true)
	var hunter: Node = _hunter()
	var hunter_pos := Vector3.ZERO
	var hp := _hunter_player()
	if hp != null:
		var wps: Array = cave.marker_positions("predator_waypoint") if cave != null and cave.has_method("marker_positions") else []
		if not wps.is_empty():
			hp.global_position = _grounded(wps[0] as Vector3) + Vector3.UP * 0.05
			var hpeer := NetSession.peer_of_slot(hp.entity_id)
			if hp.entity_id > 1 and hpeer > 1:
				_rm_place.rpc_id(hpeer, hp.global_position)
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
	var chosen: Array = pick_hider_spots(spots, hunter_pos, hiders.size(), cave)
	hiders.sort_custom(func(a: Node, b: Node) -> bool: return a.entity_id < b.entity_id)
	for i in hiders.size():
		var pos: Vector3 = _grounded(chosen[i % chosen.size()] as Vector3)
		var p: Node = hiders[i]
		p.global_position = pos + Vector3.UP * 0.05
		p.velocity = Vector3.ZERO
		var peer := NetSession.peer_of_slot(p.entity_id)
		if p.entity_id > 1 and peer > 1:
			_rm_place.rpc_id(peer, pos + Vector3.UP * 0.05)

## Starting places for the hiders: far from the hunter first, never closer than 8 m to each other.
## With a cave, "far" means far to WALK (through the real tunnels), not far as the crow flies: in a cave a spot behind a wall can be
## close by air and still a long way round, or the reverse.
static func pick_hider_spots(spots: Array, from: Vector3, n: int, cave: Node = null) -> Array:
	var sorted := spots.duplicate()
	var dist := {}
	for s in sorted:
		var d: float = (s as Vector3).distance_to(from)
		if cave != null and cave.has_method("path_points"):
			var pts: Array = cave.path_points(from, s, false)
			if pts.size() >= 2:
				d = 0.0
				for k in range(1, pts.size()):
					d += (pts[k] as Vector3).distance_to(pts[k - 1])
		dist[s] = d
	sorted.sort_custom(func(a: Vector3, b: Vector3) -> bool: return dist[a] > dist[b])
	var chosen: Array = []
	for s in sorted:
		var apart := true
		for c in chosen:
			if (c as Vector3).distance_to(s) < 8.0:
				apart = false
		if apart:
			chosen.append(s)
		if chosen.size() >= n:
			break
	return chosen

## A start place snapped to the real ground (see TerrainCave.grounded).
func _grounded(p: Vector3) -> Vector3:
	if cave != null and cave.has_method("grounded"):
		return cave.grounded(p)
	return p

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
	if NetSession.audio_room:
		_audio_room_step(players, delta)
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
			if not _caught_at.has(p.entity_id):
				_caught_at[p.entity_id] = _elapsed
				Telemetry.caught(p.entity_id)
			continue
		if p.hits >= 2 or p.downed:
			p.health.catch_now()
			continue
		if cave != null and cave.in_start_chamber(p.global_position):
			_nest[p] = float(_nest.get(p, 0.0)) + delta
			if float(_nest[p]) > nest_grace_s:
				p.health.catch_now()
		else:
			_nest[p] = 0.0
	if state == S.HUNT and NetSession.still_call:
		_stillness(hiders, delta)
	var alive := _alive(hiders)
	caught = hiders.size() - alive.size()
	total = hiders.size()
	if state == S.HIDING:
		if t_left <= 0.0:
			state = S.HUNT
			t_left = hunt_s
			_hold(false)
			Telemetry.hunt_started()
	elif _human_round and _hunter_player() == null:
		_end(false)                       # the hunter left: the hiders win the round
	elif alive.is_empty():
		_end(true)
	elif t_left <= 0.0:
		_end(false)
	_tick_bonus()
	_sync_acc += delta
	if _sync_acc >= 0.25 and NetSession.has_remote_peer():
		_sync_acc = 0.0
		_rm_sync.rpc(state, t_left, hunter_won, caught, total)

## Optional rule: staying perfectly still for too long makes the hider let slip a call (a normal tribe call: it can be heard
## and located like any other, nothing tracks anyone). Moving even a little ends it and restarts the clock.
func _stillness(hiders: Array, delta: float) -> void:
	for p in hiders:
		if p.dead:
			continue
		var s: Dictionary = _still.get(p, {})
		if s.is_empty() or p.global_position.distance_to(s["anchor"]) > 0.6:
			_still[p] = {"anchor": p.global_position, "t": 0.0}
			continue
		s["t"] = float(s["t"]) + delta
		if float(s["t"]) >= still_s and float(s["t"]) >= float(s.get("next", still_s)):
			s["next"] = float(s["t"]) + still_period_s
			SensoryBus.emit_preset("tribe_here", p.global_position, p.entity_id)

## Bonus points (PROVISIONAL), host only, so a round rewards more than catching and surviving: a CLOSE CALL when a hider is within
## 4 m of the hunter as it plants for a strike or stomp and is still unhurt 1.6 s later; a DECOY when the hunter walks up to a
## false call within 8 s of it. Both are capped per hider per round, so spamming a move earns nothing.
const CLOSE_CALL_M := 4.0
const CLOSE_CALL_S := 1.6
const DECOY_FOLLOW_M := 4.0
const DECOY_FOLLOW_S := 8.0
const BONUS_CAP := 2
var _bonus: Dictionary = {}          # hider slot -> {"escape": n, "decoy": n}
var _pending_calls: Array = []       # {id, hits, t_end}
var _decoys: Array = []              # {pos, owner, t_end}

func _bonus_of(slot: int) -> Dictionary:
	if not _bonus.has(slot):
		_bonus[slot] = {"escape": 0, "decoy": 0}
	return _bonus[slot]

func _score_event(ev) -> void:
	if not multiplayer.is_server() or state != S.HUNT:
		return
	_note_detection(ev)
	var now_t := Time.get_ticks_msec() / 1000.0
	if ev.type == SE.Type.TRIBE_CALL and ev.variant == 2:
		_decoys.append({"pos": ev.origin, "owner": ev.source_id, "t_end": now_t + DECOY_FOLLOW_S})
	elif ev.type == SE.Type.PLANT:
		var src: Node = SensoryBus.entities.get(ev.source_id)
		if src == null or not is_instance_valid(src) or not (src.get("role") == "hunter" or src.is_in_group("predator")):
			return
		for p in _hiders(get_tree().get_nodes_in_group("players")):
			if not p.dead and p.global_position.distance_to(src.global_position) <= CLOSE_CALL_M:
				_pending_calls.append({"id": p.entity_id, "hits": -1, "t_snap": now_t + 0.3, "t_end": now_t + CLOSE_CALL_S})

## Telemetry: the first sound of a hider's that the hunter could hear is what "revealed" it (see autoload/telemetry.gd).
func _note_detection(ev) -> void:
	if ev.faction != SE.Faction.TRIBE or not Telemetry.is_undetected(ev.source_id):
		return
	var src: Node = SensoryBus.entities.get(ev.source_id)
	if src == null or not is_instance_valid(src) or src.get("role") == "hunter" or src.get("dead") == true:
		return
	var hp := _hunter_player()
	var T := Tuning.get_default() as Tuning
	var r: Dictionary
	if hp != null:
		r = Propagation.evaluate(ev, hp.get_ear_position(), hp.listen_ground_position(), T.k_air_player, hp.get_k_ground())
	elif _hunter() != null:
		var h: Node3D = _hunter()
		r = Propagation.evaluate(ev, h.global_position + Vector3.UP, h.global_position, 1.0, 1.0)
	else:
		return
	if float(r["s_air"]) > 0.0 or float(r["s_ground"]) > 0.0:
		Telemetry.detected(ev.source_id, SE.Type.keys()[ev.type].to_lower())

func _tick_bonus() -> void:
	if state != S.HUNT:
		return
	var now_t := Time.get_ticks_msec() / 1000.0
	var hpos: Variant = null
	var hp := _hunter_player()
	if hp != null:
		hpos = hp.global_position
	elif _hunter() != null:
		hpos = _hunter().global_position
	for i in range(_pending_calls.size() - 1, -1, -1):
		var c: Dictionary = _pending_calls[i]
		if int(c["hits"]) < 0 and now_t >= float(c["t_snap"]):
			c["hits"] = 0                     # taken once the strike has resolved: a hit the strike landed is not a close call
			for p in _hiders(get_tree().get_nodes_in_group("players")):
				if p.entity_id == int(c["id"]):
					c["hits"] = int(p.hits)
		if now_t < float(c["t_end"]):
			continue
		_pending_calls.remove_at(i)
		for p in _hiders(get_tree().get_nodes_in_group("players")):
			if p.entity_id == int(c["id"]) and not p.dead and int(p.hits) <= int(c["hits"]):
				var b := _bonus_of(p.entity_id)
				b["escape"] = mini(int(b["escape"]) + 1, BONUS_CAP)
				Telemetry.outcome("close_call_escape")
	for i in range(_decoys.size() - 1, -1, -1):
		var d: Dictionary = _decoys[i]
		if hpos != null and (hpos as Vector3).distance_to(d["pos"]) <= DECOY_FOLLOW_M:
			var b := _bonus_of(int(d["owner"]))
			b["decoy"] = mini(int(b["decoy"]) + 1, BONUS_CAP)
			Telemetry.outcome("decoy_followed")
			_decoys.remove_at(i)
		elif now_t > float(d["t_end"]):
			_decoys.remove_at(i)

func _end(hunter_wins: bool) -> void:
	state = S.ENDED
	hunter_won = hunter_wins
	Telemetry.end(hunter_wins, caught, total)
	# scoring (PROVISIONAL): 1 per catch for the hunter, 2 for every hider that is still free
	var sc: Dictionary = NetSession.scores
	var rep_: Array = []
	if _human_round:
		sc[hunter_slot] = int(sc.get(hunter_slot, 0)) + caught
		rep_.append({"slot": hunter_slot, "hunter": true, "fate": "caught %d of %d" % [caught, total], "pts": caught, "moves": int(SensoryBus.uses.get(hunter_slot, 0))})
	for p in _hiders(get_tree().get_nodes_in_group("players")):
		var pts := 0
		var fate := ""
		if p.dead:
			var ct := int(_caught_at.get(p.entity_id, _elapsed))
			fate = "caught at %d:%02d" % [ct / 60, ct % 60]
		else:
			pts = 2
			fate = "survived"
			sc[p.entity_id] = int(sc.get(p.entity_id, 0)) + 2
		var bn: Dictionary = _bonus_of(p.entity_id)
		var extra := int(bn["escape"]) + int(bn["decoy"])
		if extra > 0:
			pts += extra
			sc[p.entity_id] = int(sc.get(p.entity_id, 0)) + extra
			fate += "  (%d close calls, %d decoys)" % [int(bn["escape"]), int(bn["decoy"])]
		rep_.append({"slot": p.entity_id, "hunter": false, "fate": fate, "pts": pts, "moves": int(SensoryBus.uses.get(p.entity_id, 0))})
	rep_.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["slot"]) < int(b["slot"]))
	NetSession.scores = sc
	report = rep_
	next_votes = {}
	_apply_end(_elapsed)
	if NetSession.has_remote_peer():
		_rm_end.rpc(hunter_won, caught, total, sc, hunter_slot, _elapsed, rep_)

@rpc("authority", "call_remote", "reliable")
func _rm_end(hw: bool, c: int, tot: int, sc: Dictionary, hslot: int, elapsed: float, rep_: Array) -> void:
	state = S.ENDED
	hunter_won = hw
	caught = c
	total = tot
	hunter_slot = hslot
	NetSession.scores = sc
	report = rep_
	next_votes = {}
	_apply_end(elapsed)

func _apply_end(elapsed: float) -> void:
	won = true
	_elapsed = elapsed
	result_title = "THE HUNTER WINS" if hunter_won else "THE HIDERS SURVIVE"
	if NetSession.slots().size() < 2 and not _human_round:            # solo: you are the lone hider against the AI hunter
		result_title = "YOU WERE CAUGHT" if hunter_won else "YOU SURVIVED"
	var m := int(elapsed) / 60
	var s := int(elapsed) % 60
	result_stats = "Round %d      Hunt %d:%02d      Caught %d / %d" % [NetSession.round_no, m, s, caught, total]
	scores_text = summary_text()

## The end-of-round table: what each player did this round, the points it earned and the running total, then the match leader.
func summary_text() -> String:
	var lines: Array[String] = []
	var multi := NetSession.slots().size() > 1
	for r in report:
		var slot := int(r["slot"])
		lines.append("%s   %s   %s   +%d   (total %d)   moves used %d" % [NetSession.name_of(slot), "HUNTER" if r["hunter"] else "hider", r["fate"], int(r["pts"]), int(NetSession.scores.get(slot, 0)), int(r.get("moves", 0))])
	if multi:
		var best := -1
		var leaders: Array[String] = []
		for slot in NetSession.slots():
			var v := int(NetSession.scores.get(slot, 0))
			if v > best:
				best = v
				leaders = [NetSession.name_of(slot)]
			elif v == best:
				leaders.append(NetSession.name_of(slot))
		if best > 0:
			lines.append("")
			lines.append("Match lead: %s with %d points" % [" and ".join(leaders), best])
	return "\n".join(lines)

## The result as a BBCode table for the end screen: aligned columns, the match leader gold and starred.
func summary_bbcode() -> String:
	var best := -1
	for slot in NetSession.slots():
		best = maxi(best, int(NetSession.scores.get(slot, 0)))
	var multi := NetSession.slots().size() > 1
	var s := "[table=6]"
	for h in ["Player", "Role", "What happened", "Round", "Total", "Moves"]:
		s += "[cell][color=#9aa7b8]%s[/color]   [/cell]" % h
	for r in report:
		var slot := int(r["slot"])
		var total := int(NetSession.scores.get(slot, 0))
		var lead: bool = multi and best > 0 and total == best
		var c := "#f5d28a" if lead else "#e8e8ee"
		var fate := String(r["fate"])
		fate = fate.replace("(1 close calls", "(1 close call").replace(", 1 decoys", ", 1 decoy")
		var nm := ("★ " if lead else "") + NetSession.name_of(slot)
		for cell in [nm, "HUNTER" if r["hunter"] else "hider", fate, "+%d" % int(r["pts"]), "%d" % total, "%d" % int(r.get("moves", 0))]:
			s += "[cell][color=%s]%s[/color]   [/cell]" % [c, cell]
	s += "[/table]"
	return s

## Any player: "I am ready for the next round" (the host sees who is).
func vote_next() -> void:
	if multiplayer.is_server():
		next_votes[1] = true
	else:
		_rm_vote.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable")
func _rm_vote() -> void:
	if multiplayer.is_server():
		next_votes[NetSession.slot_of(multiplayer.get_remote_sender_id())] = true

@rpc("authority", "call_remote", "unreliable")
func _rm_sync(st: int, tl: float, hw: bool, c: int, tot: int) -> void:
	if state == S.ENDED:
		return                      # the result arrived by its own reliable message
	state = st
	t_left = tl
	hunter_won = hw
	caught = c
	total = tot

func _status_sounds(me: Node, nest: bool, hushed: bool, delta: float) -> void:
	if me == null:
		return
	if wounded_amount(me) > 0.0:
		_beat_t -= delta
		if _beat_t <= 0.0:
			_beat_t = 0.85
			_cue.stream = SoundBank.get_stream("heartbeat")
			_cue.play()
	else:
		_beat_t = 0.0
	if nest and state != S.ENDED:
		_nest_t -= delta
		if _nest_t <= 0.0:
			_nest_t = 1.8
			_cue.stream = SoundBank.get_stream("nest_warn")
			_cue.play()
	else:
		_nest_t = 0.0
	if hushed != _hush_prev:
		_cue.stream = SoundBank.get_stream("hush_in" if hushed else "hush_out")
		_cue.play()
		_hush_prev = hushed
	var listening: bool = me.listening_left > 0.0
	if listening and not _listen_prev:
		_cue.stream = SoundBank.get_stream("listen_hum")
		_cue.play()
	_listen_prev = listening

## The line-up shown at the start of a round: every player and the two abilities they brought for their role.
func _intro_text() -> String:
	var lines: Array[String] = ["LINE-UP: abilities brought (fixed for this round)"]
	var hunters: Array[String] = []
	var hiders: Array[String] = []
	for p in get_tree().get_nodes_in_group("players"):
		if not is_instance_valid(p):
			continue
		var role: String = "hunter" if p.get("role") == "hunter" else "hider"
		var picks: Array = NetSession.loadout_for(int(p.get("entity_id")), role)
		var names: Array[String] = []
		for a in picks:
			names.append(String(SensoryBus.ABILITY_LABELS[a]))
		var line := "%s: %s" % [NetSession.name_of(int(p.get("entity_id"))), " + ".join(names)]
		(hunters if role == "hunter" else hiders).append(line)
	if get_tree().get_nodes_in_group("predator").size() > 0 and hunters.is_empty():
		hunters.append("The hunter (AI): the full set")
	lines.append("HUNTER   " + "   ".join(hunters))
	lines.append("HIDERS   " + "   ".join(hiders))
	return "\n".join(lines)

func _process(_delta: float) -> void:
	_intro_t += _delta
	_intro.visible = state == S.HIDING and not NetSession.audio_room
	if _intro.visible and _intro_t >= 0.5:
		_intro_t = 0.0
		_intro.text = _intro_text()
	var secs := int(ceil(maxf(t_left, 0.0)))
	match state:
		S.HIDING:
			_top.text = "HIDE  %d s" % secs
		S.HUNT:
			_top.text = "HUNT  %d:%02d      caught %d / %d" % [secs / 60, secs % 60, caught, total]
		S.ENDED:
			_top.text = result_title
	if NetSession.tutorial:
		_top.text = ""
	elif NetSession.audio_room:
		_top.text = "AUDIO TEST ROOM: everybody is a hider.   just talk (open mic)   F8: your voice as the hunter's growl (%s)   chitter = what a hunter would hear" % ("ON" if VoiceChat.room_growl else "off")
	_warn.text = ""
	var me := NetSync._local_player()
	var nest: bool = me != null and cave != null and state != S.ENDED and not me.dead and me.role != "hunter" and cave.in_start_chamber(me.global_position)
	var out: bool = me != null and me.dead and state != S.ENDED
	var hushed: bool = me != null and me._hush_left > 0.0 and not me.dead
	_status.set_state(hushed, nest, out)
	_status_sounds(me, nest, hushed, _delta)
	_vignette.material.set_shader_parameter("amount", wounded_amount(me))
	if me != null and me.hit_fx_left > _hit_prev + 0.2 and HIT_SOUNDS.has(me.hit_fx_kind) and state != S.ENDED:
		_hitfx.play(me.hit_fx_kind)                    # a fresh result: its picture and its sound
		_hit_snd.stream = SoundBank.get_stream(HIT_SOUNDS[me.hit_fx_kind])
		_hit_snd.play()
	_hit_prev = me.hit_fx_left if me != null else 0.0
	_listen_rect.material.set_shader_parameter("amount", 1.0 if (me != null and me.listening_left > 0.0) else 0.0)
	if me != null and me.dead and not _was_dead and state != S.ENDED:
		_sting.play()                              # caught: a heavy sting
	_was_dead = me != null and me.dead
	_ability.text = ""
	var cards: Array = []
	if me != null and not me.dead and state != S.ENDED and not me.held:
		var T := Tuning.get_default() as Tuning
		cards.append({"key": "LMB", "name": "LOUD SONAR", "icon": "loud", "cd": SensoryBus.cooldown_left(me.entity_id, "call"), "max": T.call_recovery})
		cards.append({"key": "RMB", "name": "DIG", "icon": "dig", "cd": 0.0, "max": 1.0})
		cards.append({"key": "1", "name": "QUIET SONAR", "icon": "quiet", "cd": SensoryBus.cooldown_left(me.entity_id, "click"), "max": T.click_recovery})
		var klist: Array = SensoryBus.ABILITY_KEYS["hunter" if me.role == "hunter" else "hider"]
		if me.role == "hunter":
			cards.append({"key": "2", "name": "STRIKE", "icon": "strike", "cd": me._melee_cd, "max": 1.4})
		for i in me.abilities().size():
			var act: String = me.abilities()[i]
			cards.append({"key": klist[i], "name": SensoryBus.ABILITY_LABELS[act], "icon": ICONS[act], "cd": me.cooldown_of(i), "max": SensoryBus.COOLDOWNS[act]})
	_bar.set_slots(cards, me != null and (me.overload_left > 0.0 or me.listening_left > 0.0))
	if me != null and not me.dead and state != S.ENDED and not me.held:
		var lines: Array[String] = ["1   DIG   hold"]
		var list: Array = me.abilities()
		var keys: Array = SensoryBus.ABILITY_KEYS["hunter" if me.role == "hunter" else "hider"]
		if me.role == "hunter":
			lines.append("2   STRIKE   click" if me._melee_cd <= 0.0 else "2   STRIKE   %d s" % int(ceil(me._melee_cd)))
		for i in list.size():
			var cd: float = me.cooldown_of(i)
			lines.append("%s   %s   %s" % [keys[i], SensoryBus.ABILITY_LABELS[list[i]], "ready" if cd <= 0.0 else "%d s" % int(ceil(cd))])
		_ability.text = ""
	if state != S.HIDING:
		_reveal_shown = false
	if me != null and not _reveal_shown and state == S.HIDING and not NetSession.audio_room:
		_reveal_shown = true
		var mname: String = TerrainGenerator.theme_of(NetSession.terrain_seed)["theme"] if NetSession.terrain_seed >= 0 else "The cave"
		_reveal.show_for(me.role, mname, me.abilities())
	if me != null:
		_role.text = "You are the HUNTER" if me.role == "hunter" else "You are a HIDER"       # everything else is shown or heard; controls are on the pause page
		if me.role == "hunter" and state == S.HIDING:
			_top.text = "HIDE  %d s" % secs
	# first rounds: one tip at a time, advancing with the round's own clock; the third round introduces the last abilities, then it stops
	_coach.text = ""
	if me != null and not me.dead and state != S.ENDED and not me.held:
		_coach_t += _delta
		_coach.text = UiText.coach_tip(me.role, NetSession.rounds_played, _coach_t if state != S.HIDING else 0.0, state == S.HIDING)
	else:
		_coach_t = 0.0
	if state == S.ENDED and _round_counted != NetSession.round_no:
		_round_counted = NetSession.round_no
		NetSession.note_round_played()
	for l in [_top, _role, _warn, _ability, _coach]:
		l.visible = l.text != ""
