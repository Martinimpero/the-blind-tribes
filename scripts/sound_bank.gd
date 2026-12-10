extends RefCounted
## Procedurally generated PLACEHOLDER sounds. Spec section "Not design, but needed":
## prey, predator and teammate signatures must be clearly different from week 1 (test 5).
## Replace these with real recordings, keeping the three signatures distinct:
##   tribe = two-tone tick, prey = fast high scuttle, predator = low slow thud.

const SE = preload("res://scripts/sensory_event.gd")
const RATE := 22050

static var _cache: Dictionary = {}

static func stream_for(ev) -> AudioStreamWAV:
	var key := "beacon"
	match ev.type:
		SE.Type.STEP:
			match ev.faction:
				SE.Faction.PREY: key = "prey_step"
				SE.Faction.PREDATOR: key = "predator_step"
				_: key = "tribe_step"
		SE.Type.CARRY_DRAG: key = "drag"
		SE.Type.BREATH:
			match ev.faction:
				SE.Faction.PREDATOR: key = "predator_breath"
				SE.Faction.PREY: key = "prey_breath"
				_: key = "breath"
		SE.Type.FEED: key = "prey_feed"
		SE.Type.SCRABBLE: key = "prey_scrabble"
		SE.Type.CLICK: key = "click"
		SE.Type.CALL: key = "call"
		SE.Type.TRIBE_CALL: key = "danger" if ev.variant == 1 else "here"
		SE.Type.POUNCE: key = "whoosh"
		SE.Type.DODGE: key = "whoosh_short"
		SE.Type.SNIFF: key = "predator_sniff"
		SE.Type.PLANT: key = "predator_plant"
		SE.Type.GROWL: key = "predator_growl"
		SE.Type.DISTRESS: key = "prey_chirp" if ev.faction == SE.Faction.PREY else "distress"
		SE.Type.REVIVE: key = "revive"
		SE.Type.CLING: key = "cling"
		SE.Type.GLIDE: key = "glide"
		SE.Type.DIG: key = ["dig_earth", "dig_sediment", "dig_rock", "dig_fail"][clampi(ev.variant, 0, 3)]
		SE.Type.AMBIENT:
			match ev.signature:
				SE.Signature.DRIP: key = "beacon" if ev.variant == 1 else "drip"
				SE.Signature.WATER: key = "stream"
	return get_stream(key)

static func get_stream(key: String) -> AudioStreamWAV:
	if _cache.has(key):
		return _cache[key]
	var s := _build(key)
	_cache[key] = s
	return s

static func _tone(t: float, t0: float, f: float, decay: float) -> float:
	if t < t0:
		return 0.0
	return sin(TAU * f * (t - t0)) * exp(-(t - t0) * decay)

static func _noise() -> float:
	return randf() * 2.0 - 1.0

