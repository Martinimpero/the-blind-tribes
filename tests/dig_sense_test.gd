extends Node
## Solo headless test (M4.4): digging feedback. Four distinct material signatures (sound + tremor radii),
## a failed strike on hard rock that makes noise but no edit, and the predator hearing a dig through the
## ordinary sensory rules (no special case). Run: godot --headless --path . res://tests/dig_sense_test.tscn
const SE = preload("res://scripts/sensory_event.gd")
const SoundBank = preload("res://scripts/sound_bank.gd")
const PlayerScript = preload("res://scripts/player_controller.gd")
const Tuning = preload("res://resources/tuning.gd")
var t := 0.0
var step := 0
var failed := 0
var pl: Node
var cave: Node
var pred: Node
var got := {}
var heard_before := 0.0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("SENSETEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())
	SensoryBus.event_received.connect(func(ev) -> void:
		if ev.type == SE.Type.DIG:
			got[ev.variant] = got.get(ev.variant, 0) + 1)

func _zcr(s: AudioStreamWAV) -> float:
	var d := s.data
	var n := d.size() / 2
	var z := 0
	var prev := 0
	for i in n:
		var v := d.decode_s16(i * 2)
		if (v >= 0) != (prev >= 0):
			z += 1
		prev = v
	return float(z) / maxf(n / float(s.mix_rate), 0.001)

func _rms(s: AudioStreamWAV) -> float:
	var d := s.data
	var n := d.size() / 2
	var a := 0.0
	for i in n:
		var v := d.decode_s16(i * 2) / 32768.0
		a += v * v
	return sqrt(a / maxf(n, 1.0))

func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		cave = get_tree().get_first_node_in_group("cave")
		pred = get_tree().get_first_node_in_group("predator")
		return
	match step:
		0:
			if t < 1.5:
				return
			var T := Tuning.get_default() as Tuning
			var names := ["player_dig_earth", "player_dig_sediment", "player_dig_rock", "player_dig_fail"]
			var keys := ["dig_earth", "dig_sediment", "dig_rock", "dig_fail"]
			ok(T.radii["player_dig_rock"].y > T.radii["player_dig_earth"].y and T.radii["player_dig_earth"].y > T.radii["player_dig_sediment"].y, "tremor reach: soft rock > earth > sediment")
			ok(T.radii["player_dig_rock"].x > T.radii["player_dig_earth"].x, "air reach: soft rock is louder than muffled earth")
			var sig := {}
			for k in keys:
				var s := SoundBank.get_stream(k)
				sig[k] = [snappedf(_zcr(s), 100.0), snappedf(_rms(s), 0.01), s.data.size()]
			print("SENSETEST signatures [zero-crossings/s, rms, bytes]: ", sig)
			var distinct := true
			for i in 4:
				for j in range(i + 1, 4):
					var a: Array = sig[keys[i]]
					var b: Array = sig[keys[j]]
					if absf(a[0] - b[0]) < 300.0 and absf(a[1] - b[1]) < 0.02:
						distinct = false
						print("SENSETEST   too alike: %s / %s" % [keys[i], keys[j]])
			ok(distinct, "the four dig sounds are clearly different from each other")
			ok(sig["dig_earth"][0] < sig["dig_rock"][0] and sig["dig_earth"][0] < sig["dig_fail"][0], "earth is the dullest (lowest pitch content)")
			ok(PlayerScript.dig_action_for(TerrainVolume.Mat.EARTH) == "dig_earth" and PlayerScript.dig_action_for(TerrainVolume.Mat.SEDIMENT) == "dig_sediment" and PlayerScript.dig_action_for(TerrainVolume.Mat.SOFT_ROCK) == "dig_rock" and PlayerScript.dig_action_for(TerrainVolume.Mat.HARD_ROCK) == "dig_fail" and PlayerScript.dig_action_for(TerrainVolume.Mat.MASONRY) == "dig_fail", "each material maps to its own signature; hard rock and masonry are a failed strike")
			# the sound of every variant reaches the audio layer
			for v in 4:
				var ev := SE.new()
				ev.type = SE.Type.DIG
				ev.variant = v
				ok(SoundBank.stream_for(ev) == SoundBank.get_stream(keys[v]), "variant %d plays %s" % [v, keys[v]])
			# failed strike: noise, no edit
			var ts: TerrainSync = get_tree().get_first_node_in_group("terrain_sync")
			set_meta("edits", ts.edit_log.size())
			SensoryBus.request_action(pl.entity_id, "dig_fail")
			step = 1
			t = 0.0
		1:
			if t > 0.5:
				var ts: TerrainSync = get_tree().get_first_node_in_group("terrain_sync")
				ok(got.get(3, 0) >= 1 and ts.edit_log.size() == int(get_meta("edits")), "a failed strike makes a sound event and no terrain edit")
				# the predator hears an earth dig 4 m away through the ordinary rules
				if pred == null:
					ok(false, "predator found")
					_done()
					return
				pred.global_position = pl.global_position + Vector3(4, 0, 0)
				heard_before = pred._last_perceived
				SensoryBus.emit_preset("player_dig_earth", pl.global_position, pl.entity_id)
				step = 2
				t = 0.0
		2:
			if t > 0.3:
				ok(pred._last_perceived > heard_before, "the predator perceived the dig through Propagation (no special case)")
				# far away it hears a soft rock dig by the ground but not a faint sediment one
				pred.global_position = pl.global_position + Vector3(0, 0, 40)
				heard_before = pred._last_perceived
				SensoryBus.emit_preset("player_dig_sediment", pl.global_position, pl.entity_id)
				step = 3
				t = 0.0
		3:
			if t > 0.3:
				ok(pred._last_perceived == heard_before, "a faint sediment dig 40 m away is not perceived")
				_done()

func _done() -> void:
	print("SENSETEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
