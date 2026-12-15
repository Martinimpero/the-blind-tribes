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
const CHIRP_HZ := [3000.0, 3700.0, 4400.0, 5100.0]   # start frequency of the bat-like squeak per pitch band (12 kHz sampling: below 6 kHz)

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
		# a bat: very short, clean, falling squeaks in quick groups (louder speech = a denser, higher-flying group)
		var base: float = CHIRP_HZ[band_of_code(c)]
		var k := 1 + (level + 1) / 3
		for j in k:
			var h := _hash(ci * 7 + j * 131 + seed_)
			var start := ci * PACKET + j * PACKET / k + int(h * float(PACKET) / (3.0 * k))
			var f_hi := base * (0.95 + 0.1 * _hash(ci * 13 + j + 5 + seed_))
			var f_lo := f_hi * (0.38 + 0.1 * h)
			var len := 120 + int(70.0 * h)                  # 10 to 16 ms
			var amp := minf(0.05 + 0.017 * level, 0.2)
			var phase := 0.0
			for i in len:
				var idx := start + i
				if idx >= out.size():
					break
				var t := float(i) / len
				var f := f_lo + (f_hi - f_lo) * pow(1.0 - t, 1.7)      # a fast fall, then a slow tail
				phase += TAU * f / RATE
				var env := sin(PI * t)
				out[idx] += sin(phase) * env * env * amp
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
	var an := Analyzer.new()
	var _phase := 0.0
	var _f := 80.0
	var _env := 0.0
	var _trem := 0.0
	var _rough := 0.0
	var _rng := RandomNumberGenerator.new()
	var _b1 := [0.0, 0.0]            # two vocal-tract resonances (state-variable filters): the "aaa" of a roar
	var _b2 := [0.0, 0.0]
	var _bn := [0.0, 0.0]            # the breath of the roar: noise through the upper resonance
	var _lp := 0.0

	func _init() -> void:
		_rng.seed = 7

	static func _svf(st: Array, x: float, fc: float, q: float) -> float:
		var f := 2.0 * sin(PI * minf(fc, 5000.0) / VoiceDsp.RATE)
		var low: float = st[1] + f * st[0]
		var high: float = x - low - st[0] / q
		var band: float = f * high + st[0]
		st[0] = band
		st[1] = low
		return band

	func process(frame: PackedFloat32Array) -> PackedFloat32Array:
		var a: Dictionary = an.push(frame)
		var out := PackedFloat32Array()
		out.resize(frame.size())
		var voiced := int(a["level"]) > 0
		var target := clampf(sqrt(float(a["rms"])) * 1.6, 0.0, 1.0) if voiced else 0.0
		var f_target := 78.0 + _rng.randf() * 8.0
		if float(a["f0"]) > 0.0:
			f_target = clampf(float(a["f0"]) * 0.5, 62.0, 150.0)
		_f += (f_target * (1.0 + 0.03 * (_rng.randf() - 0.5)) - _f) * 0.25
		var bright := float(a["bright"])
		var f1 := 420.0 + 380.0 * bright              # the mouth opens and closes with the speech: "uuAAaa"
		var f2 := 950.0 + 900.0 * bright
		for i in frame.size():
			_phase = fmod(_phase + _f / VoiceDsp.RATE, 1.0)
			_trem = fmod(_trem + 26.0 / VoiceDsp.RATE, 1.0)
			_rough += ((_rng.randf() - 0.5) - _rough) * 0.04
			var saw := _phase * 2.0 - 1.0
			var src := saw - 0.35 * (saw * saw * saw)         # a softer pulse than a bare saw
			var vt: float = _svf(_b1, src, f1, 5.0) * 1.0 + _svf(_b2, src, f2, 5.0) * 0.7
			var breath: float = _svf(_bn, (_rng.randf() - 0.5) * 2.0, f2 * 1.3, 2.5) * 0.5
			var growl_am := 1.0 + 0.28 * sin(TAU * _trem) + 1.2 * _rough      # the rolling rumble in the throat
			_env += (target - _env) * (0.05 if target > _env else 0.012)
			var x: float = (vt * 0.9 * growl_am + breath * (0.4 + 0.6 * _env)) * _env
			_lp += (x - _lp) * 0.7
			out[i] = clampf(tanh(_lp * 0.9) * 0.72, -1.0, 1.0)             # a gentle limiter, not a distortion box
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
