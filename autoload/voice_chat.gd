extends Node
## Asymmetric voice chat (see docs/VOICE.md).
##  - Hiders hear each other's real voice, positioned in the cave, within RANGE_M (HUSH_RANGE_M when the speaker is hushed).
##  - The hunter never receives a hider's voice. It perceives "chitter": the host turns the speaker's loudness and coarse pitch
##    (one code per 40 ms, computed on the speaker's own machine) into a `hider_chitter` sensory event.
##  - The hunter can talk: the hunter's own machine turns its speech into a growl before sending, so the hiders only ever get
##    the growl. The original speech is never transmitted.
##  - Dead players neither send nor receive. Voice rides its own unreliable ENet channel, so it never delays gameplay state.
##  - Nothing is recorded: audio lives in memory for a few tens of milliseconds and is never written anywhere.
## Known limitation (documented in docs/VOICE.md): the host relays everybody's packets, so when the host is the hunter the
## hiders' raw voice passes through the hunter's computer. The code drops it, but a modified client could keep it.

const SE = preload("res://scripts/sensory_event.gd")
const Tuning = preload("res://resources/tuning.gd")
const Propagation = preload("res://scripts/propagation.gd")

const RANGE_M := 25.0
const HUSH_RANGE_M := 6.0
const CHANNEL := 7                  # its own ENet channel
const CHIT_WINDOW := 8              # codes per chitter event (8 x 40 ms)
const MAX_PACKET_BYTES := 1100
const PTT_KEY := KEY_V
const BUS := "VoiceCapture"

signal packet_made(code: String, voice: PackedByteArray)     # every packet this machine produces (the voice lab listens)

var lab_mode := false               # the voice lab: no game state needed, nothing is sent
var hunter_voice := false           # lab: process the voice as the hunter's growl
var talk_override := false          # lab: transmit without holding the key
var transmitting := false           # the microphone is live (open mic: whenever voice is possible)
var speaking := false               # sound is actually going out right now (the mouth icon)
var level := 0.0                    # mic loudness while transmitting (drawn as a meter)
var mic_failed := false
var room_growl := false              # dev audio room (F8): process my voice as the hunter's growl
var last_heard := {}                  # slot -> seconds (ticks) when its voice last reached me: speaking is "making noise" for the close-range sight
var peak := 0.0                     # loudest microphone sample in the last half second (always, not only while talking)
var silent_s := 0.0                 # how long the microphone has delivered nothing but digital silence
var notice := ""                    # what to tell the player about the microphone ("" = all well)
var stats := {"sent": 0, "received": 0}
var _tried: Array = []              # devices already tried by the automatic search this session
var _peak_hold := 0.0

var _player: AudioStreamPlayer
var _capture: AudioEffectCapture
var _resampler: VoiceDsp.Resampler
var _pcm := PackedFloat32Array()
var _enc := VoiceDsp.Encoder.new()
var _creature := VoiceDsp.Creature.new()
var _seq := 0
var _hang := 0.0
var _rx := {}                       # speaker slot -> receiver state
var _chit := {}                     # host: speaker slot -> {codes, idle}
var _near_t := 0.0

# ------------------------------------------------------------------ routing (pure, tested)

## Who receives a speaker's packet. `players`: slot -> {pos, dead, hunter, held, hushed}.
## Returns {voice_to: [slots], chitter: bool}. Hiders talk to living hiders in range; the hunter's growl goes to living hiders in
## range; the hunter is never a recipient of a hider's voice; the dead neither speak nor listen; a hunter held back during the
## hiding period cannot speak; a hushed hider only reaches those very close and makes no chitter.
static func route(speaker: int, players: Dictionary, round_on: bool) -> Dictionary:
	var out := {"voice_to": [], "chitter": false}
	if not round_on or not players.has(speaker):
		return out
	var me: Dictionary = players[speaker]
	if bool(me["dead"]) or (bool(me["hunter"]) and bool(me["held"])):
		return out
	var hushed: bool = bool(me["hushed"]) and not bool(me["hunter"])
	var r := HUSH_RANGE_M if hushed else RANGE_M
	for slot in players:
		if slot == speaker:
			continue
		var o: Dictionary = players[slot]
		if bool(o["dead"]) or bool(o["hunter"]):
			continue
		if (o["pos"] as Vector3).distance_to(me["pos"] as Vector3) <= r:
			(out["voice_to"] as Array).append(slot)
	out["chitter"] = not bool(me["hunter"]) and not hushed
	return out

