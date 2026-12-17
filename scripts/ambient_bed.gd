extends Node
## A very quiet constant cave atmosphere (real CC0 recording, assets/audio/real/CREDITS.txt) under everything else.
## Its own volume slider ("Cave atmosphere", default 0.3; 0 = off) so it never has to compete with the sounds that
## matter: footsteps, calls and the predator are the information in this game.
const SoundBank = preload("res://scripts/sound_bank.gd")
const BASE_DB := -24.0
var _p: AudioStreamPlayer

func _ready() -> void:
	# each theme has its own air: The Deep is hollow and low (the dungeon recording slowed), the ruins are that recording as it is,
	# the warren is the cavern recording a little higher and tighter
	var theme := String(TerrainGenerator.theme_of(NetSession.terrain_seed)["theme"])
	var file := "dungeon_ambient_1.ogg" if theme == "The Deep" or theme == "Ancient ruins" or theme == "The Cathedral" else "dark_cavern_ambient_001.ogg"
	# four acoustic characters: the Cathedral hollow and wide, the Deep low and vertical, the Warren close and higher, the Flooded Caverns damp (the cavern bed a little slower)
	var pitch := 0.72 if theme == "The Deep" else (1.12 if theme == "Burrow warren" or theme == "The Warren" else (0.9 if theme == "The Flooded Caverns" else 1.0))
	var s: AudioStream = SoundBank.real(file)
	if s == null:
		s = SoundBank.real("dark_cavern_ambient_001.ogg")
	if s == null:
		return
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	_p = AudioStreamPlayer.new()
	_p.stream = s
	_p.pitch_scale = pitch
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
