extends Node
## Solo headless test (M6, source distinction): measures how different the sounds of different SOURCES are, so that
## teammate, prey, predator, burrower, stone and water can be told apart by ear. The HUD stays white on purpose (colour
## would label creatures; identifying a signature is the player's skill), so the difference has to be in the sound itself.
## Features of every synthesised sound: duration, how its energy is spread over low, mid and high bands, and how many
## separate hits it has. Real recordings (footsteps, crickets) cannot be decoded here; their pitch ranges are checked
## through SoundBank.playback_for instead. The listed pairs are the ones most easily confused; each must stay apart.
## Run: godot --headless --path . res://tests/sound_distinct_test.tscn
const SoundBank = preload("res://scripts/sound_bank.gd")
const SE = preload("res://scripts/sensory_event.gd")
var failed := 0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("SOUNDDISTINCT %s: %s" % ["ok  " if cond else "FAIL", what])

## [duration s, low share, mid share, high share, hits]
func features(key: String) -> Array:
	var s: AudioStreamWAV = SoundBank.get_stream(key)
	var n := s.data.size() / 2
	var x := PackedFloat32Array()
	x.resize(n)
	for i in n:
		x[i] = s.data.decode_s16(i * 2) / 32768.0
	var e_all := 0.0
	for v in x:
		e_all += v * v
	var lp1 := _lp_energy(x, 180.0)
	var lp2 := _lp_energy(x, 900.0)
	var low := lp1 / maxf(e_all, 1e-9)
	var mid := maxf(lp2 - lp1, 0.0) / maxf(e_all, 1e-9)
	var high := maxf(1.0 - low - mid, 0.0)
	# hits: rising crossings of a smoothed envelope after it dropped low
	var env := 0.0
	var peak := 0.0
	var env_arr := PackedFloat32Array()
	env_arr.resize(n)
	var k := 1.0 - exp(-1.0 / (0.004 * float(SoundBank.RATE)))
	for i in n:
		env += k * (absf(x[i]) - env)
		env_arr[i] = env
		peak = maxf(peak, env)
	var hits := 0
	var armed := true
	for i in n:
		if armed and env_arr[i] > 0.35 * peak:
			hits += 1
			armed = false
		elif not armed and env_arr[i] < 0.12 * peak:
			armed = true
	return [float(n) / SoundBank.RATE, low, mid, high, float(hits)]

func _lp_energy(x: PackedFloat32Array, hz: float) -> float:
	var k := 1.0 - exp(-TAU * hz / SoundBank.RATE)
	var y := 0.0
	var e := 0.0
	for v in x:
		y += k * (v - y)
		e += y * y
	return e

func dist(a: Array, b: Array) -> float:
	var d := 0.0
	d += pow((log(a[0]) - log(b[0])) * 0.6, 2.0)           # duration, on a log scale
	d += pow(float(a[1]) - float(b[1]), 2.0)
	d += pow(float(a[2]) - float(b[2]), 2.0)
	d += pow(float(a[3]) - float(b[3]), 2.0)
	d += pow((minf(a[4], 6.0) - minf(b[4], 6.0)) * 0.12, 2.0)  # number of hits (capped)
	return sqrt(d)

func _ready() -> void:
	var keys := SoundBank.ALL_KEYS.duplicate()
	var f := {}
	for k in keys:
		f[k] = features(k)
	for k in keys:
		var best := ""
		var bd := 99.0
		for o in keys:
			if o == k:
				continue
			var d := dist(f[k], f[o])
			if d < bd:
				bd = d
				best = o
		print("SOUNDDISTINCT table: %-16s dur %.2f low %.2f mid %.2f high %.2f hits %d   nearest %s (%.2f)" % [k, f[k][0], f[k][1], f[k][2], f[k][3], int(f[k][4]), best, bd])
	# pairs of different sources that must not sound alike
	var pairs := [
		["predator_step", "burrow"], ["burrow", "dig_rock"], ["burrow_surge", "predator_growl"], ["stone_clack", "prey_step"],
		["stone_clack", "dig_fail"], ["wade", "splash"], ["drip", "stone_clack"], ["cling", "tribe_step"], ["predator_step", "tribe_step"],
		["prey_step", "tribe_step"], ["predator_step", "prey_step"], ["burrow", "drag"], ["burrow_surge", "predator_step"],
		["distress", "prey_chirp"], ["danger", "predator_growl"], ["stone_clack", "click"],
		# the lead's three problem pairs (report 11 review)
		["drip", "distress"], ["cricket", "danger"], ["predator_step", "dig_earth"], ["drip", "glide"], ["distress", "revive"],
	]
	var min_d := 0.12      # synthesised keys only; the real recordings (footsteps, crickets) are separated by pitch below
	for p in pairs:
		var d := dist(f[p[0]], f[p[1]])
		ok(d >= min_d, "%s and %s sound different (distance %.2f, at least %.2f)" % [p[0], p[1], d, min_d])
	# pitch families of the recorded footsteps: tribe, prey and predator do not overlap and are well apart
	var ranges := {SE.Faction.TRIBE: [9.0, 0.0], SE.Faction.PREY: [9.0, 0.0], SE.Faction.PREDATOR: [9.0, 0.0]}
	for fac in ranges:
		var ev = SE.new()
		ev.type = SE.Type.STEP
		ev.faction = fac
		for i in 300:
			var pb := SoundBank.playback_for(ev)
			ranges[fac][0] = minf(ranges[fac][0], float(pb["pitch"]))
			ranges[fac][1] = maxf(ranges[fac][1], float(pb["pitch"]))
	var tr: Array = ranges[SE.Faction.TRIBE]
	var pr: Array = ranges[SE.Faction.PREY]
	var pd: Array = ranges[SE.Faction.PREDATOR]
	print("SOUNDDISTINCT footstep pitch: predator %.2f-%.2f, tribe %.2f-%.2f, prey %.2f-%.2f" % [pd[0], pd[1], tr[0], tr[1], pr[0], pr[1]])
	ok(pd[1] < tr[0] / 1.4 and tr[1] < pr[0] / 1.3, "footstep pitch: predator, tribe and prey are separate bands (gaps of at least 1.4x and 1.3x)")
	print("SOUNDDISTINCT DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
