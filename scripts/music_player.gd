class_name MusicPlayer
extends Node
## Menu, lobby and match music. One node under the root that survives scene changes, on its own "Music" bus (the volume slider "Music"
## in the audio settings). Music is never information: the match layer sits far below the footsteps, calls and voices, and the results
## screen gets a stinger on top. Playback is skipped in headless runs; the mode and level logic is still there so a test can check it.
const SoundBank = preload("res://scripts/sound_bank.gd")
const MENU_FILE := "res://assets/audio/music/deep_humidity.ogg"
const MATCH_FILE := "res://assets/audio/music/dungeon_ambience_2.ogg"
## Level of each mode at slider 1.0 (dB). The match layer is deliberately near the floor.
const LEVELS_DB := {"off": -80.0, "menu": -12.0, "results": -20.0, "match": -30.0}
const BUS := "Music"

var mode := "off"
var _p: AudioStreamPlayer
var _tween: Tween

static func ensure(tree: SceneTree) -> MusicPlayer:
	var existing := tree.root.get_node_or_null("MusicPlayer")
	if existing is MusicPlayer:
		return existing
	var m := MusicPlayer.new()
	m.name = "MusicPlayer"
	tree.root.add_child.call_deferred(m)
	return m

static func file_for(m: String) -> String:
	return MATCH_FILE if m == "match" else (MENU_FILE if m == "menu" or m == "results" else "")

## The level (dB) the music plays at: the mode's level plus the player's slider.
static func level_db(m: String, slider: float) -> float:
	if m == "off" or slider <= 0.001:
		return -80.0
	return float(LEVELS_DB[m]) + linear_to_db(clampf(slider, 0.0001, 1.0))

static func ensure_bus() -> int:
	var i := AudioServer.get_bus_index(BUS)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS)
		AudioServer.set_bus_send(i, "Master")
	return i

func _ready() -> void:
	ensure_bus()
	_p = AudioStreamPlayer.new()
	_p.bus = BUS
	_p.volume_db = -80.0
	add_child(_p)
	if mode != "off":
		set_mode(mode)

func _exit_tree() -> void:
	if _tween != null:
		_tween.kill()
	if _p != null:
		_p.stop()
		_p.stream = null            # let go of the recording so the engine can free it at exit

func set_mode(m: String) -> void:
	var changed := m != mode
	mode = m
	if _p == null or DisplayServer.get_name() == "headless":
		return
	var want := file_for(m)
	var target := level_db(m, AudioPrefs.get_volume("music"))
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	var cur: String = _p.stream.resource_path if _p.stream != null else ""
	if want == "":
		_tween.tween_property(_p, "volume_db", -80.0, 1.2)
		_tween.tween_callback(_p.stop)
	elif cur == want and _p.playing:
		_tween.tween_property(_p, "volume_db", target, 1.5)
	else:
		if _p.playing and changed:
			_tween.tween_property(_p, "volume_db", -80.0, 0.8)
		_tween.tween_callback(func() -> void:
			var s := load(want) as AudioStream
			if s is AudioStreamOggVorbis:
				(s as AudioStreamOggVorbis).loop = true
			_p.stream = s
			_p.volume_db = -80.0
			_p.play())
		_tween.tween_property(_p, "volume_db", target, 2.0)

## Follow the slider live (the audio panel changes it while the music plays).
func _process(_d: float) -> void:
	if _p == null or not _p.playing or (_tween != null and _tween.is_running()):
		return
	_p.volume_db = level_db(mode, AudioPrefs.get_volume("music"))

## A short result sting on the master bus (not the music bus, so the music slider at 0 never hides who won).
func sting(win: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var sp := AudioStreamPlayer.new()
	sp.stream = SoundBank.get_stream("sting_win" if win else "sting_lose")
	sp.volume_db = -6.0
	add_child(sp)
	sp.finished.connect(sp.queue_free)
	sp.play()
