extends RefCounted
## Procedurally generated PLACEHOLDER sounds, rebuilt (M9.4) from filtered noise and soft thuds instead of pure
## beeps: nothing here is a clean sine ping any more. Prey, predator and tribe signatures stay clearly different
## (tribe = soft bare-foot pads, prey = fast light patter, predator = heavy low thud). Meant to be replaced by real
## recordings; the keys below are the names to give the files.

const SE = preload("res://scripts/sensory_event.gd")
const RATE := 22050

static var _cache: Dictionary = {}
static var _rng := RandomNumberGenerator.new()   # its own stream: building a sound must not disturb the game's random numbers

static func stream_for(ev) -> AudioStreamWAV:
	var key := "drip"
	match ev.type:
		SE.Type.STEP:
			if ev.signature == SE.Signature.WATER:
				key = "splash" if ev.variant == 1 else "wade"
				return get_stream(key)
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
		SE.Type.TRIBE_CALL: key = "decoy" if ev.variant == 2 else ("danger" if ev.variant == 1 else "here")
		SE.Type.POUNCE: key = "whoosh"
		SE.Type.DODGE: key = "whoosh_short"
		SE.Type.SNIFF: key = "predator_sniff"
		SE.Type.PLANT: key = "predator_plant"
		SE.Type.GROWL: key = "roar" if ev.variant == 1 else "predator_growl"
		SE.Type.DISTRESS: key = "prey_chirp" if ev.faction == SE.Faction.PREY else "distress"
		SE.Type.REVIVE: key = "revive"
		SE.Type.CLING: key = "cling"
		SE.Type.GLIDE: key = "glide"
		SE.Type.STONE: key = "splash" if ev.variant == 1 else "stone_clack"
		SE.Type.BURROW: key = "burrow_surge" if ev.variant == 1 else "burrow"
		SE.Type.SCREECH: key = "screech"
		SE.Type.STOMP: key = "stomp"
		SE.Type.TONGUE: key = ["tongue_launch", "tongue_hit", "tongue_pull", "sting_win", "sting_lose"][clampi(ev.variant, 0, 2)]
		SE.Type.LAND: key = "land"
		SE.Type.SLIP: key = "slip"
		SE.Type.CHITTER: return VoiceDsp.to_stream(VoiceDsp.chitter(ev.mode, ev.id))     # the hunter hears a creature chittering, never the words
		SE.Type.DIG: key = ["dig_earth", "dig_sediment", "dig_rock", "dig_fail", "burst"][clampi(ev.variant, 0, 4)]
		SE.Type.AMBIENT:
			match ev.signature:
				SE.Signature.DRIP: key = "rumble" if ev.variant == 2 else "drip"
				SE.Signature.WATER: key = "lap" if ev.variant == 2 else "stream"
				SE.Signature.CRICKET: key = "cricket"
	return get_stream(key)

const REAL := "res://assets/audio/real/"
static var _prng := RandomNumberGenerator.new()    # variation between plays; never the game's random stream

## A real recording (CC0, see assets/audio/real/CREDITS.txt) or null when the file is missing.
static func real(file: String) -> AudioStream:
	# no static cache: Godot's own loader caches it, and a static reference keeps the resource alive at exit
	# ("resources still in use"), which the test scripts count as an error
	if ResourceLoader.exists(REAL + file):
		return load(REAL + file)
	return null

## Real creature recordings (CC0, rubberduck's creature packs) for the vocal events that have no tuned voice of their own:
## breathing, the hunter's roar and a hider's cry of distress. The hunter is pitched far down, a hider stays near natural.
## The chitter, the growl carrier, the screech and the stomp keep their designed sounds: those are tells the other side must always recognise.
const REAL_VOICES := {
	"breath": {"hunter": ["cr_breath.ogg"], "tribe": ["cr_breath_02.ogg"]},
	"roar": {"hunter": ["cr_roar_02.ogg", "cr_roar_04.ogg", "cr_roar_05.ogg"], "tribe": ["cr_roar_04.ogg"]},
	"distress": {"hunter": ["cr_grunt_01.ogg", "cr_grunt_03.ogg", "cr_grunt_06.ogg"], "tribe": ["cr_hurt_01.ogg", "cr_hurt_03.ogg"]},
}
static func _real_voice(pb: Dictionary, ev) -> bool:
	var kind := "breath" if ev.type == SE.Type.BREATH else ("roar" if ev.type == SE.Type.GROWL else "distress")
	var side := "hunter" if ev.faction == SE.Faction.PREDATOR else "tribe"
	var files: Array = REAL_VOICES[kind][side]
	var r: AudioStream = real(files[_prng.randi() % files.size()])
	if r == null:
		return false
	pb["real"] = r
	if kind == "breath":
		pb["pitch"] = _prng.randf_range(0.60, 0.70) if side == "hunter" else _prng.randf_range(0.95, 1.1)
		pb["length"] = minf(r.get_length(), 2.2)
	elif kind == "roar":
		pb["pitch"] = _prng.randf_range(0.62, 0.74) if side == "hunter" else _prng.randf_range(0.95, 1.05)
	else:
		pb["pitch"] = _prng.randf_range(0.7, 0.8) if side == "hunter" else _prng.randf_range(1.0, 1.12)
	return true

