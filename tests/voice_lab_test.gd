extends Node
## The voice lab runs headless with the test voice in all three modes: packets are made, the hider path plays real-voice samples,
## the hunter path makes chitter windows, the growl path plays growl samples.
## Run: godot --headless --path . res://tests/voice_lab_test.tscn
var failed := 0
var lab: Node
var step := 0
var t := 0.0
func ok(c: bool, m: String) -> void:
	print("VOICELAB %s: %s" % ["ok  " if c else "FAIL", m])
	if not c:
		failed += 1
func _ready() -> void:
	lab = load("res://scenes/voice_lab.tscn").instantiate()
	add_child(lab)
func _process(delta: float) -> void:
	t += delta
	if step == 0:
		lab._set_mode(1)
		lab.start_test_phrase()
		step = 1
		t = 0.0
	elif step == 1 and t > 4.6:
		ok(lab.packets > 50, "mode 1: the test voice made packets (%d)" % lab.packets)
		ok(lab.played_samples > 20000, "mode 1: the real voice reached the player (%d samples)" % lab.played_samples)
		lab.packets = 0
		lab.played_samples = 0
		lab._set_mode(2)
		lab.start_test_phrase()
		step = 2
		t = 0.0
	elif step == 2 and t > 4.8:
		ok(lab.chitter_windows >= 4, "mode 2: chitter windows were played (%d)" % lab.chitter_windows)
		ok(lab.played_samples == 0, "mode 2: the real voice was never played")
		lab._set_mode(3)
		lab.start_test_phrase()
		step = 3
		t = 0.0
	elif step == 3 and t > 4.6:
		ok(lab.played_samples > 20000, "mode 3: the growl reached the player (%d samples)" % lab.played_samples)
		lab.queue_free()
		step = 4
	elif step == 4:
		ok(not VoiceChat.lab_mode, "leaving the lab resets the voice chat")
		print("VOICELAB DONE failed=%d" % failed)
		get_tree().quit(1 if failed > 0 else 0)