# ------------------------------------------------------------------ microphone

func start_mic() -> bool:
	if _capture != null:
		return true
	if DisplayServer.get_name() == "headless" or mic_failed:
		return false
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS)
		AudioServer.set_bus_mute(i, true)         # never played back to the speaker; the capture effect still gets the signal
		var cap := AudioEffectCapture.new()
		cap.buffer_length = 0.5
		AudioServer.add_bus_effect(i, cap)
	_capture = AudioServer.get_bus_effect(AudioServer.get_bus_index(BUS), 0) as AudioEffectCapture
	if _capture == null:
		mic_failed = true
		return false
	var devs := AudioServer.get_input_device_list()
	AudioServer.input_device = AudioPrefs.mic_device if AudioPrefs.mic_device in devs else "Default"
	silent_s = 0.0
	peak = 0.0
	_player = AudioStreamPlayer.new()
	_player.stream = AudioStreamMicrophone.new()
	_player.bus = BUS
	add_child(_player)
	_player.play()
	_resampler = VoiceDsp.Resampler.new(AudioServer.get_mix_rate())
	return true

## The microphones this machine reports ("Default" first).
func devices() -> PackedStringArray:
	return AudioServer.get_input_device_list()

func current_device() -> String:
	return AudioServer.input_device

## Switches the microphone (and remembers the choice).
func set_device(name: String) -> void:
	if not (name in devices()):
		return
	AudioServer.input_device = name
	AudioPrefs.mic_device = name
	silent_s = 0.0
	peak = 0.0
	notice = ""

## The next microphone in the list (the lab's M key, and the automatic search).
func next_device() -> String:
	var d := devices()
	if d.is_empty():
		return ""
	var i := d.find(AudioServer.input_device)
	var nxt: String = d[(i + 1) % d.size()]
	set_device(nxt)
	return nxt

## Some machines hand the game a microphone that is muted, unplugged or blocked by the system's privacy settings: the device
## "works" but every sample is exactly zero. Watch for that, tell the player, and try the other microphones one by one.
func _watch_signal(delta: float, frames: int, loud: float, trying: bool) -> void:
	_peak_hold = maxf(_peak_hold - delta * 2.0, 0.0)
	peak = maxf(loud, _peak_hold)
	_peak_hold = peak
	if loud > 0.00002:
		silent_s = 0.0
		if notice != "" or not _tried.is_empty():
			if trying or not _tried.is_empty():
				AudioPrefs.mic_device = AudioServer.input_device       # this one carries sound: keep it
				AudioPrefs.save()
			notice = ""
			_tried.clear()
		return
	silent_s += delta
	if not trying or silent_s < 1.5:
		return
	var cur := AudioServer.input_device
	if not (cur in _tried):
		_tried.append(cur)
	var d := devices()
	var untried: Array = []
	for n in d:
		if not (n in _tried) and n != "Default":
			untried.append(n)
	if untried.is_empty():
		notice = "No sound from any microphone. Check the Windows microphone privacy settings and that the microphone is not muted, then pick it in Audio settings (F4)."
		return
	var nxt: String = untried[0]
	notice = "No sound from \"%s\": trying \"%s\"..." % [cur, nxt]
	set_device(nxt)
	notice = "No sound from \"%s\": trying \"%s\"..." % [cur, nxt]

func stop_mic() -> void:
	if _player != null:
		_player.stop()
		_player.queue_free()
		_player = null
	_capture = null
	_gate = VoiceDsp.NoiseGate.new()
	_pcm.clear()
	transmitting = false
	level = 0.0

func _unhandled_key_input(e: InputEvent) -> void:
	if NetSession.audio_room and NetSession.in_game and e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F8:
		room_growl = not room_growl

func _local() -> Node:
	return SensoryBus.entities.get(NetSession.my_slot())

func _typing() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is TextEdit