## How to play an event: {stream, pitch, from, length (0 = to the end)}. Footsteps and crickets use real recordings
## (pitched and picked at random so no two steps are identical); everything else is the synthesised stream.
static func playback_for(ev) -> Dictionary:
	if _prng.seed == 0:
		_prng.randomize()
	var pb := {"stream": stream_for(ev), "pitch": 1.0, "from": 0.0, "length": 0.0}
	var r: AudioStream = null
	if ev.type == SE.Type.STEP and ev.signature != SE.Signature.WATER:
		match ev.faction:
			SE.Faction.PREY:                                   # small light feet: dry leaves, pitched up
				r = real("leaves01.ogg" if _prng.randf() < 0.5 else "leaves02.ogg")
				pb["pitch"] = _prng.randf_range(1.5, 1.9)
			SE.Faction.PREDATOR:                               # heavy: packed mud, pitched far down
				r = real("mud02.ogg")
				pb["pitch"] = _prng.randf_range(0.5, 0.62)
			_:                                                 # the tribe: bare feet on stone and packed earth
				r = real("stone01.ogg" if _prng.randf() < 0.6 else "mud02.ogg")
				pb["pitch"] = _prng.randf_range(0.92, 1.1)
	elif (ev.type == SE.Type.CLING or ev.type == SE.Type.GLIDE) and ev.faction == SE.Faction.PREDATOR:
		pb["pitch"] = _prng.randf_range(0.5, 0.58) if ev.type == SE.Type.CLING else _prng.randf_range(0.62, 0.7)     # the hunter: much deeper
	elif ev.type == SE.Type.STONE and ev.variant != 1 and ev.size_class == SE.Size.M and ev.source_id == 0:
		r = real("cave_in.ogg")                            # a tunnel collapse: the real rockfall recording, not a single stone
		if r != null:
			pb["length"] = minf(r.get_length(), 3.2)
			pb["pitch"] = _prng.randf_range(0.9, 1.1)
	elif ev.type == SE.Type.DIG and ev.variant == 2 and _prng.randf() < 0.45:
		r = real("bfh1_rock_breaking_01.ogg" if _prng.randf() < 0.5 else "bfh1_rock_breaking_03.ogg")      # hard rock gives way: a real crack
		if r != null:
			pb["length"] = minf(r.get_length(), 1.2)
			pb["pitch"] = _prng.randf_range(0.8, 1.15)
	elif ev.type == SE.Type.BREATH and ev.faction != SE.Faction.PREY and _real_voice(pb, ev):
		r = pb["real"]
	elif ev.type == SE.Type.GROWL and ev.variant == 1 and _real_voice(pb, ev):
		r = pb["real"]
	elif ev.type == SE.Type.DISTRESS and ev.faction != SE.Faction.PREY and _real_voice(pb, ev):
		r = pb["real"]
	elif ev.type == SE.Type.GROWL or ev.type == SE.Type.SCREECH or ev.type == SE.Type.CALL:
		# creature voices: a little different every time (an animal never repeats itself exactly); the hunter's voice is lower
		pb["pitch"] = _prng.randf_range(0.93, 1.07) * (0.92 if ev.faction == SE.Faction.PREDATOR else 1.0)
	elif ev.type == SE.Type.STONE and ev.variant != 1:
		r = real(STONE_LANDS[_prng.randi() % STONE_LANDS.size()])
		pb["pitch"] = _prng.randf_range(0.9, 1.25)
	elif ev.type == SE.Type.AMBIENT and ev.signature == SE.Signature.DRIP and ev.variant == 2:
		r = real("creaky_door_hinge.wav")                  # old masonry settling: the hinge recording, slowed right down
		if r != null:
			pb["from"] = _prng.randf_range(0.0, maxf(r.get_length() - 2.0, 0.0))
			pb["length"] = _prng.randf_range(1.2, 2.0)
			pb["pitch"] = _prng.randf_range(0.45, 0.65)
	elif ev.type == SE.Type.AMBIENT and ev.signature == SE.Signature.CRICKET:
		r = real("crickets_1.mp3")
		if r != null:
			pb["from"] = _prng.randf_range(0.0, maxf(r.get_length() - 1.0, 0.0))
			pb["length"] = _prng.randf_range(0.5, 0.9)
			pb["pitch"] = _prng.randf_range(0.95, 1.05)
	if r != null:
		pb["stream"] = r
	return pb

const ALL_KEYS := ["tribe_step", "prey_step", "predator_step", "drag", "breath", "prey_breath", "predator_breath", "prey_feed",
	"prey_scrabble", "prey_chirp", "click", "call", "here", "danger", "distress", "revive", "whoosh", "whoosh_short",
	"dig_earth", "dig_sediment", "dig_rock", "dig_fail", "cling", "glide", "predator_sniff", "predator_plant",
	"predator_growl", "drip", "cricket", "wade", "splash", "lap", "stream", "rumble", "stone_clack", "burrow", "burrow_surge", "screech", "stomp", "land", "slip", "decoy", "burst", "roar", "capture", "heartbeat", "hush_in", "hush_out", "listen_hum", "nest_warn", "hit_flesh", "strike_connect", "caught_boom", "tongue_launch", "tongue_hit", "tongue_pull"]
