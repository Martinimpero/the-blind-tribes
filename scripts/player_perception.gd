extends Node
## Component: evaluates every sensory event for the local player (Spec C, D) and drives
## audio, ripples, indicators and teammate markers. Runs on every peer from the same
## broadcast events and the same static cave data, so results match.
## Own footsteps never count; hearing and tremor never draw silhouettes.

const Tuning = preload("res://resources/tuning.gd")
const SE = preload("res://scripts/sensory_event.gd")
const Propagation = preload("res://scripts/propagation.gd")
const SoundBank = preload("res://scripts/sound_bank.gd")
const DevLabels = preload("res://scripts/dev_labels.gd")

const OCCLUDED_BUS := "Occluded"

var T := Tuning.get_default() as Tuning
var player: Node3D  # PlayerController
var hud: Control
var renderer: Node
## Newest first. For the debug overlay: {name, s_air, s_ground, occluded, band}
var last_results: Array = []

var _flash: ColorRect                # white sensory overload (a screech that reached this hunter)
var _flash_total := 0.0
var _flash_label: Label
var _flash_ring: AudioStreamPlayer

func _ready() -> void:
	_ensure_occluded_bus()
	_ensure_space_reverb()
	SensoryBus.event_received.connect(_on_event)
	SensoryBus.trail_shown.connect(_on_trail)
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_flash)
	_flash_label = Label.new()
	_flash_label.text = "SENSES OVERWHELMED"
	_flash_label.add_theme_font_size_override("font_size", 28)
	_flash_label.add_theme_color_override("font_color", Color(0.25, 0.22, 0.2))
	_flash_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_flash_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_flash_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	_flash_label.visible = false
	layer.add_child(_flash_label)

## Sensory overload: the screen goes white (it holds, then fades with the last part of the effect), a ringing shriek replaces
## everything else, and nothing else is heard or shown until it passes.
func _process(delta: float) -> void:
	if player == null:
		return
	_update_space(delta)
	var left: float = player.overload_left
	if left > 0.0:
		if _flash_total <= 0.0 or left > _flash_total:
			_flash_total = left
			_start_ring()
		_flash.color.a = clampf(left / (_flash_total * 0.4), 0.0, 1.0)
		_flash_label.visible = false          # the white-out and the ringing are the message; no words
	elif _flash_total > 0.0:
		_flash_total = 0.0
		_flash.color.a = 0.0
		_flash_label.visible = false

## Trail investigation: marks where hiders dug a while ago (old, slightly off, never a live position), warm and dim.
func _on_trail(points: Array) -> void:
	if player == null or not player.is_local or renderer == null:
		return
	for p in points:
		var age: float = float(p["age"])
		var strength := clampf(1.0 - age / SensoryBus.TRAIL_MAX_AGE, 0.25, 0.8)
		renderer.add_ping(p["pos"], 3.0, strength, 1, 14.0, Color(0.95, 0.78, 0.35), "")

func _start_ring() -> void:
	if _flash_ring != null and is_instance_valid(_flash_ring):
		_flash_ring.queue_free()
	_flash_ring = AudioStreamPlayer.new()
	_flash_ring.stream = SoundBank.get_stream("screech")
	_flash_ring.pitch_scale = 1.35
	_flash_ring.volume_db = -3.0 + AudioPrefs.db_for("voices")
	_flash_ring.finished.connect(_flash_ring.queue_free)
	add_child(_flash_ring)
	_flash_ring.play()

func _ensure_occluded_bus() -> void:
	if AudioServer.get_bus_index(OCCLUDED_BUS) >= 0:
		return
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, OCCLUDED_BUS)
	AudioServer.set_bus_send(idx, "Master")
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = T.occluded_lowpass_hz
	AudioServer.add_bus_effect(idx, lp)

## The sound of the space you are in: one reverb on the master bus whose size follows how open the place around the local player
## is (a tight tunnel gives a short, dry tail; a big chamber a long, wide one). It only colours what you hear; nothing in the
## rules depends on it, and it is not part of the sensing maths.
const SPACE_RAYS := 10
const SPACE_MAX_M := 24.0
var _space_idx := -1
var _space_t := 0.0
var _space_openness := 0.3          # 0 tight .. 1 huge, smoothed