func _may_talk() -> bool:
	if lab_mode:
		return true
	if NetSession.audio_room and not DisplayServer.window_is_focused():
		return false          # two copies on one PC share one microphone: only the window you are in transmits
	if not (NetSession.in_game and NetSession.is_round() and NetSession.has_remote_peer()):
		return false
	var me := _local()
	if me == null or not is_instance_valid(me) or me.get("dead") == true:
		return false
	if me.has_method("is_submerged") and me.is_submerged():
		return false          # the water swallows a voice
	return not (me.is_hunter() and me.get("held") == true)

## Why voice is not working right now ("" = it works).
func why_not() -> String:
	if lab_mode:
		return ""
	if not NetSession.in_game or not NetSession.is_round():
		return "Voice chat only works in a multiplayer round."
	if not NetSession.has_remote_peer():
		return "Nobody else is connected, so there is nobody to talk to."
	var me := _local()
	if me == null or not is_instance_valid(me):
		return ""
	if me.get("dead") == true:
		return "You were caught: the live round is closed to you."
	if me.is_hunter() and me.get("held") == true:
		return "The hunter cannot speak until the hunt starts."
	if me.has_method("is_submerged") and me.is_submerged():
		return "Under water"      # never shown as text: the mic is just cut (the hush is the feedback)
	return ""

var _gate := VoiceDsp.NoiseGate.new()
var _gain := 1.0                    # automatic gain: quiet microphones are lifted so speech reaches a normal level

func _physics_process(delta: float) -> void:
	# open mic by default: the microphone is live whenever voice is possible and only speech is sent; optionally hold V instead
	var ptt := AudioPrefs.get_flag("voice_ptt", false)
	var want := (talk_override or ((Input.is_physical_key_pressed(PTT_KEY) if ptt else true) and not _typing())) and _may_talk()
	if want and _capture == null:
		start_mic()
	if _capture != null:
		var n := _capture.get_frames_available()
		var loud := 0.0
		if n > 0:
			var buf := _capture.get_buffer(n)
			for fr in buf:
				loud = maxf(loud, maxf(absf(fr.x), absf(fr.y)))
			if want:
				_pcm.append_array(_resampler.push(buf))      # not talking: the captured audio is dropped on the spot
		_watch_signal(delta, n, loud, want or lab_mode)
		if not want:
			_pcm.clear()
			transmitting = false
			speaking = false
			level = lerpf(level, 0.0, 0.5)
			_hang = 0.0
		else:
			transmitting = true
			_drain()
	if not lab_mode and not NetSession.in_game and (not _rx.is_empty() or _capture != null):
		reset()
	_flush_chitter(delta)
	_update_receivers(delta)

## Turns buffered 12 kHz speech into 40 ms packets.
func _drain() -> void:
	if _pcm.size() > VoiceDsp.PACKET * 6:
		_pcm = _pcm.slice(_pcm.size() - VoiceDsp.PACKET * 3)      # never fall behind: drop the oldest
	while _pcm.size() >= VoiceDsp.PACKET:
		var chunk := _pcm.slice(0, VoiceDsp.PACKET)
		_pcm = _pcm.slice(VoiceDsp.PACKET)
		# noise gate (keyboard clicks, fans, breathing never get through), then a gain that lifts quiet microphones
		var a := _gate.push(chunk.slice(0, VoiceDsp.FRAME))
		a.append_array(_gate.push(chunk.slice(VoiceDsp.FRAME)))
		var r := VoiceDsp.rms(a)
		if r > 0.01:
			_gain = lerpf(_gain, clampf(0.1 / r, 1.0, 6.0), 0.08)
		for i in a.size():
			a[i] = clampf(a[i] * _gain, -1.0, 1.0)
		feed_packet(a)

## One 40 ms chunk of speech (12 kHz): analyse it, process it for this machine's role, and send it.
func feed_packet(chunk: PackedFloat32Array) -> void:
	var a := chunk.slice(0, VoiceDsp.FRAME)
	var b := chunk.slice(VoiceDsp.FRAME)
	_enc.push(a)
	var code := _enc.push(b)
	if code == "":
		code = VoiceDsp.code_of(0, 0)
	level = lerpf(level, VoiceDsp.rms(chunk), 0.5)
	var loud := VoiceDsp.level_of_code(code) > 0
	if loud:
		_hang = 0.3
	else:
		_hang -= 0.04
	speaking = loud or _hang > 0.0
	if not loud and _hang <= 0.0:
		return
	var hunter_role := hunter_voice
	if not lab_mode:
		var me := _local()
		hunter_role = (me != null and is_instance_valid(me) and me.is_hunter()) or (NetSession.audio_room and room_growl)
	var voice: PackedByteArray
	if hunter_role:
		var g := _creature.process(a)
		g.append_array(_creature.process(b))
		voice = VoiceDsp.mulaw_encode(g)                # the speech itself never goes any further than this line
	else:
		voice = VoiceDsp.mulaw_encode(chunk)
	packet_made.emit(code, voice)
	if lab_mode:
		return
	_seq = (_seq + 1) & 0xFFFF
	stats["sent"] += 1
	if multiplayer.is_server():
		_host_route(1, _seq, code, voice)
	elif NetSession.has_remote_peer():
		_tx.rpc_id(1, _seq, code, voice)