const REAL_FILES := ["stone01.ogg", "mud02.ogg", "leaves01.ogg", "leaves02.ogg", "gravel.ogg", "crickets_1.mp3",
	"bfh1_rock_falling_04.ogg", "bfh1_rock_falling_05.ogg", "bfh1_rock_falling_06.ogg", "bfh1_rock_falling_07.ogg",
	"bfh1_rock_falling_08.ogg", "bfh1_rock_hit_01.ogg", "bfh1_rock_breaking_01.ogg", "bfh1_rock_breaking_03.ogg",
	"cave_in.ogg", "creaky_door_hinge.wav", "cr_breath.ogg", "cr_breath_02.ogg", "cr_roar_02.ogg", "cr_roar_04.ogg", "cr_roar_05.ogg",
	"cr_hurt_01.ogg", "cr_hurt_03.ogg", "cr_cute_03.ogg", "cr_cute_07.ogg", "cr_grunt_01.ogg", "cr_grunt_03.ogg", "cr_grunt_06.ogg"]
## Small stones landing: real rock recordings, picked and pitched at random (a thrown stone's clack).
const STONE_LANDS := ["bfh1_rock_falling_04.ogg", "bfh1_rock_falling_05.ogg", "bfh1_rock_falling_06.ogg", "bfh1_rock_falling_07.ogg",
	"bfh1_rock_falling_08.ogg", "bfh1_rock_hit_01.ogg"]

## Builds every synthesised sound and loads every recording up front. Building one in GDScript takes tens of
## milliseconds, which used to land in the middle of a frame the first time that sound played (a hitch while moving).
## Returns the time it took, in ms.
static func warm() -> float:
	var t0 := Time.get_ticks_usec()
	for k in ALL_KEYS:
		get_stream(k)
	for f in REAL_FILES:
		real(f)
	return (Time.get_ticks_usec() - t0) / 1000.0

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
	return _rng.randf() * 2.0 - 1.0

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

# ---- small DSP kit -----------------------------------------------------------------------------

static func _arr(duration: float, fn: Callable) -> PackedFloat32Array:
	var n := int(RATE * duration)
	var a := PackedFloat32Array()
	a.resize(n)
	for i in n:
		a[i] = fn.call(float(i) / RATE)
	return a

static func _lp(a: PackedFloat32Array, hz: float) -> PackedFloat32Array:
	var k := 1.0 - exp(-TAU * hz / RATE)
	var y := 0.0
	for i in a.size():
		y += k * (a[i] - y)
		a[i] = y
	return a

static func _hp(a: PackedFloat32Array, hz: float) -> PackedFloat32Array:
	var k := 1.0 - exp(-TAU * hz / RATE)
	var y := 0.0
	for i in a.size():
		y += k * (a[i] - y)
		a[i] = a[i] - y
	return a

static func _bp(a: PackedFloat32Array, lo: float, hi: float) -> PackedFloat32Array:
	return _lp(_hp(a, lo), hi)

static func _mul(a: PackedFloat32Array, fn: Callable) -> PackedFloat32Array:
	for i in a.size():
		a[i] *= fn.call(float(i) / RATE)
	return a

## Adds `b` (scaled by g) into `a` starting at time t0 (grows `a` when needed).
static func _add(a: PackedFloat32Array, b: PackedFloat32Array, g: float = 1.0, t0: float = 0.0) -> PackedFloat32Array:
	var o := int(t0 * RATE)
	if a.size() < o + b.size():
		a.resize(o + b.size())
	for i in b.size():
		a[o + i] += b[i] * g
	return a

## Noise through a band, shaped by a decay: the basis of steps, scrapes and impacts.
static func _burst(duration: float, lo: float, hi: float, decay: float, attack: float = 0.002) -> PackedFloat32Array:
	var a := _arr(duration, func(t): return _noise())
	a = _bp(a, lo, hi)
	return _mul(a, func(t): return minf(t / attack, 1.0) * exp(-t * decay))

## A soft low thump (a body weight landing): a falling sine, no pitch to speak of.
static func _thump(duration: float, f0: float, f1: float, decay: float) -> PackedFloat32Array:
	var ph := [0.0]
	var a := _arr(duration, func(t):
		var f: float = lerpf(f0, f1, minf(t / 0.04, 1.0))
		ph[0] += TAU * f / RATE
		return (sin(ph[0]) + 0.55 * sin(ph[0] * 2.0) + 0.3 * sin(ph[0] * 3.0)) * 0.6 * exp(-t * decay) * minf(t / 0.003, 1.0))   # harmonics, so a deep thump is audible on small speakers too
	return a

