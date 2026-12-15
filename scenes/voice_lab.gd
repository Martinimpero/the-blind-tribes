extends Control
## Voice lab: hear the three voices of the voice chat on this machine, with no network. Just talk, the microphone is open (headphones, or it
## will feed back), or press T for a made-up test voice.
##   1  what another hider hears of you (your real voice)
##   2  what the hunter hears of you (chitter: only loudness and a coarse pitch band survive)
##   3  what the hiders hear if YOU were the hunter (your speech turned into a growl)
## Open it with:  Godot --path . res://scenes/voice_lab.tscn      or from the exported game:  TheBlindTribes.exe --voice-lab
## Nothing is recorded or saved.

var mode := 1
var _info := Label.new()
var _meter := ColorRect.new()
var _meter_bg := ColorRect.new()
var _gen: AudioStreamPlayer
var _pb: AudioStreamGeneratorPlayback
var _queue: Array = []
var _started := false
var _idle := 0.0
var _codes := ""
var _code_idle := 0.0
var _phrase := PackedFloat32Array()
var _phrase_pos := 0
var _phrase_t := 0.0
var packets := 0                  # counters for the test
var chitter_windows := 0
var played_samples := 0

func _ready() -> void:
	VoiceChat.lab_mode = true
	VoiceChat.packet_made.connect(_on_packet)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.07)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_info.position = Vector2(40, 30)
	_info.add_theme_font_size_override("font_size", 20)
	add_child(_info)
	_meter_bg.color = Color(0.2, 0.2, 0.25)
	_meter_bg.position = Vector2(40, 330)
	_meter_bg.size = Vector2(400, 22)
	add_child(_meter_bg)
	_meter.color = Color(0.9, 0.7, 0.3)
	_meter.position = Vector2(40, 330)
	_meter.size = Vector2(0, 22)
	add_child(_meter)
	_gen = AudioStreamPlayer.new()
	var g := AudioStreamGenerator.new()
	g.mix_rate = VoiceDsp.RATE
	g.buffer_length = 0.6
	_gen.stream = g
	add_child(_gen)
	_gen.play()
	_pb = _gen.get_stream_playback() as AudioStreamGeneratorPlayback
	_set_mode(1)
	VoiceChat.start_mic()                # open it now so the meter works before the first key press

func _exit_tree() -> void:
	VoiceChat.lab_mode = false
	VoiceChat.hunter_voice = false
	VoiceChat.talk_override = false
	VoiceChat.reset()

func _set_mode(m: int) -> void:
	mode = m
	VoiceChat.hunter_voice = (m == 3)
	_queue.clear()
	_started = false
	_codes = ""

func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_1: _set_mode(1)
			KEY_2: _set_mode(2)
			KEY_3: _set_mode(3)
			KEY_T: start_test_phrase()
			KEY_M: VoiceChat.next_device()
			KEY_ESCAPE: get_tree().change_scene_to_file("res://scenes/menu.tscn")

func start_test_phrase() -> void:
	_phrase = VoiceDsp.synthetic_speech(4.0, randi())
	_phrase_pos = 0
	_phrase_t = 0.0

func _process(delta: float) -> void:
	# the test voice, fed at real time
	if _phrase_pos < _phrase.size():
		_phrase_t += delta
		var due := int(_phrase_t * VoiceDsp.RATE) / VoiceDsp.PACKET * VoiceDsp.PACKET
		while _phrase_pos + VoiceDsp.PACKET <= _phrase.size() and _phrase_pos + VoiceDsp.PACKET <= due:
			VoiceChat.feed_packet(_phrase.slice(_phrase_pos, _phrase_pos + VoiceDsp.PACKET))
			_phrase_pos += VoiceDsp.PACKET
	# raw / growl playback with a small jitter buffer
	if not _started and _queue.size() >= 2:
		_started = true
	if _started:
		while not _queue.is_empty() and _pb.get_frames_available() >= (_queue[0] as PackedVector2Array).size():
			var f: PackedVector2Array = _queue.pop_front()
			played_samples += f.size()
			_pb.push_buffer(f)
	_idle += delta
	if _idle > 0.4:
		_started = false
		_queue.clear()
	_code_idle += delta
	if _codes != "" and _code_idle > 0.25:
		_play_chitter()
	_meter.size.x = clampf(VoiceChat.peak * 3.0, 0.0, 1.0) * 400.0          # the microphone itself, talking or not
	var mic := "microphone ready" if VoiceChat._capture != null else ("no microphone available here" if DisplayServer.get_name() == "headless" or VoiceChat.mic_failed else "opening the microphone...")
	_info.text = "VOICE LAB   (%s)\n\n1  hear yourself as another hider does\n2  hear yourself as the hunter does (chitter)\n3  hear yourself as the hunter's growl\n\nNow: %s\n\nJust talk (open mic), or press T for a test voice.   Esc: back.\nUse headphones. Nothing is recorded.\n\nMicrophone: %s   (M: next microphone)\nThe bar below moves with your voice. %s" % [mic, ["", "a hider's real voice", "chitter (what the hunter perceives)", "the hunter's growl"][mode], VoiceChat.current_device(), VoiceChat.notice if VoiceChat.notice != "" else ("(no sound yet: speak, or press M)" if VoiceChat.silent_s > 1.5 else "")]

func _on_packet(code: String, voice: PackedByteArray) -> void:
	packets += 1
	_idle = 0.0
	if mode == 2:
		_codes += code
		_code_idle = 0.0
		if _codes.length() >= VoiceChat.CHIT_WINDOW:
			_play_chitter()
		return
	var pcm := VoiceDsp.mulaw_decode(voice)
	var fr := PackedVector2Array()
	fr.resize(pcm.size())
	for i in pcm.size():
		fr[i] = Vector2(pcm[i], pcm[i]) * 0.9
	_queue.append(fr)

func _play_chitter() -> void:
	var codes := _codes
	_codes = ""
	var any := false
	for i in codes.length():
		if VoiceDsp.level_of_code(codes.substr(i, 1)) > 0:
			any = true
	if not any:
		return
	chitter_windows += 1
	var p := AudioStreamPlayer.new()
	p.stream = VoiceDsp.to_stream(VoiceDsp.chitter(codes, chitter_windows))
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()