# ------------------------------------------------------------------ the host

@rpc("any_peer", "call_remote", "unreliable", 7)
func _tx(seq: int, code: String, voice: PackedByteArray) -> void:
	if multiplayer.is_server():
		_host_route(multiplayer.get_remote_sender_id(), seq, code, voice)

func _snapshot() -> Dictionary:
	var out := {}
	for slot in NetSession.slots():
		var n = SensoryBus.entities.get(slot)
		if n == null or not is_instance_valid(n):
			continue
		out[slot] = {"pos": (n as Node3D).global_position, "dead": n.get("dead") == true, "hunter": n.is_hunter(),
			"held": n.get("held") == true, "hushed": SensoryBus.is_hushed(slot)}
	return out

func _host_route(peer: int, seq: int, code: String, voice: PackedByteArray) -> void:
	if code.length() != 1 or voice.size() > MAX_PACKET_BYTES:
		return
	var slot := NetSession.slot_of(peer)
	var snap := _snapshot()
	var r := route(slot, snap, NetSession.is_round())
	var hushed: bool = snap.has(slot) and bool(snap[slot]["hushed"])
	for s in r["voice_to"]:
		var p := NetSession.peer_of_slot(s)
		if p == multiplayer.get_unique_id():
			_play_voice(slot, seq, voice, hushed)
		elif p != 0:
			_rx_voice.rpc_id(p, slot, seq, voice, hushed)
	if bool(r["chitter"]):
		var c: Dictionary = _chit.get(slot, {"codes": "", "idle": 0.0})
		c["codes"] = str(c["codes"]) + code
		c["idle"] = 0.0
		_chit[slot] = c
		if str(c["codes"]).length() >= CHIT_WINDOW:
			_emit_chitter(slot)

func _flush_chitter(delta: float) -> void:
	if _chit.is_empty() or not multiplayer.is_server():
		return
	for slot in _chit.keys():
		var c: Dictionary = _chit[slot]
		c["idle"] = float(c["idle"]) + delta
		if float(c["idle"]) > 0.25 and str(c["codes"]) != "":
			_emit_chitter(slot)

func _emit_chitter(slot: int) -> void:
	var c: Dictionary = _chit.get(slot, {})
	var codes := str(c.get("codes", ""))
	_chit.erase(slot)
	var n = SensoryBus.entities.get(slot)
	if codes == "" or n == null or not is_instance_valid(n) or n.get("dead") == true or SensoryBus.is_hushed(slot):
		return
	for i in codes.length():
		if VoiceDsp.level_of_code(codes.substr(i, 1)) > 0:
			SensoryBus.emit_preset("hider_chitter", (n as Node3D).global_position, slot, 1.0, codes)
			return

# ------------------------------------------------------------------ the listener

@rpc("authority", "call_remote", "unreliable", 7)
func _rx_voice(slot: int, seq: int, voice: PackedByteArray, hushed: bool) -> void:
	_play_voice(slot, seq, voice, hushed)