static func _make(duration: float, fn: Callable) -> AudioStreamWAV:
	var n := int(RATE * duration)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v: float = clampf(fn.call(float(i) / RATE), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s

static func _build(key: String) -> AudioStreamWAV:
	match key:
		"tribe_step":
			return _make(0.2, func(t): return 0.7 * (_tone(t, 0.0, 480.0, 70.0) + 0.8 * _tone(t, 0.09, 360.0, 70.0)))
		"prey_step":
			return _make(0.12, func(t): return 0.5 * (_tone(t, 0.0, 3200.0, 150.0) + _tone(t, 0.03, 3600.0, 150.0) + _tone(t, 0.06, 3000.0, 150.0)))
		"predator_step":
			return _make(0.4, func(t): return 0.9 * (sin(TAU * 55.0 * t) * exp(-t * 11.0)) + 0.3 * _noise() * exp(-t * 30.0))
		"drag":
			return _make(0.3, func(t): return 0.25 * _noise() * sin(PI * t / 0.3) + 0.3 * sin(TAU * 110.0 * t) * sin(PI * t / 0.3))
		"breath":
			return _make(0.3, func(t): return 0.12 * _noise() * sin(PI * t / 0.3))
		"prey_breath":
			return _make(0.25, func(t): return 0.1 * _noise() * sin(PI * t / 0.25) * sin(TAU * 2500.0 * t))
		"predator_breath":
			return _make(0.5, func(t): return 0.4 * (sin(TAU * 80.0 * t) + sin(TAU * 113.0 * t)) * 0.5 * sin(PI * t / 0.5) + 0.08 * _noise())
		"prey_feed":
			return _make(0.25, func(t): return 0.5 * (_tone(t, 0.0, 2400.0, 200.0) + _tone(t, 0.05, 2600.0, 200.0) + _tone(t, 0.10, 2300.0, 200.0) + _tone(t, 0.17, 2500.0, 200.0)))
		"prey_scrabble":
			return _make(0.2, func(t): return 0.5 * _tone(fmod(t, 0.025), 0.0, 3400.0, 220.0))
		"prey_chirp":
			return _make(0.18, func(t): return 0.5 * sin(TAU * (900.0 * t + 0.5 * 3800.0 * t * t)) * sin(PI * t / 0.18))
		"click":
			# sonar ping with two fading echoes
			return _make(0.9, func(t): return 0.7 * (_tone(t, 0.0, 1300.0, 9.0) + 0.4 * _tone(t, 0.22, 1300.0, 11.0) + 0.18 * _tone(t, 0.46, 1300.0, 13.0)))
		"call":
			# deep sonar sweep with a long tail
			return _make(1.4, func(t): return 0.7 * sin(TAU * (260.0 * t + 0.5 * 900.0 * t * t)) * (sin(PI * minf(t, 0.5) / 0.5) if t < 0.5 else exp(-(t - 0.5) * 3.5)) * (1.0 if t < 0.5 else 0.6))
		"here":
			return _make(0.3, func(t): return 0.6 * (_tone(t, 0.0, 600.0, 12.0) + _tone(t, 0.14, 800.0, 12.0)))
		"danger":
			return _make(0.35, func(t): return 0.6 * signf(sin(TAU * 700.0 * t)) * (1.0 if fmod(t, 0.11) < 0.06 else 0.0))
		"distress":
			return _make(0.5, func(t): return 0.5 * sin(TAU * 450.0 * t + 4.0 * sin(TAU * 7.0 * t)) * sin(PI * t / 0.5))
		"revive":
			return _make(0.3, func(t): return 0.4 * (_tone(t, 0.0, 520.0, 14.0) + _tone(t, 0.12, 660.0, 14.0)))
		"whoosh":
			return _make(0.3, func(t): return 0.35 * _noise() * sin(PI * t / 0.3))
		# Digging signatures (temporary): earth = muffled low scrape, sediment = loose granular grains,
		# soft rock = sharp cracking impacts, failed strike = a hard ring with a thud.
		"dig_earth":
			return _make(0.35, func(t): return 0.5 * sin(PI * t / 0.35) * (sin(TAU * 85.0 * t) + 0.6 * sin(TAU * 130.0 * t)) + 0.1 * _noise() * sin(PI * t / 0.35))
		"dig_sediment":
			return _make(0.35, func(t): return 0.45 * _noise() * (1.0 if fmod(t * 38.0, 1.0) < 0.22 else 0.0) * (1.0 - t / 0.35))
		"dig_rock":
			return _make(0.28, func(t): return 0.6 * _noise() * exp(-t * 45.0) + 0.5 * _tone(t, 0.0, 1500.0, 55.0) + 0.45 * _noise() * exp(-(t - 0.09) * 60.0) * (1.0 if t > 0.09 else 0.0) + 0.3 * _tone(t, 0.09, 2100.0, 70.0))
		"dig_fail":
			return _make(0.45, func(t): return 0.55 * (_tone(t, 0.0, 2300.0, 11.0) + 0.7 * _tone(t, 0.0, 3150.0, 14.0)) + 0.6 * _tone(t, 0.0, 120.0, 25.0))
		# Clinging (temporary): a fast scratchy rasp of claws on stone, two short strokes.
		"cling":
			return _make(0.3, func(t): return 0.5 * _noise() * (exp(-t * 28.0) + 0.8 * exp(-(t - 0.14) * 30.0) * (1.0 if t > 0.14 else 0.0)) * (0.55 + 0.45 * sin(TAU * 170.0 * t)) + 0.15 * _tone(t, 0.0, 2600.0, 40.0))
		# Gliding (temporary): soft rushing air, a slow swell.
		"glide":
			return _make(0.5, func(t): return 0.28 * _noise() * sin(PI * t / 0.5) * (0.6 + 0.4 * sin(TAU * 9.0 * t)))
		"whoosh_short":
			return _make(0.15, func(t): return 0.3 * _noise() * sin(PI * t / 0.15))
		"predator_sniff":
			return _make(0.4, func(t): return 0.3 * _noise() * (1.0 if fmod(t, 0.2) < 0.1 else 0.0) * sin(PI * fmod(t, 0.2) / 0.1))
		"predator_plant":
			return _make(0.25, func(t): return 0.8 * sin(TAU * 45.0 * t) * exp(-t * 9.0) + 0.2 * _noise() * exp(-t * 20.0))
		"predator_growl":
			return _make(0.7, func(t): return 0.6 * (sin(TAU * 85.0 * t + 3.0 * sin(TAU * 14.0 * t)) + 0.5 * sin(TAU * 170.0 * t)) * 0.6 * sin(PI * t / 0.7))
		"drip":
			return _make(0.25, func(t): return 0.6 * _tone(t, 0.0, 1400.0, 50.0) + 0.2 * _tone(t, 0.0, 2100.0, 70.0))
		"stream":
			return _make(0.5, func(t): return 0.15 * _noise())
		"rumble":
			return _make(0.4, func(t): return 0.7 * sin(TAU * 40.0 * t) * sin(PI * t / 0.4) + 0.1 * _noise() * sin(PI * t / 0.4))
		_:  # beacon hum (test exit)
			return _make(0.5, func(t): return 0.3 * (sin(TAU * 220.0 * t) + 0.5 * sin(TAU * 330.0 * t)) * sin(PI * t / 0.5))
