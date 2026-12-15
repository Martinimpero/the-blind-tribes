extends Node
## Round telemetry: the record's content, the first-detection rule, the file, and a real round (an AI hunter) writing one line.
## Run: godot --headless --path . res://tests/telemetry_test.tscn
const TMP := "user://telemetry_test/rounds.jsonl"
var failed := 0
var t := 0.0
var step := 0
var pl: Node3D
func ok(c: bool, m: String) -> void:
	print("TELEMETRY %s: %s" % ["ok  " if c else "FAIL", m])
	if not c:
		failed += 1
func _lines() -> Array:
	var out := []
	if FileAccess.file_exists(TMP):
		for l in FileAccess.get_file_as_string(TMP).split("\n", false):
			out.append(JSON.parse_string(l))
	return out
func _ready() -> void:
	Telemetry.path = TMP
	if FileAccess.file_exists(TMP):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
	# unit: a made-up round
	Telemetry.begin(3, 7, "Crossroads", 1, false, 20.0, 240.0, [2, 3])
	Telemetry.ability("hider", "screech")
	Telemetry.hunt_started()
	ok(Telemetry.is_undetected(2), "a hider starts undetected")
	Telemetry.detected(2, "screech")
	Telemetry.detected(2, "step")
	ok(not Telemetry.is_undetected(2), "detected once")
	Telemetry.ability("hunter", "stomp")
	Telemetry.ability("hunter", "stomp")
	Telemetry.outcome("strike_hit")
	Telemetry.outcome("strike_miss")
	Telemetry.outcome("strike_miss")
	Telemetry.caught(3)                 # caught without ever being detected
	var rec := Telemetry.end(true, 1, 2)
	ok(rec["result"] == "hunter" and rec["round"] == 3 and rec["theme"] == "Crossroads", "result, round and map are recorded")
	ok(rec["abilities"]["hider"]["screech"] == 1 and rec["abilities"]["hunter"]["stomp"] == 2, "ability use by role")
	ok(rec["outcomes"]["strike_miss"] == 2 and rec["outcomes"]["strike_hit"] == 1, "chase outcomes are counted")
	var h2: Dictionary = rec["hiders"][0]
	var h3: Dictionary = rec["hiders"][1]
	ok(h2["first_revealed_by"] == "screech", "the first thing that revealed a hider is kept (not the later step)")
	ok(h3["first_revealed_by"] == "strike" and h3["caught_s"] != null, "a hider caught while undetected was revealed by the strike")
	ok(rec["first_detection_s"] != null and rec["first_catch_s"] != null and rec["hunt_duration_s"] >= 0.0, "first detection, first catch and duration")
	var lines := _lines()
	ok(lines.size() == 1 and lines[0]["round"] == 3, "one line in the file")
	var text := FileAccess.get_file_as_string(TMP).to_lower()
	ok(not (text.contains("voice") or text.contains("chat") or text.contains("speech") or text.contains("audio")), "the record has nothing about voice")
	Telemetry.begin(4, 7, "", 0, true, 20.0, 240.0, [1])
	Telemetry.hunt_started()
	Telemetry.end(false, 0, 1)
	ok(_lines().size() == 2 and _lines()[1]["hunter_ai"] == true and _lines()[1]["result"] == "hiders", "rounds append, an AI-hunter round is marked")
	Telemetry.ability("hider", "screech")
	ok(Telemetry.last_record["abilities"]["hider"].is_empty(), "nothing is recorded between rounds")
	# a real round
	NetSession.round_flag = true
	NetSession.terrain_seed = 2
	add_child(load("res://scenes/main.tscn").instantiate())
func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		return
	var rm := get_tree().get_first_node_in_group("round")
	if rm == null or t < 2.5:
		return
	if step == 0:
		rm.hide_s = 0.1
		rm.t_left = 0.1
		step = 1
		t = 2.5
	elif step == 1 and rm.state == rm.S.HUNT and t > 3.2:
		var pred := get_tree().get_first_node_in_group("predator")
		pred.set_physics_process(false)
		pl.global_position = pred.global_position + Vector3(3, 0.1, 0)      # close: the hunter surely hears it
		SensoryBus.request_action(pl.entity_id, "screech")        # a hider's loud sound in the hunt
		step = 2
		t = 3.2
	elif step == 2 and t > 3.6:
		pl.health.catch_now()
		step = 3
	elif step == 3 and rm.state == rm.S.ENDED:
		var l := _lines()
		ok(l.size() == 3, "the round wrote a line (%d lines)" % l.size())
		if l.size() == 3:
			var r: Dictionary = l[2]
			ok(r["result"] == "hunter" and r["hunter_ai"] == true and r["total"] == 1 and r["caught"] == 1, "AI round: the hunter won, one of one caught")
			ok(r["abilities"]["hider"].get("screech", 0) == 1, "the screech was counted for the hider")
			ok(r["hiders"][0]["first_revealed_by"] == "screech", "the screech is what revealed the hider (%s)" % r["hiders"][0]["first_revealed_by"])
			ok(str(r["theme"]) != "" and r["hiders"][0]["caught_s"] != null, "map theme and catch time recorded")
			print("TELEMETRY record: ", JSON.stringify(r))
		Telemetry.path = "user://telemetry/rounds.jsonl"
		print("TELEMETRY DONE failed=%d" % failed)
		get_tree().quit(1 if failed > 0 else 0)
