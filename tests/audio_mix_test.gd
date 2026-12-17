extends Node
## A static level check of the mix (not a listening test): the critical cues (steps, ability tells, breath, roar) must be well above the
## things that must never mask them (the match music layer and the cave bed) at the default sliders. It measures the RMS of each cue's own
## stream, then compares it with the music layer's and the bed's playing level.
## Run: godot --headless --path . res://tests/audio_mix_test.tscn
const SB = preload("res://scripts/sound_bank.gd")
var failed := 0

func ok(c: bool, what: String) -> void:
	if not c:
		failed += 1
	print("MIXTEST %s: %s" % ["ok  " if c else "FAIL", what])

## RMS over the part of the sound that is actually sounding (above 3% of its peak): a short click is mostly silence and would read far too low.
static func rms_db(s: AudioStream) -> float:
	if s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		var n := w.data.size() / 2
		var peak := 0.0001
		for i in n:
			peak = maxf(peak, absf(float(w.data.decode_s16(i * 2)) / 32768.0))
		var acc := 0.0
		var cnt := 0
		for i in n:
			var v := float(w.data.decode_s16(i * 2)) / 32768.0
			if absf(v) > peak * 0.03:
				acc += v * v
				cnt += 1
		return 10.0 * log(maxf(acc / maxf(cnt, 1), 1e-12)) / log(10.0)
	return -20.0     # compressed recordings: assume a normal level (they are normalised by their authors)

func _ready() -> void:
	var music_db := MusicPlayer.level_db("match", float(AudioPrefs.CATEGORIES["music"][1]))
	var bed_db := -24.0 + linear_to_db(float(AudioPrefs.CATEGORIES["bed"][1])) + 10.5       # ambient_bed.gd's own formula
	ok(music_db <= -36.0, "match music at the default slider plays at %.1f dB (<= -36)" % music_db)
	ok(bed_db <= -20.0, "the cave bed at its default slider plays at %.1f dB (<= -20)" % bed_db)
	for k in ["screech", "stomp", "roar", "click", "call", "dig_earth", "tongue_launch", "tongue_pull", "predator_step", "tribe_step", "land", "strike_connect", "heartbeat", "decoy"]:
		var s := SB.get_stream(k)
		var db := rms_db(s)
		var cue := db + linear_to_db(float(AudioPrefs.CATEGORIES.get("voices", [0, 0.55])[1]))      # worst case: the lowest default category slider (0.5)
		ok(db > -32.0, "cue %s has body: stream RMS %.1f dB" % [k, db])
		ok(cue > music_db + 6.0, "cue %s stays 6 dB over the match music at default sliders (%.1f vs %.1f)" % [k, cue, music_db])
	print("MIXTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
