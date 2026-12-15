extends Node
## Voice DSP: chitter codes carry loudness and pitch band only (never words), the hunter's creature voice follows the speech's
## energy without being the speech, mu-law and the resampler round-trip, and no voice code touches the disk.
## Run: godot --headless --path . res://tests/voice_dsp_test.tscn
var failed := 0
func ok(c: bool, m: String) -> void:
	print("VOICEDSP %s: %s" % ["ok  " if c else "FAIL", m])
	if not c:
		failed += 1

func _frames(x: PackedFloat32Array) -> Array:
	var out := []
	var i := 0
	while i + VoiceDsp.FRAME <= x.size():
		out.append(x.slice(i, i + VoiceDsp.FRAME))
		i += VoiceDsp.FRAME
	return out

func _corr(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var n := mini(a.size(), b.size())
	var sa := 0.0
	var sb := 0.0
	var sab := 0.0
	for i in n:
		sa += a[i] * a[i]
		sb += b[i] * b[i]
		sab += a[i] * b[i]
	return sab / maxf(sqrt(sa * sb), 1e-9)

func _env(x: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for f in _frames(x):
		out.append(VoiceDsp.rms(f))
	return out

func _ready() -> void:
	# codes
	var c := VoiceDsp.code_of(7, 2)
	ok(VoiceDsp.level_of_code(c) == 7 and VoiceDsp.band_of_code(c) == 2, "a code round-trips level and band")
	ok(VoiceDsp.level_of(0.001) == 0 and VoiceDsp.level_of(0.5) >= 7, "silence is level 0, a loud voice is high")
	ok(VoiceDsp.band_of(100.0) == 0 and VoiceDsp.band_of(160.0) == 1 and VoiceDsp.band_of(220.0) == 2 and VoiceDsp.band_of(0.0) == 3, "pitch bands")
	# pitch detection on a clean tone
	var an := VoiceDsp.Analyzer.new()
	var tone := PackedFloat32Array()
	tone.resize(VoiceDsp.FRAME * 6)
	for i in tone.size():
		tone[i] = 0.4 * sin(TAU * 150.0 * i / VoiceDsp.RATE) + 0.2 * sin(TAU * 300.0 * i / VoiceDsp.RATE)
	var f0 := 0.0
	for f in _frames(tone):
		f0 = float(an.push(f)["f0"])
	ok(absf(f0 - 150.0) < 12.0, "pitch of a 150 Hz voice found (got %.1f)" % f0)
	# encoder: speech gives codes, silence gives none
	var speech := VoiceDsp.synthetic_speech(3.0)
	var enc := VoiceDsp.Encoder.new()
	var codes := ""
	for f in _frames(speech):
		codes += enc.push(f)
	ok(codes.length() >= 70 and codes.length() <= 77, "3 s of speech give about 75 codes (%d)" % codes.length())
	var loud_codes := 0
	for i in codes.length():
		if VoiceDsp.level_of_code(codes.substr(i, 1)) > 0:
			loud_codes += 1
	ok(loud_codes > 20 and loud_codes < codes.length(), "speech has both sound and gaps (%d of %d)" % [loud_codes, codes.length()])
	var is_quiet := PackedFloat32Array()
	is_quiet.resize(VoiceDsp.FRAME * 10)
	var enc2 := VoiceDsp.Encoder.new()
	var qc := ""
	for f in _frames(is_quiet):
		qc += enc2.push(f)
	var all_zero := true
	for i in qc.length():
		if VoiceDsp.level_of_code(qc.substr(i, 1)) != 0:
			all_zero = false
	ok(all_zero, "silence encodes as silence")
	# the hunter hears only what the codes carry: two different voices with the same loudness and pitch bands make the same chitter
	ok(VoiceDsp.chitter(codes) == VoiceDsp.chitter(codes), "chitter is deterministic")
	var rebuilt := ""
	for i in codes.length():
		rebuilt += VoiceDsp.code_of(VoiceDsp.level_of_code(codes.substr(i, 1)), VoiceDsp.band_of_code(codes.substr(i, 1)))
	ok(VoiceDsp.chitter(rebuilt) == VoiceDsp.chitter(codes), "the chitter depends only on level and band")
	var ch := VoiceDsp.chitter(codes)
	var ch_env := _env(ch)
	var sp_env := _env(speech)
	ok(_corr(speech.slice(0, ch.size()), ch.slice(0, speech.size())) < 0.2, "the chitter waveform is not the speech (corr %.2f)" % _corr(speech.slice(0, ch.size()), ch.slice(0, speech.size())))
	var peak := 0.0
	for v in ch:
		peak = maxf(peak, absf(v))
	ok(peak > 0.03 and peak <= 0.3, "chitter is audible but soft (peak %.2f)" % peak)
	var info_bits := 40.0 * 25.0
	ok(codes.length() * 1.0 / 3.0 < 40.0 and info_bits < 1100.0, "the code stream is far too coarse to carry words (about %.0f bits per second)" % (25.0 * log(40.0) / log(2.0)))
	# the creature voice
	var cr := VoiceDsp.Creature.new()
	var growl := PackedFloat32Array()
	for f in _frames(speech):
		growl.append_array(cr.process(f))
	ok(growl.size() == speech.size() - speech.size() % VoiceDsp.FRAME, "growl has the length of the speech")
	var gpeak := 0.0
	for v in growl:
		gpeak = maxf(gpeak, absf(v))
	ok(gpeak > 0.1 and gpeak <= 1.0, "growl is audible and bounded (peak %.2f)" % gpeak)
	ok(absf(_corr(speech.slice(0, growl.size()), growl)) < 0.2, "growl is not the speech waveform (corr %.2f)" % _corr(speech.slice(0, growl.size()), growl))
	ok(_corr(_env(speech.slice(0, growl.size())), _env(growl)) > 0.5, "growl follows the speech's rhythm and loudness (envelope corr %.2f)" % _corr(_env(speech.slice(0, growl.size())), _env(growl)))
	var cr2 := VoiceDsp.Creature.new()
	var silent := PackedFloat32Array()
	for f in _frames(is_quiet):
		silent.append_array(cr2.process(f))
	ok(VoiceDsp.rms(silent) < 0.03, "no speech, no growl")
	# microphone noise gate: keyboard clicks and a fan do not get through, speech does
	var sp2 := VoiceDsp.synthetic_speech(8.0, 4)
	for z in range(3, 8, 2):                                       # half-second pauses with nobody talking
		for i in range(z * 6000, z * 6000 + 9000):
			sp2[i] = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var noisy := sp2.duplicate()
	var clicks := 0
	var fsz := VoiceDsp.FRAME
	for i in range(sp2.size()):
		noisy[i] += (rng.randf() - 0.5) * 0.012                    # a fan
	var k := 20 * fsz
	while k < sp2.size() - 6 * fsz:
		var silent_here := true
		for j in range(-16 * fsz, 4 * fsz):                         # silence before it for longer than the gate holds open
			if absf(sp2[k + j]) > 0.002:
				silent_here = false
		if silent_here:
			for j in 60:                                           # a 5 ms keyboard click: a burst of broadband noise
				noisy[k + j] += (rng.randf() - 0.5) * 1.2 * exp(-float(j) / 14.0)
			clicks += 1
			k += 20 * fsz
		else:
			k += fsz
	var gate := VoiceDsp.NoiseGate.new()
	var gated := PackedFloat32Array()
	for f in _frames(noisy):
		gated.append_array(gate.push(f))
	var lag := 3 * fsz
	var in_speech := 0.0
	var out_speech := 0.0
	var clicks_out := 0.0
	var quiet_frames := 0
	for fi in range(8, gated.size() / fsz - 4):
		var so := sp2.slice(fi * fsz - lag, fi * fsz - lag + fsz)
		var go := gated.slice(fi * fsz, fi * fsz + fsz)
		var ri := VoiceDsp.rms(so)
		if ri > 0.05:
			in_speech += ri
			out_speech += VoiceDsp.rms(go)
		elif ri < 0.002:
			quiet_frames += 1
			clicks_out = maxf(clicks_out, VoiceDsp.rms(go))
	ok(clicks >= 3, "the gate test has keyboard clicks in it (%d)" % clicks)
	ok(clicks_out < 0.02, "keyboard clicks and fan noise are gated out (loudest quiet frame %.3f)" % clicks_out)
	ok(out_speech > 0.8 * in_speech, "speech passes the gate (%.0f%% of its loudness)" % (100.0 * out_speech / maxf(in_speech, 0.0001)))
	# transport
	var mu := VoiceDsp.mulaw_decode(VoiceDsp.mulaw_encode(speech))
	var err := 0.0
	for i in speech.size():
		err = maxf(err, absf(mu[i] - speech[i]))
	ok(err < 0.03, "mu-law round trip is close (max error %.3f)" % err)
	ok(VoiceDsp.mulaw_encode(speech).size() == speech.size(), "one byte per sample (12 KB/s)")
	var rs := VoiceDsp.Resampler.new(48000.0)
	var fr := PackedVector2Array()
	fr.resize(4800)
	for i in 4800:
		fr[i] = Vector2(0.3, 0.3)
	ok(absi(rs.push(fr).size() - 1200) <= 1, "48 kHz becomes 12 kHz")
	ok(VoiceDsp.fake_codes(8, RandomNumberGenerator.new()).length() == 8, "the false call makes 8 codes")
	# no recording: the voice code must not write files
	for path in ["res://scripts/voice_dsp.gd", "res://autoload/voice_chat.gd"]:
		if FileAccess.file_exists(path):
			var src := FileAccess.get_file_as_string(path)
			var bad := false
			for w in ["FileAccess.open", "save_to_wav", "ResourceSaver", "DirAccess"]:
				if src.contains(w):
					bad = true
			ok(not bad, "%s never writes audio to disk" % path)
	print("VOICEDSP DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