func _ensure_space_reverb() -> void:
	var idx := 0                        # the master bus, so every sound (also the occluded ones) shares the room
	for i in AudioServer.get_bus_effect_count(idx):
		if AudioServer.get_bus_effect(idx, i) is AudioEffectReverb:
			_space_idx = i
			return
	var rv := AudioEffectReverb.new()
	rv.room_size = 0.3
	rv.damping = 0.55
	rv.wet = 0.1
	rv.dry = 1.0
	AudioServer.add_bus_effect(idx, rv)
	_space_idx = AudioServer.get_bus_effect_count(idx) - 1

## Mean free distance around the head (horizontal fan plus up), 0..1 of SPACE_MAX_M.
func measure_openness() -> float:
	if player == null or not player.is_inside_tree():
		return _space_openness
	var space := player.get_world_3d().direct_space_state
	var o: Vector3 = player.get_ear_position()
	var total := 0.0
	var n := 0
	for i in SPACE_RAYS:
		var a := TAU * float(i) / float(SPACE_RAYS)
		var d := Vector3(cos(a), 0.0, sin(a))
		if i % 2 == 1:
			d = (d + Vector3.UP * 0.5).normalized()
		var q := PhysicsRayQueryParameters3D.create(o, o + d * SPACE_MAX_M, 1)
		var hit := space.intersect_ray(q)
		total += SPACE_MAX_M if hit.is_empty() else o.distance_to(hit["position"])
		n += 1
	var up := PhysicsRayQueryParameters3D.create(o, o + Vector3.UP * SPACE_MAX_M, 1)
	var uh := space.intersect_ray(up)
	total += SPACE_MAX_M if uh.is_empty() else o.distance_to(uh["position"])
	n += 1
	return clampf(total / float(n) / SPACE_MAX_M, 0.0, 1.0)

## Each map has its own acoustic character on top of how open the place is: the Cathedral large and hollow with long reflections,
## the Deep high and echoing, the Warren close and muffled, the Flooded Caverns wetter.
const MAP_REVERB := {
	"The Cathedral": {"room": 0.10, "wet": 0.05, "damp": -0.05},
	"The Deep": {"room": 0.05, "wet": 0.03, "damp": -0.12},
	"The Warren": {"room": -0.10, "wet": -0.03, "damp": 0.15},
	"The Flooded Caverns": {"room": 0.0, "wet": 0.05, "damp": 0.0},
}
func reverb_for(openness: float, theme: String = "") -> Dictionary:
	var o := clampf(openness, 0.0, 1.0)
	var b: Dictionary = MAP_REVERB.get(theme, {"room": 0.0, "wet": 0.0, "damp": 0.0})
	return {"room_size": clampf(lerpf(0.2, 0.9, o) + float(b["room"]), 0.05, 1.0), "wet": clampf(lerpf(0.06, 0.28, o) + float(b["wet"]), 0.0, 0.5), "damping": clampf(lerpf(0.65, 0.4, o) + float(b["damp"]), 0.05, 1.0)}

func _update_space(delta: float) -> void:
	if _space_idx < 0 or not player.is_local:
		return
	_space_t -= delta
	if _space_t <= 0.0:
		_space_t = 0.4
		_space_openness = lerpf(_space_openness, measure_openness(), 0.45)
		var fx := AudioServer.get_bus_effect(0, _space_idx) as AudioEffectReverb
		if fx != null:
			var r := reverb_for(_space_openness, String(TerrainGenerator.theme_of(NetSession.terrain_seed)["theme"]) if NetSession.terrain_seed >= 0 else "")
			fx.room_size = r["room_size"]
			fx.wet = r["wet"]
			fx.damping = r["damping"]

## Sonar clash: if my pulse and somebody else's go off within CLASH_WINDOW_S of each other, each inside the other's reach and
## with a clear line between, we see each other for CLASH_SHOW_S (a marker that follows the other while the line stays clear).
const CLASH_WINDOW_S := 2.0
const CLASH_SHOW_S := 2.5
var _pulse_log := {}        # source id -> {t, origin, radius}
var _clashed := {}          # other id -> clock of the last clash shown

func _clock() -> float:
	return Time.get_ticks_msec() / 1000.0

