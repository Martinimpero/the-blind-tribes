extends Node
## Developer tool (not in the suite): writes every synthesised sound as a WAV file into the folder given with SOUND_DIR,
## so they can be analysed outside the engine. Run: SOUND_DIR=... godot --headless --path . res://tests/dump_sounds.tscn
const SoundBank = preload("res://scripts/sound_bank.gd")

func _ready() -> void:
	var dir := OS.get_environment("SOUND_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	for k in SoundBank.ALL_KEYS:
		var s: AudioStreamWAV = SoundBank.get_stream(k)
		s.save_to_wav("%s/%s.wav" % [dir, k])
	print("DUMPED %d" % SoundBank.ALL_KEYS.size())
	get_tree().quit()
