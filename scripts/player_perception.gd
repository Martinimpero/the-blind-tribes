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

func _ready() -> void:
	_ensure_occluded_bus()
	SensoryBus.event_received.connect(_on_event)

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

func _on_event(ev) -> void:
	if player == null or player.held:
		return      # a hunter held back during the hiding period hears nothing
	if ev.is_pulse() and player.entity_id in ev.reveal_receivers and renderer != null:
		renderer.add_pulse(ev)
	if player.spectating:
		var h = player._spectate_target()
		if h != null and ev.source_id == h.entity_id:
			return      # the hunter does not hear itself: neither does the one listening through its ears
	if ev.source_id == player.entity_id:
		_own_feedback(ev)
		return
	var r := Propagation.evaluate(ev, player.get_ear_position(), player.listen_ground_position(),
		T.k_air_player, player.get_k_ground())
	var s_air: float = r["s_air"]
	var s_ground: float = r["s_ground"]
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
			DevLabels.faction_color(SE.Faction.TRIBE), "YOU: " + SE.Type.keys()[ev.type])

## Dev label for a ping. These rings are DIRECTION HINTS drawn 2.5 m from you toward the
## sound (the source itself is only marked for exact-position clicks and calls).
func _src_color(ev) -> Color:
	if not DevLabels.on:
		return Color(0.55, 0.85, 1.0)  # neutral ring colour; source colours are dev-only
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