func _note_pulse(ev) -> void:
	var now := _clock()
	_pulse_log[ev.source_id] = {"t": now, "origin": ev.origin, "radius": ev.reveal_radius}
	var mine = _pulse_log.get(player.entity_id)
	if mine == null or renderer == null:
		return
	var other_id: int = ev.source_id if ev.source_id != player.entity_id else -1
	for oid in _pulse_log:
		if oid == player.entity_id or (other_id != -1 and oid != other_id):
			continue
		var theirs: Dictionary = _pulse_log[oid]
		if absf(float(theirs["t"]) - float(mine["t"])) > CLASH_WINDOW_S:
			continue
		if now - float(_clashed.get(oid, -100.0)) < CLASH_SHOW_S:
			continue
		var d: float = (mine["origin"] as Vector3).distance_to(theirs["origin"])
		if d > minf(float(mine["radius"]), float(theirs["radius"])):
			continue
		if not Propagation.has_los(mine["origin"], theirs["origin"]):
			continue
		var e = SensoryBus.entities.get(oid)
		if e == null or not is_instance_valid(e) or e.get("dead") == true:
			continue
		_clashed[oid] = now
		renderer.show_player_marker(oid, mine["origin"], float(mine["radius"]), CLASH_SHOW_S)

func _on_event(ev) -> void:
	if player == null or player.held:
		return      # a hunter held back during the hiding period hears nothing
	if ev.type == SE.Type.CHITTER and not player.is_hunter() and not (NetSession.audio_room and ev.id != player.entity_id):
		return      # chitter is what the hunter perceives of hiders talking; hiders hear each other directly (voice_chat.gd)
	if player.overload_left > 0.0:
		return      # overwhelmed by a screech: nothing else gets through
	if ev.is_pulse() and player.entity_id in ev.reveal_receivers and renderer != null and not (player.dead and NetSession.is_round()) and not (player.has_method("is_submerged") and player.is_submerged()):
		renderer.add_pulse(ev)
	if ev.is_pulse():
		_note_pulse(ev)
	if player.dead and player.is_local and ev.faction != SE.Faction.WORLD:
		return      # an eliminated player hears only the shared ambience of the cave: nothing it could relay to a teammate
	if ev.source_id == player.entity_id:
		_own_feedback(ev)
		return
	var r := Propagation.evaluate(ev, player.get_ear_position(), player.listen_ground_position(),
		T.k_air_player, player.get_k_ground())
	var s_air: float = r["s_air"]
	var s_ground: float = r["s_ground"]
	if (s_air > 0.0 or s_ground > 0.0 or ev.is_pulse()) and renderer != null and renderer.has_method("note_noise"):
		renderer.note_noise(ev.source_id)       # whoever I can hear or feel right now is making noise (close-range sight)
	last_results.push_front({
		"name": SE.Type.keys()[ev.type], "faction": SE.Faction.keys()[ev.faction],
		"s_air": s_air, "s_ground": s_ground, "occluded": r["occluded"],
	})
	if last_results.size() > 10:
		last_results.resize(10)
	if s_air > 0.0 and renderer != null:
		var size_f: float = [0.7, 1.0, 1.6][ev.size_class]
		var c_air: Vector3 = player.global_position + (r["dir_air"] as Vector3) * 2.5
		if ev.exact_position or DevLabels.on:
			c_air = ev.origin  # dev mode (F3) puts rings on the true source
		c_air.y = 0.0
		renderer.add_ping(c_air, lerpf(2.5, 7.0, s_air) * size_f, lerpf(0.5, 1.0, s_air), 1, 1.5,
			_src_color(ev), _ping_label(ev, "heard", ev.exact_position or DevLabels.on))
	if s_ground > 0.0 and renderer != null:
		var size_g: float = [0.7, 1.0, 1.6][ev.size_class]
		var c_gr: Vector3 = player.global_position + (r["dir_ground"] as Vector3) * 2.5
		if DevLabels.on:
			c_gr = ev.origin
		c_gr.y = 0.0
		renderer.add_ping(c_gr, lerpf(3.0, 8.0, s_ground) * size_g, lerpf(0.5, 1.0, s_ground), 2, 1.8,
			_src_color(ev), _ping_label(ev, "felt", DevLabels.on))
	if s_air > 0.0:
		_play_air(ev, s_air, r["dir_air"], r["occluded"])
		if s_air > T.indicator_min_s and hud != null:
			hud.add_indicator(r["dir_air"], s_air, ev.size_class)
	if s_ground > 0.0:
		_play_rumble(s_ground)
		if hud != null:
			hud.add_ripple(r["dir_ground"], s_ground, ev.size_class, s_ground > T.ripple_thick_s)
	if ev.faction == SE.Faction.TRIBE and (s_air > 0.0 or s_ground > 0.0) and hud != null:
		hud.add_teammate(ev.origin)

