class_name VoiceDsp
extends RefCounted
## Voice processing for the asymmetric voice chat (see docs/VOICE.md). Pure functions and small state objects, no nodes and
## no audio device, so the whole thing is testable headless.
##
## Three things live here:
##  - Encoder: reduces speech to "chitter codes" (one character per 40 ms: loudness 0..9 and a coarse pitch band 0..3).
##    That is all the hunter ever receives of a hider's voice. ChitterSynth turns codes into a creature sound.
##  - Creature: the hunter's voice. Speech goes in, a pitched-down growl that follows the loudness, pitch contour and
##    brightness of the speech comes out. The original speech is never transmitted.
##  - mu-law and a resampler, to send the hiders' real voice cheaply (12 kHz, 8 bit, about 12 KB/s).
## Nothing here writes audio to disk (a test checks that).

const RATE := 12000
const FRAME := 240              # 20 ms
const PACKET := 480             # 40 ms: one chitter code, one network packet
const CODE_BASE := 48
const CLICK_HZ := [1500.0, 1900.0, 2400.0, 2900.0]   # ring frequency of the sonar click per pitch band: dull to bright, never shrill

# ---------------------------------------------------------------- levels and codes

static func rms(x: PackedFloat32Array) -> float:
	if x.is_empty():
		return 0.0
	var s := 0.0
	for v in x:
		s += v * v
	return sqrt(s / x.size())

## 0 = silence, 1..9 = loudness in 4 dB steps.
static func level_of(r: float) -> int:
	if r < 0.008:
		return 0
	var db := 20.0 * log(r) / 2.302585
	return clampi(int((db + 42.0) / 4.0) + 1, 1, 9)

static func band_of(f0: float) -> int:
	if f0 <= 0.0:
		return 3            # no pitch (hissing, consonants): the bright chirp
	if f0 < 130.0:
		return 0
	if f0 < 190.0:
		return 1
	if f0 < 270.0:
		return 2
	return 3

static func code_of(level: int, band: int) -> String:
	return char(CODE_BASE + clampi(level, 0, 9) * 4 + clampi(band, 0, 3))

static func level_of_code(c: String) -> int:
	return clampi((c.unicode_at(0) - CODE_BASE) / 4, 0, 9)

static func band_of_code(c: String) -> int:
	return clampi((c.unicode_at(0) - CODE_BASE) % 4, 0, 3)

## A made-up chatter of `n` codes (the False Call: a bluff that sounds like hiders talking).
static func fake_codes(n: int, rng: RandomNumberGenerator) -> String:
	var out := ""
	var talking := true
	for i in n:
		if rng.randf() < 0.22:
			talking = not talking
		out += code_of(rng.randi_range(4, 8), rng.randi_range(0, 3)) if talking else code_of(0, 0)
	return out

# ---------------------------------------------------------------- analysis

class Analyzer extends RefCounted:
	var _prev := PackedFloat32Array()
	var last := {"rms": 0.0, "level": 0, "f0": 0.0, "bright": 0.0}

	## One 20 ms frame in (12 kHz, -1..1). Returns {rms, level, f0 (0 = unvoiced), bright (0..1)}.
	func push(frame: PackedFloat32Array) -> Dictionary:
		var r := VoiceDsp.rms(frame)
		var f0 := 0.0
		if r >= 0.008 and not _prev.is_empty():
			f0 = _pitch(frame)
		var zc := 0
		for i in range(1, frame.size()):
			if (frame[i] >= 0.0) != (frame[i - 1] >= 0.0):
				zc += 1
		last = {"rms": r, "level": VoiceDsp.level_of(r), "f0": f0, "bright": clampf(float(zc) / frame.size() * 3.0, 0.0, 1.0)}
		_prev = frame
		return last

	## Autocorrelation over the last 40 ms at 6 kHz, 70..400 Hz. Returns 0 when there is no clear pitch.
	func _pitch(frame: PackedFloat32Array) -> float:
		var n := (_prev.size() + frame.size()) / 2
		var x := PackedFloat32Array()
		x.resize(n)
		var mean := 0.0
		for i in n:
			var a := _prev[i * 2] if i * 2 < _prev.size() else frame[i * 2 - _prev.size()]
			var b := _prev[i * 2 + 1] if i * 2 + 1 < _prev.size() else frame[i * 2 + 1 - _prev.size()]
			x[i] = (a + b) * 0.5
			mean += x[i]
		mean /= n
		var e0 := 0.0
		for i in n:
			x[i] -= mean
			e0 += x[i] * x[i]
		if e0 < 1e-6:
			return 0.0
		var norms := PackedFloat32Array()
		var best := 0.0
		for lag in range(15, 87):
			var s := 0.0
			for i in n - lag:
				s += x[i] * x[i + lag]
			var norm := s / (e0 * float(n - lag) / n)
			norms.append(norm)
			best = maxf(best, norm)
		if best < 0.45:
			return 0.0
		# the shortest lag that is nearly as good as the best one (a voice also correlates at twice its period)
		for k in range(1, norms.size() - 1):
			if norms[k] >= best * 0.88 and norms[k] >= norms[k - 1] and norms[k] >= norms[k + 1]:
				return 6000.0 / (15 + k)
		return 0.0

