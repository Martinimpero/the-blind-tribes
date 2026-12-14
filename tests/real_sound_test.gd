extends Node
## Headless test (M9.4): real recordings are present and used where designed (footsteps, crickets), the rest stay synthesised.
const SE = preload("res://scripts/sensory_event.gd")
const SoundBank = preload("res://scripts/sound_bank.gd")
var failed := 0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("REALSOUND %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	for f in ["stone01.ogg", "gravel.ogg", "mud02.ogg", "leaves01.ogg", "leaves02.ogg", "dark_cavern_ambient_001.ogg", "dungeon_ambient_1.ogg", "crickets_1.mp3", "cave_in.ogg", "creaky_door_hinge.wav", "bfh1_rock_falling_04.ogg", "bfh1_rock_hit_01.ogg", "bfh1_rock_breaking_01.ogg"]:
		ok(SoundBank.real(f) != null and SoundBank.real(f).get_length() > 0.1, "%s loads and has a length" % f)
	var step := SE.new()
	step.type = SE.Type.STEP
	for fac in [SE.Faction.TRIBE, SE.Faction.PREY, SE.Faction.PREDATOR]:
		step.faction = fac
		var pb: Dictionary = SoundBank.playback_for(step)
		ok(pb["stream"] != SoundBank.stream_for(step) and float(pb["stream"].get_length()) < 1.0, "footsteps (faction %d) use a real recording of %.2f s" % [fac, pb["stream"].get_length()])
		if fac == SE.Faction.PREDATOR:
			ok(float(pb["pitch"]) < 0.7, "the predator's step is pitched far down (%.2f)" % pb["pitch"])
		if fac == SE.Faction.PREY:
			ok(float(pb["pitch"]) > 1.4, "the prey's step is pitched up (%.2f)" % pb["pitch"])
	var ck := SE.new()
	ck.type = SE.Type.AMBIENT
	ck.signature = SE.Signature.CRICKET
	var pc: Dictionary = SoundBank.playback_for(ck)
	ok(pc["stream"] == SoundBank.real("crickets_1.mp3") and float(pc["length"]) >= 0.5 and float(pc["length"]) <= 0.9, "a cricket plays a short excerpt of the real recording (%.2f s from %.1f)" % [pc["length"], pc["from"]])
	var dig := SE.new()
	dig.type = SE.Type.DIG
	ok(SoundBank.playback_for(dig)["stream"] == SoundBank.get_stream("dig_earth"), "digging is still synthesised")
	print("REALSOUND DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