## Your own actions are not "perceived" (Spec D) but must still be audible and visible to you,
## otherwise nothing seems to happen. Quiet local sound plus a sonar ring at your feet.
func _own_feedback(ev) -> void:
	if ev.type == SE.Type.BREATH or ev.type == SE.Type.CARRY_DRAG:
		return
	var p := AudioStreamPlayer.new()
	var pb := SoundBank.playback_for(ev)
	p.stream = pb["stream"]
	p.pitch_scale = pb["pitch"]
	var db := -6.0
	if ev.type == SE.Type.STEP:
		db = -20.0
	p.volume_db = db + AudioPrefs.db_for(AudioPrefs.category_of(ev.type))
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()
	if renderer != null:
		var feet: Vector3 = player.global_position
		var radius := clampf(ev.air_radius * 0.5, 1.0, 9.0)
		var strength := 0.8
		if ev.type == SE.Type.STEP:
			strength = 0.35
		renderer.add_ping(feet, radius, strength, 1, 0.8 if ev.type == SE.Type.STEP else 1.6,
			Color(1.0, 1.0, 1.0), "YOU: " + SE.Type.keys()[ev.type])

## Dev label for a ping. These rings are DIRECTION HINTS drawn 2.5 m from you toward the
## sound (the source itself is only marked for exact-position clicks and calls).
func _src_color(ev) -> Color:
	if not DevLabels.on:
		return Color(1.0, 1.0, 1.0)  # neutral ring colour (the map outline has its own colours); source colours are dev-only
	var e = SensoryBus.entities.get(ev.source_id)
	if e != null and is_instance_valid(e) and e.get("marker_color") != null:
		return e.get("marker_color")
	return DevLabels.faction_color(ev.faction)

func _ping_label(ev, verb: String, exact: bool) -> String:
	return "%s %s %s%s" % [SE.Faction.keys()[ev.faction], SE.Type.keys()[ev.type], verb,
		"" if exact else " (direction hint, not the source)"]

func _play_air(ev, s: float, dir: Vector3, occluded: bool) -> void:
	var p := AudioStreamPlayer3D.new()
	var pb := SoundBank.playback_for(ev)
	p.stream = pb["stream"]
	p.pitch_scale = pb["pitch"]
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	p.volume_db = linear_to_db(clampf(sqrt(s), 0.05, 1.0)) + AudioPrefs.db_for(AudioPrefs.category_of(ev.type))
	if ev.type == SE.Type.AMBIENT and ev.signature == SE.Signature.CRICKET:
		p.volume_db += 6.0   # a small, quiet animal in a big dark cave: it must still be heard from a few rooms away
	if ev.type == SE.Type.STEP and ev.faction == SE.Faction.PREDATOR:
		p.volume_db -= 4.0  # M0: heavy steps were fatiguing; still clearly audible when close
	p.bus = OCCLUDED_BUS if occluded else "Master"
	p.finished.connect(p.queue_free)
	add_child(p)
	# Apparent source: right direction, fixed range; loudness comes from s.
	p.global_position = player.get_ear_position() + dir * 4.0
	p.play(pb["from"])
	if float(pb["length"]) > 0.0:
		# an excerpt of a longer recording: fade the end out so it does not click
		var tw := create_tween()
		tw.tween_interval(maxf(float(pb["length"]) - 0.12, 0.05))
		tw.tween_property(p, "volume_db", -50.0, 0.12)
		tw.tween_callback(p.queue_free)

func _play_rumble(s: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = SoundBank.get_stream("rumble")
	p.volume_db = linear_to_db(clampf(s * 0.8, 0.02, 1.0)) + AudioPrefs.db_for("rumble")
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()
