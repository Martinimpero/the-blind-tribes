extends Node
## A very quiet constant cave atmosphere (real CC0 recording, assets/audio/real/CREDITS.txt) under everything else.
## Its own volume slider ("Cave atmosphere", default 0.3; 0 = off) so it never has to compete with the sounds that
## matter: footsteps, calls and the predator are the information in this game.
const SoundBank = preload("res://scripts/sound_bank.gd")
const BASE_DB := -24.0
var _p: AudioStreamPlayer

func _ready() -> void:
	var s: AudioStream = SoundBank.real("dark_cavern_ambient_001.ogg")
	if s == null:
		return
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	_p = AudioStreamPlayer.new()
	_p.stream = s
	add_child(_p)
	_apply()
	_p.play()

func _process(_d: float) -> void:
	_apply()

func _apply() -> void:
	if _p == null:
		return
	var v: float = AudioPrefs.get_volume("bed")
	_p.volume_db = BASE_DB + linear_to_db(maxf(v, 0.0001)) + 10.5   # slider 0.3 plays at about -24 dB; 0 mutes
	_p.stream_paused = v <= 0.001
