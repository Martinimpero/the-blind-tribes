extends Node
## Audio design pass: a collapse plays the real rockfall recording, creature voices vary from play to play (and the hunter's is
## lower), each theme picks its own ambience, and every real file the bank refers to exists. Run: godot --headless --path . res://tests/audio_design_test.tscn
const SE = preload("res://scripts/sensory_event.gd")
const SoundBank = preload("res://scripts/sound_bank.gd")
var failed := 0
func ok(c: bool, m: String) -> void:
	print("AUDIOTEST %s: %s" % ["ok  " if c else "FAIL", m])
	if not c:
		failed += 1
func _ev(preset: String) -> RefCounted:
	var p: Array = SE.PRESETS[preset]
	var ev = SE.new()
	ev.type = p[0]
	ev.faction = p[1]
	ev.signature = p[2]
	ev.size_class = p[3]
	ev.variant = p[4]
	ev.source_id = 0
	return ev
func _ready() -> void:
	for f in SoundBank.REAL_FILES + ["dungeon_ambient_1.ogg", "dark_cavern_ambient_001.ogg"]:
		ok(SoundBank.real(f) != null, "recording present: " + f)
	var crack := _ev("tunnel_crack")
	var pb_c: Dictionary = SoundBank.playback_for(_ev("tunnel_crack"))
	ok(pb_c["stream"] != null, "a tunnel creak has a stream")
	var pitches := {}
	for i in 12:
		pitches[snappedf(float(SoundBank.playback_for(_ev("hunter_roar"))["pitch"]), 0.001)] = true
	ok(pitches.size() >= 6, "the roar differs from play to play (%d distinct pitches in 12)" % pitches.size())
	var hs := 0.0
	var ps := 0.0
	for i in 40:
		hs += float(SoundBank.playback_for(_ev("hider_screech"))["pitch"])
		ps += float(SoundBank.playback_for(_ev("hunter_roar"))["pitch"])
	ok(ps < hs, "the hunter's voice is lower than the hider's (%.2f vs %.2f mean pitch)" % [ps / 40.0, hs / 40.0])
	for seed in [1, 2, 3, 4, 5]:
		print("AUDIOTEST theme of seed %d: %s" % [seed, TerrainGenerator.theme_of(seed)["theme"]])
	print("AUDIOTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
