extends Node
## Voice routing rules (who hears whom) and the chitter event the hunter perceives.
## Run: godot --headless --path . res://tests/voice_route_test.tscn
var failed := 0
var t := 0.0
var step := 0
var pl: Node3D
const SoundBank = preload("res://scripts/sound_bank.gd")
var pp = null
var events := []
func ok(c: bool, m: String) -> void:
	print("VOICEROUTE %s: %s" % ["ok  " if c else "FAIL", m])
	if not c:
		failed += 1
func _p(x: float, hunter := false, dead := false, held := false, hushed := false) -> Dictionary:
	return {"pos": Vector3(x, 0, 0), "dead": dead, "hunter": hunter, "held": held, "hushed": hushed}
func _ready() -> void:
	# pure routing
	var ps := {1: _p(0.0), 2: _p(10.0), 3: _p(40.0), 4: _p(5.0, true)}
	var r: Dictionary = VoiceChat.route(1, ps, true)
	ok(r["voice_to"] == [2], "a hider is heard by the hider within 25 m, not the one at 40 m, never the hunter")
	ok(r["chitter"] == true, "and the hunter perceives chitter")
	ps[3]["pos"] = Vector3(24.0, 0, 0)
	ok(VoiceChat.route(1, ps, true)["voice_to"] == [2, 3], "24 m is still in range")
	ps[2]["dead"] = true
	ok(VoiceChat.route(1, ps, true)["voice_to"] == [3], "a dead hider hears nothing")
	ok(VoiceChat.route(2, ps, true)["voice_to"] == [] and VoiceChat.route(2, ps, true)["chitter"] == false, "a dead hider cannot speak, and makes no chitter")
	ps[2]["dead"] = false
	ps[1]["hushed"] = true
	ok(VoiceChat.route(1, ps, true)["voice_to"] == [], "a hushed hider does not reach hiders at 10 m or 24 m")
	ps[2]["pos"] = Vector3(5.0, 0, 0)
	r = VoiceChat.route(1, ps, true)
	ok(r["voice_to"] == [2], "a hushed hider reaches only those within 6 m")
	ok(r["chitter"] == false, "and makes no chitter")
	ps[1]["hushed"] = false
	ps[2]["pos"] = Vector3(10.0, 0, 0)
	r = VoiceChat.route(4, ps, true)
	ok(r["voice_to"] == [1, 2, 3] or r["voice_to"] == [1, 2], "the hunter's growl goes to hiders in range only (%s)" % [r["voice_to"]])
	ok(r["chitter"] == false, "the hunter makes no chitter")
	ps[4]["held"] = true
	ok(VoiceChat.route(4, ps, true)["voice_to"] == [], "a hunter held back during the hiding period cannot speak")
	ok(VoiceChat.route(1, ps, false)["voice_to"] == [], "no voice outside a round")
	for who in [1, 2, 3]:
		ok(not (4 in VoiceChat.route(who, ps, true)["voice_to"]), "the hunter never receives hider %d's voice" % who)
	# in the world
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())
	SensoryBus.event_received.connect(func(ev) -> void: if ev.type == SensoryBus.SE.Type.CHITTER: events.append(ev))
func _loud(n: int) -> String:
	var s := ""
	for i in n:
		s += VoiceDsp.code_of(6, i % 4)
	return s
func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		return
	if t < 2.5:
		return
	if step == 0:
		pl.set_role("hider")
		pl.dead = false
		var codes := _loud(8)
		for i in 8:
			VoiceChat._host_route(1, i, codes.substr(i, 1), PackedByteArray())
		ok(events.size() == 1, "eight loud codes make one chitter event (%d)" % events.size())
		ok(events.size() == 1 and events[0].mode == codes, "the event carries the codes, nothing else of the voice")
		ok(events.size() == 1 and events[0].air_radius == 14.0 and events[0].ground_radius == 0.0, "chitter is heard in the air within 14 m")
		events.clear()
		for i in 8:
			VoiceChat._host_route(1, i, VoiceDsp.code_of(0, 0), PackedByteArray())
		ok(events.is_empty(), "silence makes no chitter")
		SensoryBus._hush[1] = {"until": SensoryBus.now() + 10.0, "anchor": pl.global_position}
		for i in 8:
			VoiceChat._host_route(1, i, VoiceDsp.code_of(6, 1), PackedByteArray())
		ok(events.is_empty(), "a hushed hider makes no chitter")
		SensoryBus._hush.erase(1)
		pl.dead = true
		for i in 8:
			VoiceChat._host_route(1, i, VoiceDsp.code_of(6, 1), PackedByteArray())
		ok(events.is_empty(), "a dead hider makes no chitter")
		pl.dead = false
		# the false call
		events.clear()
		SensoryBus.request_action(pl.entity_id, "decoy")
		ok(events.size() >= 1 and events[0].mode.length() == 8, "the false call makes made-up chitter (%d events)" % events.size())
		# who perceives it
		for n in get_tree().root.find_children("*", "Node", true, false):
			if n.has_method("_own_feedback") and n.get("last_results") != null:
				pp = n
				break
		ok(pp != null, "found the player's perception")
		step = 1
		t = 2.5
	elif step == 1 and pp != null:
		pl.set_role("hider")
		pp.last_results.clear()
		SensoryBus.emit_preset("hider_chitter", pl.global_position + Vector3(6, 0, 0), 99, 1.0, _loud(8))
		ok(pp.last_results.is_empty(), "another hider does not perceive chitter (it hears the real voice instead)")
		pl.set_role("hunter")
		pl.held = false
		pp.last_results.clear()
		SensoryBus.emit_preset("hider_chitter", pl.global_position + Vector3(6, 0, 0), 99, 1.0, _loud(8))
		var heard := false
		for r in pp.last_results:
			if r["name"] == "CHITTER":
				heard = true
		ok(heard, "the hunter perceives chitter within range")
		var snd = SoundBank.stream_for(events.back())
		ok(snd != null and snd.data.size() > 4000, "the chitter has a sound")
		print("VOICEROUTE DONE failed=%d" % failed)
		get_tree().quit(1 if failed > 0 else 0)
