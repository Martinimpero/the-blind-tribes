extends Node
## Two-instance voice test over a real ENet connection. The host is the hunter, the guest the hider.
## During the hunt the guest "speaks" (loud synthetic packets through the same code the microphone feeds) and the host-hunter growls.
## Checks: the hunter perceives chitter and never receives a voice; the hider receives the growl, not the hunter's speech.
## Run via tests/run_net_voice_test.ps1.
var role := "host"
var port := 24699
var step := 0
var t := 0.0
var wait_t := 0.0
var failed := 0
var chitter := 0
var chitter_codes := ""
var sent := 0
var speech := PackedFloat32Array()

func _ready() -> void:
	if not has_meta("driver"):
		var d := Node.new()
		d.set_script(get_script())
		d.set_meta("driver", true)
		set_process(false)
		get_tree().root.add_child.call_deferred(d)
		return
	var a := OS.get_cmdline_user_args()
	role = "client" if "client" in a else "host"
	for x in a:
		if x.begins_with("--port="):
			port = int(x.trim_prefix("--port="))
	speech = VoiceDsp.synthetic_speech(6.0, 3)
	SensoryBus.event_received.connect(func(ev) -> void:
		if ev.type == SensoryBus.SE.Type.CHITTER:
			chitter += 1
			chitter_codes += ev.mode)

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("VOICENET %s %s: %s" % ["ok  " if cond else "FAIL", role, what])

func scene_name() -> String:
	var cs := get_tree().current_scene
	return cs.name if cs != null else ""

func world_ready() -> bool:
	var w := get_tree().get_first_node_in_group("world")
	return w != null and w.has_node("Player2") and get_tree().get_first_node_in_group("round") != null

func next(s: int) -> void:
	step = s
	wait_t = 0.0
	t = 0.0

func _finish() -> void:
	print("VOICENET DONE %s failed=%d" % [role, failed])
	get_tree().quit(1 if failed > 0 else 0)

func _process(delta: float) -> void:
	if not has_meta("driver"):
		return
	t += delta
	wait_t += delta
	if wait_t > 60.0:
		ok(false, "timeout in step %d (scene %s)" % [step, scene_name()])
		_finish()
		return
	if role == "host":
		_host()
	else:
		_client()

func _speak() -> void:
	var from := sent * VoiceDsp.PACKET
	if from + VoiceDsp.PACKET <= speech.size():
		VoiceChat.feed_packet(speech.slice(from, from + VoiceDsp.PACKET))
		sent += 1

func _host() -> void:
	match step:
		0:
			NetSession.from_menu = true
			NetSession.round_flag = true
			NetSession.random_hunter = false
			NetSession.terrain_seed = 1
			NetSession.host_game(port)
			get_tree().change_scene_to_file(NetSession.LOBBY_SCENE)
			next(1)
		1:
			if NetSession.has_remote_peer() and scene_name() == "Lobby":
				NetSession.set_ready(true)
				next(2)
		2:
			if NetSession.ready_flags[2]:
				NetSession.host_start()
				next(3)
		3:
			if world_ready():
				get_tree().get_first_node_in_group("round").hide_s = 3.0
				next(4)
		4:
			var rm := get_tree().get_first_node_in_group("round")
			if rm.state == rm.S.HUNT:
				var w := get_tree().get_first_node_in_group("world")
				var h: Node3D = w.get_node("Player")
				h.test_drive = true
				h.global_position = w.get_node("Player2").global_position + Vector3(3, 0.2, 0)   # close enough to hear and be heard
				next(5)
		5:
			if t > 1.0:
				_speak()                            # the hunter speaks: a growl for the hider
				if sent >= 100 or t > 5.0:
					next(6)
		6:
			if t > 1.5:
				ok(chitter >= 3, "host (hunter): perceives the hider's chitter events (%d)" % chitter)
				ok(chitter_codes.length() >= 16, "host (hunter): the events carry codes only (%d codes)" % chitter_codes.length())
				ok(VoiceChat._rx.is_empty(), "host (hunter): never received a hider's voice")
				_finish()

func _client() -> void:
	match step:
		0:
			NetSession.from_menu = true
			NetSession.round_flag = true
			NetSession.random_hunter = false
			NetSession.join_game("127.0.0.1", port)
			next(1)
		1:
			if NetSession.connected:
				get_tree().change_scene_to_file(NetSession.LOBBY_SCENE)
				next(2)
		2:
			if scene_name() == "Lobby" and NetSession.terrain_seed == 1:
				NetSession.set_ready(true)
				next(3)
		3:
			if world_ready():
				next(4)
		4:
			var rm := get_tree().get_first_node_in_group("round")
			if rm.state == rm.S.HUNT:
				next(5)
		5:
			if t > 1.0:
				_speak()                            # the hider speaks: chitter for the hunter
				if sent >= 100 or t > 5.0:
					next(6)
		6:
			if t > 1.5:
				ok(VoiceChat._rx.has(1), "guest (hider): received the hunter's voice")
				var rx: Dictionary = VoiceChat._rx.get(1, {})
				ok(rx.get("player") != null and rx["player"].stream is AudioStreamGenerator, "guest (hider): it plays through a positioned voice player")
				ok(not VoiceChat._rx.has(2), "guest (hider): hears nothing of itself")
				_finish()