## Peak-normalise to `peak`, fade the edges (no clicks), 16-bit.
static func _out(a: PackedFloat32Array, peak: float, lp_hz: float = 7500.0) -> AudioStreamWAV:
	a = _lp(a, lp_hz)
	var m := 0.0001
	for v in a:
		m = maxf(m, absf(v))
	var n := a.size()
	var fade := int(0.006 * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var g := peak / m
		if i < fade:
			g *= float(i) / fade
		elif i > n - fade:
			g *= float(n - i) / fade
		data.encode_s16(i * 2, int(clampf(a[i] * g, -1.0, 1.0) * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s

## A voiced sound (a hoot, a growl): a few harmonics of a gliding fundamental, with vibrato and a breathy edge.
static func _voice(duration: float, f0: float, f1: float, vib_hz: float, vib_depth: float, harm: Array, breath: float) -> PackedFloat32Array:
	var ph := [0.0]
	var a := _arr(duration, func(t):
		var f: float = lerpf(f0, f1, t / duration) * (1.0 + vib_depth * sin(TAU * vib_hz * t))
		ph[0] += TAU * f / RATE
		var v := 0.0
		for h in harm.size():
			v += float(harm[h]) * sin(ph[0] * float(h + 1))
		return v + breath * _noise())
	return a

static func _build(key: String) -> AudioStreamWAV:
	_rng.seed = hash(key)
	match key:
		"burrow":   # rock grinding on rock: low rumble with a slow heave and gravel crunches
			var a := _burst(0.9, 40.0, 320.0, 1.6, 0.05)
			_mul(a, func(t): return 0.6 + 0.4 * sin(TAU * 3.2 * t))
			for k in 7:
				_add(a, _burst(0.07, 200.0, 1400.0, 45.0, 0.002), 0.5, 0.08 + k * 0.11)
			_add(a, _thump(0.5, 70.0, 38.0, 7.0), 0.5)
			return _out(a, 0.7, 1500.0)
		"burrow_surge":   # a heavy crack and a long grinding roar
			var a := _thump(0.6, 95.0, 32.0, 6.0)
			_add(a, _burst(0.15, 300.0, 3000.0, 30.0, 0.001), 0.9)
			_add(a, _burst(0.9, 50.0, 500.0, 2.5, 0.05), 0.7)
			return _out(a, 0.9, 2200.0)
		"stone_clack":   # a pebble on rock: a hard tick, a short ring, and a quieter second tick
			var a := _burst(0.05, 1800.0, 7000.0, 150.0, 0.0005)
			_add(a, _arr(0.18, func(t): return sin(TAU * 2300.0 * t) * exp(-t * 38.0) * 0.35), 1.0, 0.0)
			_add(a, _burst(0.04, 1500.0, 6000.0, 170.0, 0.0005), 0.45, 0.09)
			return _out(a, 0.6, 8000.0)
		# --- footsteps: soft pads, light patter, heavy thud ---
		"tribe_step":
			var a := _burst(0.12, 150.0, 900.0, 55.0)
			_add(a, _thump(0.1, 120.0, 70.0, 40.0), 0.9)
			_add(a, _burst(0.1, 150.0, 800.0, 60.0), 0.7, 0.1)
			_add(a, _thump(0.1, 110.0, 65.0, 45.0), 0.6, 0.1)
			return _out(a, 0.45, 2200.0)
		"prey_step":
			var a := _burst(0.03, 1200.0, 3500.0, 160.0)
			_add(a, _burst(0.03, 1000.0, 3200.0, 170.0), 0.8, 0.035)
			_add(a, _burst(0.03, 1300.0, 3600.0, 170.0), 0.7, 0.07)
			return _out(a, 0.3, 4500.0)
		"predator_step":
			var a := _thump(0.4, 75.0, 38.0, 9.0)
			_add(a, _burst(0.25, 80.0, 500.0, 14.0), 0.7)
			_add(a, _burst(0.08, 600.0, 2200.0, 55.0), 0.25)   # grit
			return _out(a, 0.8, 1800.0)
		"drag":
			var a := _burst(0.3, 120.0, 1400.0, 3.0, 0.06)
			_mul(a, func(t): return sin(PI * t / 0.3) * (0.75 + 0.25 * sin(TAU * 13.0 * t)))
			return _out(a, 0.35, 2500.0)
		"breath":
			var a := _bp(_arr(0.4, func(t): return _noise()), 250.0, 1400.0)
			_mul(a, func(t): return pow(sin(PI * t / 0.4), 2.0))
			return _out(a, 0.2, 1800.0)
		"prey_breath":
			var a := _bp(_arr(0.25, func(t): return _noise()), 1500.0, 4000.0)
			_mul(a, func(t): return pow(sin(PI * t / 0.25), 2.0))
			return _out(a, 0.12, 4500.0)
		"predator_breath":
			var a := _lp(_arr(0.7, func(t): return _noise()), 260.0)
			_mul(a, func(t): return pow(sin(PI * t / 0.7), 1.5))
			_add(a, _voice(0.7, 62.0, 55.0, 3.0, 0.02, [1.0, 0.4], 0.0), 0.35)
			return _out(a, 0.5, 700.0)
		"prey_feed":
			var a := PackedFloat32Array()
			for k in 4:
				_add(a, _burst(0.04, 500.0, 2400.0, 90.0), 0.8 - 0.1 * k, 0.0 + 0.055 * k + _rng.randf() * 0.01)
			return _out(a, 0.3, 3000.0)
		"prey_scrabble":
			var a := PackedFloat32Array()
			for k in 7:
				_add(a, _burst(0.02, 1800.0, 4500.0, 220.0), 0.7 + 0.3 * _rng.randf(), 0.026 * k)
			return _out(a, 0.28, 5000.0)
		"prey_chirp":
			var a := _voice(0.16, 1500.0, 2400.0, 28.0, 0.04, [1.0, 0.25], 0.03)
			_mul(a, func(t): return pow(sin(PI * t / 0.16), 1.5))
			return _out(a, 0.3, 4000.0)
		# --- the player's own senses ---
		"click":
			# a tongue click in a cave: a dry knock, then a soft diffuse echo that darkens as it dies away
			var a := _thump(0.05, 700.0, 260.0, 90.0)
			_add(a, _burst(0.03, 800.0, 3000.0, 150.0), 0.5)
			var tail := _burst(0.7, 250.0, 1500.0, 7.0, 0.05)
			_add(a, tail, 0.22, 0.2)
			return _out(a, 0.4, 3500.0)
		"call":
			# the long pulse: a low breathy hoot that swells and fades into the cave
			var a := _voice(1.3, 200.0, 150.0, 5.0, 0.012, [1.0, 0.45, 0.2], 0.06)
			_mul(a, func(t): return minf(t / 0.25, 1.0) * exp(-maxf(t - 0.25, 0.0) * 2.6))
			var tail := _burst(0.9, 150.0, 1000.0, 4.0, 0.1)
			_add(a, tail, 0.18, 0.35)
			return _out(a, 0.45, 2500.0)
		"here":
			var a := _voice(0.14, 310.0, 330.0, 5.0, 0.01, [1.0, 0.4, 0.15], 0.04)
			_mul(a, func(t): return pow(sin(PI * t / 0.14), 1.5))
			_add(a, _mul(_voice(0.16, 380.0, 360.0, 5.0, 0.01, [1.0, 0.4, 0.15], 0.04), func(t): return pow(sin(PI * t / 0.16), 1.5)), 0.9, 0.15)
			return _out(a, 0.4, 2500.0)
		"danger":
			var a := PackedFloat32Array()
			for k in 3:
				var v := _voice(0.07, 420.0, 330.0, 0.0, 0.0, [1.0, 0.7, 0.5, 0.3], 0.25)
				_mul(v, func(t): return minf(t / 0.008, 1.0) * exp(-t * 26.0))
				_add(a, v, 1.0, 0.1 * k)
			return _out(a, 0.5, 3000.0)
		"distress":      # a long wavering cry that sags: unmistakable next to the short chirps and the single 'revive' note
			var a := _voice(0.65, 420.0, 280.0, 6.0, 0.13, [1.0, 0.5, 0.3, 0.1], 0.05)
			_mul(a, func(t): return pow(sin(PI * t / 0.65), 1.1))
			return _out(a, 0.38, 2500.0)
		"revive":
			var a := _voice(0.3, 330.0, 360.0, 4.0, 0.01, [1.0, 0.3], 0.02)
			_mul(a, func(t): return pow(sin(PI * t / 0.3), 1.5))
			_add(a, _mul(_voice(0.3, 440.0, 450.0, 4.0, 0.01, [1.0, 0.3], 0.02), func(t): return pow(sin(PI * t / 0.3), 1.5)), 0.7, 0.12)
			return _out(a, 0.3, 2200.0)
		"whoosh":
			var a := _bp(_arr(0.35, func(t): return _noise()), 300.0, 2200.0)
			_mul(a, func(t): return pow(sin(PI * t / 0.35), 1.3))
			return _out(a, 0.35, 3000.0)
		"whoosh_short":
			var a := _bp(_arr(0.16, func(t): return _noise()), 400.0, 2500.0)
			_mul(a, func(t): return pow(sin(PI * t / 0.16), 1.3))
			return _out(a, 0.28, 3000.0)
		# --- digging: earth = muffled low scrape, sediment = loose grains, soft rock = cracks, failed strike = dull hard knock ---
		"dig_earth":
			var a := _burst(0.35, 60.0, 520.0, 3.0, 0.05)
			_mul(a, func(t): return 0.65 + 0.35 * sin(TAU * 9.0 * t))
			_add(a, _thump(0.2, 90.0, 60.0, 18.0), 0.5)
			return _out(a, 0.45, 900.0)
		"dig_sediment":
			var a := PackedFloat32Array()
			for k in 14:
				_add(a, _burst(0.02, 900.0, 3800.0, 190.0), 0.4 + 0.6 * _rng.randf(), _rng.randf() * 0.3)
			return _out(a, 0.4, 4500.0)
		"dig_rock":
			var a := _burst(0.12, 500.0, 3500.0, 40.0)
			_add(a, _thump(0.08, 260.0, 140.0, 45.0), 0.5)
			_add(a, _burst(0.1, 700.0, 4000.0, 55.0), 0.7, 0.1)
			_add(a, _burst(0.06, 900.0, 4500.0, 80.0), 0.45, 0.19)
			return _out(a, 0.6, 5000.0)
		"dig_fail":
			var a := _burst(0.3, 2000.0, 4600.0, 16.0)
			_add(a, _thump(0.12, 260.0, 140.0, 40.0), 0.25)
			_add(a, _voice(0.22, 1900.0, 1800.0, 0.0, 0.0, [1.0, 0.3], 0.0), 0.12)   # a short hard tick with a faint ring
			return _out(a, 0.6, 6000.0)
		# --- clinging and gliding ---
		"cling":
			var a := _burst(0.12, 700.0, 4000.0, 26.0, 0.004)
			_mul(a, func(t): return 0.6 + 0.4 * sin(TAU * 90.0 * t))
			var b := _burst(0.1, 700.0, 4000.0, 30.0, 0.004)
			_add(a, b, 0.8, 0.15)
			return _out(a, 0.35, 4500.0)
		"glide":
			var a := _bp(_arr(0.5, func(t): return _noise()), 200.0, 1800.0)
			_mul(a, func(t): return pow(sin(PI * t / 0.5), 1.4) * (0.7 + 0.3 * sin(TAU * 6.0 * t)))
			return _out(a, 0.2, 2200.0)
		# --- the predator ---
		"predator_sniff":
			var a := PackedFloat32Array()
			for k in 2:
				var b := _bp(_arr(0.12, func(t): return _noise()), 500.0, 2800.0)
				_mul(b, func(t): return pow(sin(PI * t / 0.12), 1.5))
				_add(a, b, 1.0, 0.2 * k)
			return _out(a, 0.3, 3200.0)
		"predator_plant":
			var a := _thump(0.3, 70.0, 36.0, 10.0)
			_add(a, _burst(0.1, 100.0, 900.0, 28.0), 0.4)
			return _out(a, 0.8, 1500.0)
		"predator_growl":
			var a := _voice(0.8, 78.0, 66.0, 24.0, 0.05, [1.0, 0.8, 0.5, 0.35, 0.2], 0.18)
			_mul(a, func(t): return pow(sin(PI * t / 0.8), 1.2) * (0.75 + 0.25 * sin(TAU * 26.0 * t)))
			return _out(a, 0.6, 1600.0)
		"screech":
			# a piercing shriek: a very high, shaky tone that sweeps up, with a hiss on top
			var a := _voice(1.1, 2500.0, 3700.0, 38.0, 0.06, [1.0, 0.6, 0.35, 0.2], 0.12)
			_mul(a, func(t): return minf(t / 0.03, 1.0) * pow(sin(PI * minf(t / 1.1, 1.0)), 0.6))
			return _out(a, 0.9, 7800.0)
		"stomp":
			# a blow into the ground: a deep thud, a crack of stone, and a long low rumble underneath
			var a := _thump(0.6, 62.0, 26.0, 6.0)
			_add(a, _burst(0.15, 200.0, 2400.0, 26.0, 0.001), 0.7)
			_add(a, _lp(_arr(0.8, func(t): return _noise() * exp(-t * 4.0)), 120.0), 0.9, 0.04)
			return _out(a, 0.95, 1200.0)
		"land":
			# a heavy landing: a dull thud and a short scrape of claws on stone
			var a := _thump(0.35, 95.0, 42.0, 11.0)
			_add(a, _burst(0.25, 300.0, 2600.0, 14.0, 0.004), 0.55, 0.02)
			return _out(a, 0.85, 2400.0)
		"slip":
			# losing grip: claws skittering down stone, three scrabbles that speed up and a last scrape
			var a := _burst(0.5, 700.0, 4200.0, 12.0, 0.003)
			_add(a, _burst(0.07, 1500.0, 6500.0, 60.0, 0.001), 0.8, 0.0)
			_add(a, _burst(0.06, 1500.0, 6500.0, 60.0, 0.001), 0.7, 0.1)
			_add(a, _burst(0.05, 1500.0, 6500.0, 60.0, 0.001), 0.6, 0.17)
			_add(a, _burst(0.22, 400.0, 2400.0, 9.0, 0.01), 0.55, 0.22)
			return _out(a, 0.6, 5000.0)
		"heartbeat":
			# lub-dub: two soft low thumps
			var a := _thump(0.16, 70.0, 46.0, 22.0)
			_add(a, _thump(0.14, 62.0, 40.0, 24.0), 0.7, 0.2)
			return _out(a, 0.8, 400.0)
		"hush_in":
			# holding your breath: soft air sweeping down and away
			var a := _bp(_arr(0.7, func(t): return _noise()), 900.0, 2600.0)
			_mul(a, func(t): return pow(sin(PI * t / 0.7), 1.5) * (1.0 - 0.6 * t / 0.7))
			return _out(a, 0.3, 3000.0)
		"hush_out":
			# letting it go: a short exhale
			var a := _bp(_arr(0.5, func(t): return _noise()), 500.0, 2000.0)
			_mul(a, func(t): return pow(sin(PI * t / 0.5), 1.2))
			return _out(a, 0.35, 2400.0)
		"listen_hum":
			# the ground carrying sound: a deep hum that swells and pulses slowly
			var a := _arr(2.4, func(t): return (sin(TAU * 52.0 * t) * 0.8 + sin(TAU * 104.0 * t) * 0.25) * pow(sin(PI * t / 2.4), 1.4) * (0.7 + 0.3 * sin(TAU * 4.0 * t)))
			return _out(a, 0.7, 500.0)
		"nest_warn":
			# an alarm tick: two falling low tones
			var a := _arr(0.5, func(t): return (_tone(t, 0.0, 440.0, 9.0) + _tone(t, 0.2, 330.0, 9.0)) * 0.6)
			return _out(a, 0.5, 1800.0)
		"hit_flesh":
			# you are hit: a tearing slash, a dull blow, and a short pained yelp
			var a := _burst(0.14, 1400.0, 6500.0, 30.0, 0.001)
			_add(a, _thump(0.3, 120.0, 48.0, 12.0), 0.95, 0.02)
			var yelp := _voice(0.28, 760.0, 380.0, 18.0, 0.05, [1.0, 0.5, 0.25], 0.15)
			_mul(yelp, func(t): return minf(t / 0.01, 1.0) * exp(-t * 7.0))
			_add(a, yelp, 0.55, 0.05)
			return _out(a, 0.95, 6500.0)
		"strike_connect":
			# your claws land: a crunch of impact and a heavy thump
			var a := _burst(0.12, 250.0, 3200.0, 24.0, 0.001)
			_add(a, _thump(0.28, 150.0, 62.0, 13.0), 1.0)
			_add(a, _burst(0.05, 2500.0, 7000.0, 90.0, 0.001), 0.5, 0.0)
			return _out(a, 0.95, 5500.0)
		"caught_boom":
			# a catch: a deep boom that rings out and sinks away
			var ph := [0.0]
			var a := _thump(1.0, 58.0, 24.0, 4.5)
			_add(a, _arr(1.2, func(t):
				ph[0] += TAU * lerpf(300.0, 70.0, minf(t / 1.2, 1.0)) / RATE
				return sin(ph[0]) * exp(-t * 2.6) * minf(t / 0.01, 1.0)), 0.5, 0.03)
			_add(a, _burst(0.15, 200.0, 2400.0, 20.0, 0.001), 0.6, 0.0)
			return _out(a, 0.95, 2600.0)
		"sting_win":
			# a short rising figure on a minor chord, warm, then it rings out: the round is yours
			var a := PackedFloat32Array()
			a.resize(int(RATE * 2.4))
			var notes := [196.0, 233.1, 293.7, 392.0]
			for i in notes.size():
				_add(a, _arr(2.0, func(t): return (sin(TAU * notes[i] * t) + 0.35 * sin(TAU * notes[i] * 2.0 * t)) * exp(-t * 1.9) * minf(t / 0.02, 1.0)), 0.5, i * 0.16)
			return _out(a, 0.5, 4200.0)
		"sting_lose":
			# two low falling tones that hang: the round is lost
			var a := PackedFloat32Array()
			a.resize(int(RATE * 2.8))
			var ph := [0.0]
			_add(a, _arr(2.4, func(t):
				ph[0] += TAU * lerpf(220.0, 138.0, minf(t / 1.8, 1.0)) / RATE
				return (sin(ph[0]) + 0.4 * sin(ph[0] * 1.5)) * exp(-t * 1.5) * minf(t / 0.03, 1.0)), 0.55, 0.0)
			_add(a, _thump(0.6, 70.0, 38.0, 5.0), 0.5, 0.0)
			return _out(a, 0.5, 2600.0)
		"capture":
			# being caught: a heavy blow and a falling tone that hangs for a moment
			var ph := [0.0]
			var a := _thump(0.5, 80.0, 30.0, 6.0)
			_add(a, _arr(0.9, func(t):
				ph[0] += TAU * lerpf(420.0, 90.0, minf(t / 0.9, 1.0)) / RATE
				return sin(ph[0]) * exp(-t * 3.0) * minf(t / 0.01, 1.0)), 0.5, 0.05)
			return _out(a, 0.85, 2200.0)
		"tongue_launch":
			# fired: a sharp wet crack with a falling snap, like a whip
			var ph := [0.0]
			var a := _burst(0.14, 1400.0, 6000.0, 34.0, 0.001)
			_add(a, _arr(0.12, func(t):
				ph[0] += TAU * lerpf(3400.0, 900.0, minf(t / 0.1, 1.0)) / RATE
				return sin(ph[0]) * exp(-t * 28.0) * minf(t / 0.002, 1.0)), 0.6, 0.0)
			return _out(a, 0.85, 7000.0)
		"tongue_hit":
			# stuck: a heavy wet slap and a short squelch
			var a := _thump(0.3, 160.0, 55.0, 11.0)
			_add(a, _burst(0.14, 300.0, 2600.0, 26.0, 0.001), 0.7, 0.0)
			return _out(a, 0.9, 3000.0)
		"tongue_pull":
			# reeling in: a stretched rubbery creak that rises under strain
			var ph := [0.0]
			var a := _burst(1.0, 220.0, 1700.0, 1.2, 0.03)
			_mul(a, func(t): return 0.45 + 0.55 * absf(sin(TAU * 8.0 * t)))
			_add(a, _arr(1.0, func(t):
				ph[0] += TAU * lerpf(170.0, 430.0, minf(t / 1.0, 1.0)) / RATE
				return sin(ph[0]) * minf(t / 0.05, 1.0) * (1.0 - t * 0.5)), 0.35, 0.0)
			return _out(a, 0.7, 2400.0)
		"decoy":
			# a hollow, flat imitation of a call: no vibrato, no breath, a little too even
			var a := _voice(0.4, 520.0, 500.0, 0.0, 0.0, [1.0, 0.12], 0.0)
			_mul(a, func(t): return minf(t / 0.02, 1.0) * exp(-t * 3.2))
			return _out(a, 0.5, 2200.0)
		"burst":
			# the emergency burrow: a long tearing grind with a heavy pulse underneath
			var a := _burst(1.0, 90.0, 2000.0, 2.2, 0.01)
			_mul(a, func(t): return 0.55 + 0.45 * sin(TAU * 13.0 * t))
			_add(a, _thump(0.5, 70.0, 34.0, 5.0), 0.6)
			return _out(a, 0.9, 2800.0)
		"roar":
			# the hunter's roar: a long, rough, very low voice
			var a := _voice(1.3, 96.0, 52.0, 16.0, 0.09, [1.0, 0.85, 0.65, 0.45, 0.3], 0.3)
			_mul(a, func(t): return pow(sin(PI * minf(t / 1.3, 1.0)), 0.8) * (0.7 + 0.3 * sin(TAU * 31.0 * t)))
			return _out(a, 0.9, 1800.0)
		# --- the world ---
		"drip":
			# a water drop: a quick rising bloop, then a faint wet echo
			var ph := [0.0]
			var a := _arr(0.35, func(t):
				var f: float = 650.0 + 1500.0 * minf(t / 0.05, 1.0) if t < 0.05 else 2150.0
				ph[0] += TAU * f / RATE
				return sin(ph[0]) * exp(-t * 45.0) * minf(t / 0.002, 1.0))
			_add(a, _burst(0.2, 400.0, 1600.0, 16.0, 0.02), 0.04, 0.12)      # a faint wet echo, short, so a drip stays a drop and never reads as wind
			return _out(a, 0.35, 3500.0)
		"cricket":
			# a cricket's song: three soft pulses of a ~4.4 kHz buzz, each shaped like a tiny tent
			var a := PackedFloat32Array()
			for k in 3:
				var ph2 := [0.0]
				var p := _arr(0.07, func(t):
					ph2[0] += TAU * (4400.0 + 60.0 * sin(TAU * 31.0 * t)) / RATE
					return (sin(ph2[0]) + 0.25 * sin(ph2[0] * 2.0) + 0.08 * _noise()) * pow(sin(PI * t / 0.07), 1.6))
				_add(a, p, 1.0, 0.09 * k)
			return _out(a, 0.28, 6500.0)
		# Water (M9.3): wading is a sloshing of bubbly low noise, a splash is a bigger burst with a body thump, a lap is a soft slap.
		"wade":
			var a := _burst(0.25, 180.0, 1800.0, 10.0, 0.01)
			_mul(a, func(t): return 0.6 + 0.4 * sin(TAU * 17.0 * t))
			var ph := [0.0]
			var bub := _arr(0.09, func(t):
				ph[0] += TAU * (320.0 + 1800.0 * t) / RATE
				return sin(ph[0]) * exp(-t * 38.0))
			_add(a, bub, 0.25, 0.06)
			return _out(a, 0.4, 2600.0)
		"splash":
			var a := _burst(0.5, 250.0, 4200.0, 7.0, 0.004)
			_add(a, _thump(0.2, 140.0, 70.0, 22.0), 0.6)
			_add(a, _burst(0.3, 200.0, 1500.0, 9.0, 0.03), 0.5, 0.12)
			return _out(a, 0.7, 4500.0)
		"lap":
			var a := _burst(0.5, 120.0, 900.0, 5.0, 0.06)
			_mul(a, func(t): return pow(sin(PI * minf(t / 0.5, 1.0)), 1.5))
			var ph2 := [0.0]
			_add(a, _arr(0.07, func(t):
				ph2[0] += TAU * (450.0 + 1500.0 * t) / RATE
				return sin(ph2[0]) * exp(-t * 45.0)), 0.18, 0.2)
			return _out(a, 0.22, 1800.0)
		"stream":
			var a := _bp(_arr(1.0, func(t): return _noise()), 300.0, 2500.0)
			_mul(a, func(t): return 0.7 + 0.3 * sin(TAU * 3.0 * t) * sin(TAU * 1.3 * t))
			return _out(a, 0.2, 3000.0)
		"rumble":
			var a := _lp(_arr(0.4, func(t): return _noise()), 110.0)
			_add(a, _voice(0.4, 40.0, 36.0, 0.0, 0.0, [1.0], 0.0), 0.8)
			_mul(a, func(t): return sin(PI * t / 0.4))
			return _out(a, 0.7, 300.0)
		_:
			return get_stream("drip")