func _play_voice(slot: int, seq: int, voice: PackedByteArray, hushed: bool) -> void:
	var me := _local()
	if me == null or not is_instance_valid(me) or me.get("dead") == true or me.is_hunter():
		return                      # the dead and the hunter hear no hider voice, whatever arrives
	stats["received"] += 1
	last_heard[slot] = Time.get_ticks_msec() / 1000.0
	var rx: Dictionary = _rx.get(slot, {})
	if rx.is_empty():
		var p := AudioStreamPlayer3D.new()
		var g := AudioStreamGenerator.new()
		g.mix_rate = VoiceDsp.RATE
		g.buffer_length = 0.6
		p.stream = g
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED    # the volume is set below from the cave itself (distance, rock in the way)
		p.panning_strength = 1.8                                         # a clear left/right, so you can point at who is talking
		add_child(p)
		p.play()
		rx = {"player": p, "pb": p.get_stream_playback(), "queue": [], "started": false, "idle": 0.0, "seq": -1, "hushed": hushed}
		_rx[slot] = rx
	if int(rx["seq"]) >= 0 and ((seq - int(rx["seq"])) & 0xFFFF) > 0x8000:
		return                      # late and out of order
	rx["seq"] = seq
	rx["idle"] = 0.0
	rx["hushed"] = hushed
	var pcm := VoiceDsp.mulaw_decode(voice)
	var fr := PackedVector2Array()
	fr.resize(pcm.size())
	for i in pcm.size():
		fr[i] = Vector2(pcm[i], pcm[i])
	var q: Array = rx["queue"]
	q.append(fr)
	if q.size() > 6:
		q.pop_front()               # keep latency bounded

func _update_receivers(delta: float) -> void:
	if _rx.is_empty():
		return
	_near_t -= delta
	var recompute := _near_t <= 0.0
	if recompute:
		_near_t = 0.2
	var me := _local()
	var T := Tuning.get_default() as Tuning
	for slot in _rx.keys():
		var rx: Dictionary = _rx[slot]
		var p: AudioStreamPlayer3D = rx["player"]
		var src = SensoryBus.entities.get(slot)
		rx["idle"] = float(rx["idle"]) + delta
		if src != null and is_instance_valid(src):
			if bool(rx.get("round", false)) and me != null and is_instance_valid(me):
				p.global_position = me.get_ear_position() + (rx["dir"] as Vector3) * float(rx["dist"])    # round a corner: from the opening
			else:
				p.global_position = (src as Node3D).global_position + Vector3(0, 1.0, 0)
		if recompute and src != null and is_instance_valid(src) and me != null and is_instance_valid(me):
			var ev = SE.new()
			ev.origin = p.global_position
			ev.air_radius = HUSH_RANGE_M if bool(rx["hushed"]) else RANGE_M
			var res: Dictionary = Propagation.evaluate(ev, me.get_ear_position(), me.listen_ground_position(), T.k_air_player, 0.0)
			var s: float = res["s_air"]
			var dead: bool = me.get("dead") == true
			# a real falloff: about -12 dB at half the range, -28 dB at 80 % of it, near silence at the edge; rock in the way costs extra
			# (the path round it is longer, the "Occluded" bus muffles it and 8 dB are taken off)
			var occ: bool = res["occluded"]
			p.volume_db = -80.0 if (s <= 0.0 or dead) else linear_to_db(clampf(s, 0.02, 1.0)) * 2.0 - (8.0 if occ else 0.0) + AudioPrefs.db_for("voicechat")
			p.bus = "Occluded" if (occ and AudioServer.get_bus_index("Occluded") >= 0) else "Master"
			# heard from where the sound arrives: straight from the speaker, or from the opening it comes round when rock is between
			var dir: Vector3 = res["dir_air"]
			rx["round"] = occ and dir.length() > 0.01
			rx["dir"] = dir.normalized()
			rx["dist"] = clampf(me.get_ear_position().distance_to((src as Node3D).global_position), 1.0, 8.0)
		var q: Array = rx["queue"]
		if not bool(rx["started"]) and q.size() >= 2:
			rx["started"] = true
		if bool(rx["started"]):
			var pb: AudioStreamGeneratorPlayback = rx["pb"]
			while not q.is_empty() and pb.get_frames_available() >= (q[0] as PackedVector2Array).size():
				pb.push_buffer(q.pop_front())
		if float(rx["idle"]) > 0.4:
			rx["started"] = false
			q.clear()
		if float(rx["idle"]) > 5.0:
			p.queue_free()
			_rx.erase(slot)

## Leaving the world: free the listeners and close the microphone.
func reset() -> void:
	for slot in _rx:
		var p: AudioStreamPlayer3D = _rx[slot]["player"]
		if is_instance_valid(p):
			p.queue_free()
	_rx.clear()
	_chit.clear()
	stop_mic()