## Speech frames in, one chitter code per 40 ms out (an empty string on every other frame).
class Encoder extends RefCounted:
	var an := Analyzer.new()
	var _held = null

	func push(frame: PackedFloat32Array) -> String:
		var a: Dictionary = an.push(frame)
		if _held == null:
			_held = a
			return ""
		var b: Dictionary = _held
		_held = null
		var loud: Dictionary = a if int(a["level"]) >= int(b["level"]) else b
		var level := int(loud["level"])
		return VoiceDsp.code_of(level, VoiceDsp.band_of(float(loud["f0"])))

# ---------------------------------------------------------------- the chitter

## Codes in, creature sound out (12 kHz). Deterministic: the same codes always make the same sound.
static func chitter(codes: String, seed_: int = 0) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(codes.length() * PACKET)
	for ci in codes.length():
		var c := codes.substr(ci, 1)
		var level := level_of_code(c)
		if level == 0:
			continue
		# a bat's sonar: soft, dry clicks, never a tone. Louder speech = a faster train (a rising "tik tik-tik-tiktiktik"); the pitch
		# band only tunes how dull or bright the click is.
		var ring: float = CLICK_HZ[band_of_code(c)]
		var k := 1 + (level + 1) / 3
		for j in k:
			var h := _hash(ci * 7 + j * 131 + seed_)
			var spacing := float(PACKET) / float(k)
			var start := ci * PACKET + int(float(j) * spacing + h * spacing * 0.3)
			var f := ring * (0.93 + 0.14 * _hash(ci * 13 + j + 5 + seed_))
			var amp := minf(0.04 + 0.013 * level, 0.15)
			var len := 56                                    # about 4.5 ms
			var phase := 0.0
			for i in len:
				var idx := start + i
				if idx >= out.size():
					break
				var t := float(i) / len
				phase += TAU * f / RATE
				var env := minf(float(i) / 5.0, 1.0) * exp(-t * 6.0)     # a quick, soft onset and a short ring
				var tick := (_hash(idx * 3 + seed_) - 0.5) * 0.5 * exp(-t * 14.0)    # a little air in the very first instants
				out[idx] += (sin(phase) + tick) * env * amp
	for i in out.size():
		out[i] = clampf(out[i], -1.0, 1.0)
	return out

static func _hash(n: int) -> float:
	var v := (n * 2654435761 + 40503) & 0xFFFFFF
	v = (v ^ (v >> 9)) * 31 & 0xFFFFFF
	return float(v) / float(0xFFFFFF)

# ---------------------------------------------------------------- the hunter's voice

