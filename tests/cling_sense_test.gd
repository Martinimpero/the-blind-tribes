extends Node
## Solo headless test (M8.4): what clinging sounds like and who hears it. A clinging player who moves emits
## claw events (not footsteps), a still clinger only breathes, the sound is its own signature, the
## tremor reach is longer than the air reach, and the predator hears it through the ordinary rules.
## Run: godot --headless --path . res://tests/cling_sense_test.tscn
const SE = preload("res://scripts/sensory_event.gd")
const SoundBank = preload("res://scripts/sound_bank.gd")
const Tuning = preload("res://resources/tuning.gd")
var t := 0.0
var step := 0
var failed := 0
var pl: Node
var pred: Node
var cling_events := 0
var step_events := 0
var heard_before := 0.0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("CLINGSENSE %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())
	SensoryBus.event_received.connect(func(ev) -> void:
		if ev.source_id != 1:
			return
		if ev.type == SE.Type.CLING:
			cling_events += 1
		elif ev.type == SE.Type.STEP:
			step_events += 1)

func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		pred = get_tree().get_first_node_in_group("predator")
		return
	match step:
		0:
			if t < 1.5:
				return
			var T := Tuning.get_default() as Tuning
			ok(T.radii["player_cling"].y > T.radii["player_cling"].x, "clinging carries further through the rock than through the air")
			ok(T.radii["player_cling"].x < T.radii["player_walk"].x, "claws are quieter in the air than a walk")
			ok(T.radii["player_cling"].y > T.radii["player_creep"].y, "but louder in the rock than creeping")
			var ev := SE.new()
			ev.type = SE.Type.CLING
			ok(SoundBank.stream_for(ev) == SoundBank.get_stream("cling"), "the claw event plays the claw sound")
			ok(SoundBank.get_stream("cling").data.size() > 1000 and SoundBank.get_stream("cling") != SoundBank.get_stream("dig_rock"), "the claw sound exists and is its own")
			pl.test_drive = true
			pl.rotation.y = TAU * 2.0 / 8.0
			pl.test_dir = Vector2(0, -1)
			step = 1
			t = 0.0
		1:
			if t > 5.0:
				step_events = 0
				cling_events = 0
				pl.test_cling = true
				step = 2
				t = 0.0
		2:
			if t > 5.0:
				ok(pl.clinging and pl.is_moving, "clinging and moving")
				ok(cling_events >= 4, "moving on the wall emits claw events (%d in 5 s)" % cling_events)
				# footsteps stop once the claws are on the rock (allow the first moment of the grab)
				ok(step_events <= 2, "and no footsteps while clinging (%d)" % step_events)
				pl.test_dir = Vector2.ZERO
				step = 3
				t = 0.0
				cling_events = 0
		3:
			if t > 2.0:
				ok(cling_events <= 1, "hanging still is silent apart from breathing (%d claw events in 2 s)" % cling_events)
				if pred == null:
					ok(false, "predator found")
					_done()
					return
				pred.global_position = pl.global_position + Vector3(3, 0, 0)
				heard_before = pred._last_perceived
				SensoryBus.emit_preset("player_cling", pl.global_position, pl.entity_id)
				step = 4
				t = 0.0
		4:
			if t > 0.3:
				ok(pred._last_perceived > heard_before, "the predator perceived the claws 3 m away through Propagation (no special case)")
				pred.global_position = pl.global_position + Vector3(0, 0, 45)
				heard_before = pred._last_perceived
				SensoryBus.emit_preset("player_cling", pl.global_position, pl.entity_id)
				step = 5
				t = 0.0
		5:
			if t > 0.3:
				ok(pred._last_perceived == heard_before, "claws 45 m away are not perceived")
				_done()

func _done() -> void:
	print("CLINGSENSE DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
