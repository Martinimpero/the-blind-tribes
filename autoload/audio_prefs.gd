extends Node
## Player audio comfort settings (M0): a master volume plus one volume per sound category,
## saved to user://audio.cfg. Categories are applied when a sound is created, so the
## sensory logic (who hears what, how far) is untouched; only loudness changes.

const PATH := "user://audio.cfg"
## key -> [label, default linear volume]
const CATEGORIES := {
	"master": ["Master", 0.7],
	"steps": ["Footsteps", 0.55],
	"voices": ["Calls, growls, chirps", 0.55],
	"sonar": ["Sonar clicks (your own)", 0.5],
	"ambience": ["Ambience (drips, stream, crickets)", 0.7],
	"bed": ["Cave atmosphere (constant background)", 0.3],
	"rumble": ["Ground rumble", 0.5],
	"music": ["Music", 0.4],
	"voicechat": ["Voice chat (hiders, and the hunter's growl)", 0.8],
}

var _vol: Dictionary = {}
var mic_device := "Default"        # the microphone for voice chat (chosen in the audio panel, or found automatically)

func _ready() -> void:
	for k in CATEGORIES:
		_vol[k] = CATEGORIES[k][1]
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		for k in CATEGORIES:
			_vol[k] = clampf(float(cf.get_value("audio", k, _vol[k])), 0.0, 1.0)
		_flags["memory"] = bool(cf.get_value("game", "memory", true))
		mic_device = str(cf.get_value("voice", "mic_device", "Default"))
		_flags["textured"] = bool(cf.get_value("game", "textured", true))   # new key: the textured look is the default now
		_flags["voice_ptt"] = bool(cf.get_value("game", "voice_ptt", false))
	_apply_master()

## Game switches kept beside the volumes (M6): name -> bool, saved in the same file.
var _flags: Dictionary = {}

func get_flag(key: String, default: bool = true) -> bool:
	return bool(_flags.get(key, default))

func set_flag(key: String, v: bool) -> void:
	_flags[key] = v

func get_volume(key: String) -> float:
	return _vol.get(key, 1.0)

func set_volume(key: String, v: float) -> void:
	_vol[key] = clampf(v, 0.0, 1.0)
	if key == "master":
		_apply_master()

func reset_defaults() -> void:
	for k in CATEGORIES:
		_vol[k] = CATEGORIES[k][1]
	_apply_master()

func save() -> void:
	var cf := ConfigFile.new()
	for k in CATEGORIES:
		cf.set_value("audio", k, _vol[k])
	for fk in _flags:
		cf.set_value("game", fk, _flags[fk])
	cf.set_value("voice", "mic_device", mic_device)
	cf.save(PATH)

func _apply_master() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(_vol["master"], 0.0001)))
	AudioServer.set_bus_mute(0, _vol["master"] <= 0.001)

## Category of a sensory event (see sensory_event.gd Type).
static func category_of(ev_type: int) -> String:
	match ev_type:
		0, 1, 2, 3, 4, 9, 16, 17, 18, 19, 20, 22, 23, 24:  # STEP, CARRY_DRAG, BREATH, FEED, SCRABBLE, DODGE, DIG, CLING, GLIDE, STONE, BURROW, STOMP
			return "steps"
		5:  # CLICK
			return "sonar"
		15:  # AMBIENT
			return "ambience"
		_:
			return "voices"

## dB offset for a category volume (linear 0..1 slider).
func db_for(key: String) -> float:
	return linear_to_db(maxf(get_volume(key), 0.0001))