## Streaming speech to growl. Feed 20 ms frames; get 20 ms frames. Keeps loudness, pitch contour and brightness
## (so it is still good for calling, taunting and laughing) but replaces the voice with a rough low carrier.
class Creature extends RefCounted:
	## The hunter's voice: a channel vocoder. The carrier is a REAL animal growl (assets/audio/voice/growl_carrier.wav, CC0, split
	## into BANDS frequency bands once); the speech only decides how loud each band is, 20 ms at a time. So the rhythm, the stress
	## and the coarse "shape" of the words come through (you can barely make out what is said) while the sound itself is the
	## growl, with its own pitch and texture. Fewer bands = harder to understand (BANDS 5 is a pure rumble, 12 is nearly clear).
	const BANDS := 9
	const LOW_HZ := 180.0
	const HIGH_HZ := 4800.0
	const RATE_SCALE := 0.6                 # the growl plays much slower than recorded: lower, bigger, throatier
	static var _loops: Array = []            # per band: PackedFloat32Array of the carrier, shared by every instance

	var an := Analyzer.new()
	var _sp: Array = []                     # speech band-pass states
	var _env: Array = []
	var _pos := 0.0
	var _gain := 0.0
	var _hp := [0.0, 0.0]
	var _rng := RandomNumberGenerator.new()

	func _init() -> void:
		_rng.seed = 7
		for i in BANDS:
			_sp.append([0.0, 0.0])
			_env.append(0.0)
		if _loops.is_empty():
			_build_loops()
		if not _loops.is_empty():
			_pos = _rng.randf() * float((_loops[0] as PackedFloat32Array).size())

	static func _edge(i: int) -> float:
		return LOW_HZ * pow(HIGH_HZ / LOW_HZ, float(i) / BANDS)

	static func _band_fc(i: int) -> float:
		return sqrt(_edge(i) * _edge(i + 1))

	## Band-pass of a trapezoidal (TPT) state-variable filter: stable at any frequency below Nyquist.
	static func _svf(st: Array, x: float, fc: float, q: float) -> float:
		var g := tan(PI * minf(fc, 5500.0) / VoiceDsp.RATE)
		var k := 1.0 / q
		var a1 := 1.0 / (1.0 + g * (g + k))
		var hp: float = (x - (g + k) * st[0] - st[1]) * a1
		var bp: float = g * hp + st[0]
		st[0] = g * hp + bp
		var lp: float = g * bp + st[1]
		st[1] = g * bp + lp
		return bp * k

	static func carrier() -> PackedFloat32Array:
		var out := PackedFloat32Array()
		var st = load("res://assets/audio/voice/growl_carrier.wav")
		if st is AudioStreamWAV and (st as AudioStreamWAV).format == AudioStreamWAV.FORMAT_16_BITS:
			var d: PackedByteArray = (st as AudioStreamWAV).data
			out.resize(d.size() / 2)
			for i in out.size():
				var v := int(d[i * 2]) | (int(d[i * 2 + 1]) << 8)
				out[i] = float(v - 65536 if v >= 32768 else v) / 32768.0
		return out

	static func _build_loops() -> void:
		var src := carrier()
		if src.is_empty():                       # no asset (should not happen): a noise carrier is better than silence
			var r := RandomNumberGenerator.new()
			r.seed = 3
			src.resize(24000)
			for i in src.size():
				src[i] = (r.randf() - 0.5) * 0.6
		for i in BANDS:
			var st := [0.0, 0.0]
			var out := PackedFloat32Array()
			out.resize(src.size())
			var fc := _band_fc(i)
			# run the loop twice so the filter state is settled at the join, keep the second pass
			for pass_i in 2:
				for k in src.size():
					var y := _svf(st, src[k], fc, 3.0)
					if pass_i == 1:
						out[k] = y
			# even out each band's loudness, so a band carries speech at its own level and not the growl's spectrum
			var e := 0.0
			for k in out.size():
				e += out[k] * out[k]
			var g := 0.1 / maxf(sqrt(e / out.size()), 0.0001)
			for k in out.size():
				out[k] *= g
			_loops.append(out)

	func process(frame: PackedFloat32Array) -> PackedFloat32Array:
		var a: Dictionary = an.push(frame)
		var out := PackedFloat32Array()
		out.resize(frame.size())
		if _loops.is_empty():
			return out
		var n: int = (_loops[0] as PackedFloat32Array).size()
		var talking := int(a["level"]) > 0
		var smooth := 1.0 - exp(-1.0 / (0.012 * VoiceDsp.RATE))
		for i in frame.size():
			var x := frame[i]
			_hp[1] += (x - _hp[1]) * 0.04               # a little DC / rumble removal before the bands
			x -= _hp[1]
			var pi_ := int(_pos)
			var fr := _pos - float(pi_)
			var acc := 0.0
			for b in BANDS:
				var sb := _svf(_sp[b], x, _band_fc(b), 3.0)
				_env[b] += (absf(sb) - _env[b]) * smooth
				var loop: PackedFloat32Array = _loops[b]
				var c: float = lerpf(loop[pi_ % n], loop[(pi_ + 1) % n], fr)
				# compress the band loudness (a power law) so quiet bands and soft words still come through the growl
				acc += c * pow(_env[b] * 4.0, 0.6) * (1.15 - 0.07 * float(b))      # a slight tilt towards the low-mids: guttural, not hissy
			_pos += RATE_SCALE
			if _pos >= float(n):
				_pos -= float(n)
			_gain += ((1.0 if talking else 0.0) - _gain) * 0.05
			out[i] = clampf(tanh(acc * _gain * 2.3) * 0.4, -1.0, 1.0)
		return out

# ---------------------------------------------------------------- microphone clean-up

