extends Node3D
## Cave cricket (M9.2): a harmless ambient creature. Host only. It sits and chirps every few seconds,
## now and then hops to another spot nearby, and goes SILENT for a while when it hears anything loud:
## a tribe member walking or running close by, a call, a dig, or the predator. Silence is the
## information: when the crickets around you stop, something is moving near them. It has no body
## to catch and no effect on the predator or the prey (those only react to tribe sounds), and it
## needs no network node: its chirps are ordinary events that reach both peers, like the drip.

const Tuning = preload("res://resources/tuning.gd")
const SE = preload("res://scripts/sensory_event.gd")
const Propagation = preload("res://scripts/propagation.gd")
const DevLabels = preload("res://scripts/dev_labels.gd")

var T := Tuning.get_default() as Tuning
var cave: Node3D
var spots: Array = []             # feeding spots, where crickets are first placed (world positions)
var silent_until: float = 0.0
var chirps: int = 0               # for tests
var _next_chirp: float = 0.0
var _next_hop: float = 0.0
var _path: Array = []
var _label: Label3D
var rng := RandomNumberGenerator.new()    # its own stream: crickets must not disturb the game's random numbers

func _ready() -> void:
	rng.randomize()
	add_to_group("cricket")
	SensoryBus.event_received.connect(_on_event)
	_next_chirp = _now() + rng.randf_range(0.5, T.cricket_chirp_max_s)
	_next_hop = _now() + rng.randf_range(T.cricket_hop_min_s, T.cricket_hop_max_s)
	_label = DevLabels.make("CRICKET", Color(0.6, 0.9, 0.5), 0.3)
	add_child(_label)

func _exit_tree() -> void:
	if SensoryBus.event_received.is_connected(_on_event):
		SensoryBus.event_received.disconnect(_on_event)

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0

func is_silent() -> bool:
	return _now() < silent_until

func dev_label() -> String:
	return "CRICKET " + ("silent (%ds)" % maxi(0, int(silent_until - _now())) if is_silent() else "chirping")

func _on_event(ev) -> void:
	if not multiplayer.is_server():
		return
	if ev.faction != SE.Faction.TRIBE and ev.faction != SE.Faction.PREDATOR:
		return
	if ev.type == SE.Type.CLICK or ev.type == SE.Type.BREATH:
		return                              # too quiet, or a sense creatures do not hear
	if Vector2(ev.origin.x - global_position.x, ev.origin.z - global_position.z).length() > T.cricket_hear_range:
		return                              # cheap test first: sound propagation runs path searches
	var r: Dictionary = Propagation.evaluate(ev, global_position + Vector3.UP * 0.1, global_position, T.prey_k_air, T.prey_k_ground)
	var s: float = maxf(r["s_air"], r["s_ground"])
	# Loud things (running, calling, lunging, digging, the predator) hush it from mid range; a quiet walk only when
	# you are almost on top of it, so you can creep up and hear crickets in the same room.
	var loud: bool = ev.faction == SE.Faction.PREDATOR or ev.mode == "run" or ev.mode == "carry" \
		or ev.type == SE.Type.CALL or ev.type == SE.Type.POUNCE or ev.type == SE.Type.DIG or ev.type == SE.Type.TRIBE_CALL
	if Propagation.band(s) < (2 if loud else 3):
		return                              # far or faint: it carries on
	var hush := T.cricket_silence_predator_s if ev.faction == SE.Faction.PREDATOR else T.cricket_silence_s
	silent_until = maxf(silent_until, _now() + hush)
	_path = _path.slice(0, 1)               # freezes at the next route point (which is always open ground)

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or cave == null:
		return
	var now := _now()
	if not _path.is_empty():
		_walk(delta)
	if is_silent():
		return
	if now >= _next_chirp:
		_next_chirp = now + rng.randf_range(T.cricket_chirp_min_s, T.cricket_chirp_max_s)
		chirps += 1
		SensoryBus.emit_preset("ambient_cricket", global_position + Vector3.UP * 0.1, 0)
	if _path.is_empty() and now >= _next_hop:
		_next_hop = now + rng.randf_range(T.cricket_hop_min_s, T.cricket_hop_max_s)
		_hop()

func _hop() -> void:
	# a few metres in a random direction, onto open ground that can be walked to without a detour
	for attempt in 10:
		var ang := rng.randf() * TAU
		var p := global_position + Vector3(cos(ang), 0.0, sin(ang)) * rng.randf_range(2.0, minf(T.cricket_hop_range, 5.0))
		var c: Vector2i = cave.world_to_cell(p)
		if not cave.is_open(c.x, c.y) or cave.in_start_chamber(p):
			continue
		var route: Array = cave.path_points(global_position, p, false)
		if route.size() < 2:
			continue
		var length := 0.0
		for k in range(1, route.size()):
			length += (route[k - 1] as Vector3).distance_to(route[k])
		if length > 8.0:
			continue
		_path = route
		return

func _walk(delta: float) -> void:
	while not _path.is_empty() and Vector2(_path[0].x - global_position.x, _path[0].z - global_position.z).length() < 0.15:
		_path.pop_front()
	if _path.is_empty():
		return
	var to: Vector3 = _path[0] - global_position
	to.y = 0.0
	var next := global_position + to.normalized() * minf(T.cricket_speed * delta, to.length())
	var cell: Vector2i = cave.world_to_cell(next)
	if cave.has_method("is_open") and not cave.is_open(cell.x, cell.y):
		next = _path[0]      # a route point is always open ground: do not cut a corner across rock or a pool basin
	global_position = next
