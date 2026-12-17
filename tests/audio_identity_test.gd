extends Node
## Phase 3 audio: the creature recordings and music exist and are credited, the real voices are used for breath, roar and distress (the
## hunter pitched far down), stingers exist, the music has its own bus and slider and sits far below the cues, and each map has its
## own reverb character.
## Run: godot --headless --path . res://tests/audio_identity_test.tscn
const SB = preload("res://scripts/sound_bank.gd")
const SE = preload("res://scripts/sensory_event.gd")
var failed := 0

func ok(c: bool, what: String) -> void:
	if not c:
		failed += 1
	print("AUDIOID %s: %s" % ["ok  " if c else "FAIL", what])

func _ev(t: int, faction: int, variant: int = 0):
	var e := SE.new()
	e.type = t
	e.faction = faction
	e.variant = variant
	return e

func _ready() -> void:
	var credits := FileAccess.get_file_as_string("res://assets/audio/real/CREDITS.txt")
	var mcredits := FileAccess.get_file_as_string("res://assets/audio/music/CREDITS.txt")
	for kind in SB.REAL_VOICES:
		for side in SB.REAL_VOICES[kind]:
			for f in SB.REAL_VOICES[kind][side]:
				ok(SB.real(f) != null, "%s/%s: %s loads" % [kind, side, f])
	ok(credits.contains("80 CC0 creature SFX") and credits.contains("rubberduck"), "the creature recordings are credited")
	ok(mcredits.contains("Deep Humidity") and mcredits.contains("Dungeon Ambience") and mcredits.contains("CC0"), "the music is credited")
	var pb: Dictionary = SB.playback_for(_ev(SE.Type.BREATH, SE.Faction.PREDATOR))
	ok(pb["stream"] != SB.get_stream("predator_breath") and float(pb["pitch"]) < 0.75, "the hunter breathes with a real recording, pitched down")
	pb = SB.playback_for(_ev(SE.Type.GROWL, SE.Faction.PREDATOR, 1))
	ok(float(pb["pitch"]) < 0.8 and not (pb["stream"] is AudioStreamWAV and (pb["stream"] as AudioStreamWAV).mix_rate == 22050), "the hunter's roar is a real recording, low")
	pb = SB.playback_for(_ev(SE.Type.GROWL, SE.Faction.PREDATOR, 0))
	ok(pb["stream"] == SB.get_stream("predator_growl"), "the plain growl keeps its designed sound")
	pb = SB.playback_for(_ev(SE.Type.SCREECH, SE.Faction.TRIBE))
	ok(pb["stream"] == SB.get_stream("screech"), "the screech keeps its designed tell")
	pb = SB.playback_for(_ev(SE.Type.STOMP, SE.Faction.PREDATOR))
	ok(pb["stream"] == SB.get_stream("stomp"), "the stomp keeps its designed tell")
	ok(SB.get_stream("sting_win").get_length() > 1.0 and SB.get_stream("sting_lose").get_length() > 1.0, "both stingers exist")
	# music
	ok(AudioPrefs.CATEGORIES.has("music"), "the audio settings have a Music slider")
	ok(MusicPlayer.file_for("menu") != "" and ResourceLoader.exists(MusicPlayer.file_for("menu")) and ResourceLoader.exists(MusicPlayer.file_for("match")), "menu and match music files exist")
	ok(MusicPlayer.file_for("off") == "", "no file when the music is off")
	ok(MusicPlayer.level_db("match", 1.0) <= -28.0, "the match layer is far below the cues even at full slider")
	ok(MusicPlayer.level_db("match", 1.0) < MusicPlayer.level_db("menu", 1.0) - 12.0, "the match layer is at least 12 dB under the menu music")
	ok(MusicPlayer.level_db("menu", 0.0) <= -79.0, "slider at zero is silence")
	ok(MusicPlayer.level_db("menu", 0.5) < MusicPlayer.level_db("menu", 1.0), "the slider lowers it")
	var idx := MusicPlayer.ensure_bus()
	ok(idx > 0 and AudioServer.get_bus_name(idx) == "Music" and MusicPlayer.ensure_bus() == idx, "the music has its own bus (created once)")
	var mp := MusicPlayer.new()
	add_child(mp)
	mp.set_mode("match")
	ok(mp.mode == "match", "mode switching works headless")
	# the ambient bed of each map differs
	# reverb per map
	var perc = load("res://scripts/player_perception.gd").new()
	var cath: Dictionary = perc.reverb_for(0.6, "The Cathedral")
	var warren: Dictionary = perc.reverb_for(0.6, "The Warren")
	var deep: Dictionary = perc.reverb_for(0.6, "The Deep")
	var wet: Dictionary = perc.reverb_for(0.6, "The Flooded Caverns")
	var none: Dictionary = perc.reverb_for(0.6)
	ok(cath["room_size"] > warren["room_size"] and cath["wet"] > warren["wet"], "the Cathedral rings larger than the Warren")
	ok(warren["damping"] > deep["damping"], "the Warren is more damped than the Deep (short against long reflections)")
	ok(wet["wet"] > none["wet"], "the Flooded Caverns are wetter than no bias")
	perc.free()
	print("AUDIOID DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