## Noise gate for the live microphone (not used for the synthetic voices). Keyboard clicks, mouse clicks, a fan, breathing: none
## of them are voiced, and speech is. A frame counts as speech only if it has a clear pitch above the noise floor; the gate opens
## when 3 of the last 4 frames are speech (it looks ahead 60 ms, so the start of a word is not cut off), stays open 240 ms (so
## consonants and breaths inside a sentence pass) and ramps (5 ms) so it never clicks itself. A 100 Hz high-pass removes the rumble
## of desk thumps first.
class NoiseGate extends RefCounted:
	var an := Analyzer.new()
	var floor_rms := 0.004
	var _q: Array = []                 # [{frame, voiced}], oldest first
	var _hold := 0
	var _g := 0.0
	var _hp_x := 0.0
	var _hp_y := 0.0
	var open := false

	func _highpass(frame: PackedFloat32Array) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		out.resize(frame.size())
		var a := exp(-TAU * 100.0 / VoiceDsp.RATE)
		for i in frame.size():
			_hp_y = a * (_hp_y + frame[i] - _hp_x)
			_hp_x = frame[i]
			out[i] = _hp_y
		return out

	## One 20 ms frame in, one (60 ms older) frame out, silent when it is not speech.
	func push(frame: PackedFloat32Array) -> PackedFloat32Array:
		var f := _highpass(frame)
		var a: Dictionary = an.push(f)
		var r := float(a["rms"])
		var voiced := float(a["f0"]) > 0.0 and r > maxf(0.006, floor_rms * 2.2)
		if not voiced:
			floor_rms = lerpf(floor_rms, minf(r, 0.05), 0.02)
		_q.append({"frame": f, "voiced": voiced})
		if _q.size() > 4:
			_q.pop_front()
		var n := 0
		for e in _q:
			if e["voiced"]:
				n += 1
		if n >= 3:
			_hold = 12
		elif _hold > 0:
			_hold -= 1
		open = _hold > 0
		var cur: PackedFloat32Array = _q[0]["frame"] if _q.size() >= 4 else PackedFloat32Array()
		var out := PackedFloat32Array()
		out.resize(frame.size())
		var target := 1.0 if open else 0.0
		for i in out.size():
			_g += clampf(target - _g, -1.0 / 60.0, 1.0 / 60.0)
			out[i] = cur[i] * _g if i < cur.size() else 0.0
		return out

# ---------------------------------------------------------------- sending the real voice

static func mulaw_encode(x: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(x.size())
	var inv := 1.0 / log(256.0)
	for i in x.size():
		var v := clampf(x[i], -1.0, 1.0)
		var y := signf(v) * log(1.0 + 255.0 * absf(v)) * inv
		out[i] = clampi(int((y + 1.0) * 127.5 + 0.5), 0, 255)
	return out

static func mulaw_decode(b: PackedByteArray) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(b.size())
	for i in b.size():
		var y := float(b[i]) / 127.5 - 1.0
		out[i] = signf(y) * (pow(256.0, absf(y)) - 1.0) / 255.0
	return out

## Mix-rate stereo in, 12 kHz mono out (a box average: a cheap low-pass as well).
class Resampler extends RefCounted:
	var ratio: float
	var _phase := 0.0
	var _sum := 0.0
	var _cnt := 0

	func _init(mix_rate: float) -> void:
		ratio = mix_rate / VoiceDsp.RATE

	func push(frames: PackedVector2Array) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		for f in frames:
			_sum += (f.x + f.y) * 0.5
			_cnt += 1
			_phase += 1.0
			if _phase >= ratio:
				_phase -= ratio
				out.append(_sum / _cnt)
				_sum = 0.0
				_cnt = 0
		return out

static func to_stream(samples: PackedFloat32Array) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	var b := PackedByteArray()
	b.resize(samples.size() * 2)
	for i in samples.size():
		b.encode_s16(i * 2, clampi(int(samples[i] * 32767.0), -32768, 32767))
	s.data = b
	return s

## A made-up, speech-like test signal (a harmonic voice with a wandering pitch, vowel-like brightness changes and
## syllable gaps). For tests and for trying the voice lab without a microphone.
static func synthetic_speech(seconds: float, seed_: int = 1) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var f := 120.0
	var syl := 0.0
	var f_goal := 120.0
	var next_change := 0
	for i in n:
		if i >= next_change:
			f_goal = rng.randf_range(95.0, 230.0)
			syl = 0.0 if syl > 0.5 and rng.randf() < 0.35 else 1.0
			next_change = i + int(rng.randf_range(0.08, 0.22) * RATE)
		f += (f_goal - f) * 0.0006
		phase = fmod(phase + f / RATE, 1.0)
		var s := 0.0
		for h in range(1, 9):
			s += sin(TAU * phase * h) / h * (1.0 if h < 4 else 0.6)
		var amp := 0.28 * syl * (0.6 + 0.4 * sin(TAU * 4.0 * float(i) / RATE))
		out[i] = clampf(s * amp, -1.0, 1.0)
	return out
