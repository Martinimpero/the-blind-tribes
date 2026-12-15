extends Node
## Lightweight local round telemetry (host side only). One JSON line per finished round is appended to
## user://telemetry/rounds.jsonl (Windows: %APPDATA%\Godot\app_userdata\The Blind Tribes\telemetry\rounds.jsonl).
## It stays on this machine; players send the file themselves if they want to. Nothing leaves by itself.
## It records numbers and names only: how long the round lasted, who won, when each hider was first detected and by what, which
## abilities each role used, and chase outcomes. It never records voice or anything people say (docs/TELEMETRY.md).

var path := "user://telemetry/rounds.jsonl"
var enabled := true
var last_record: Dictionary = {}

var _active := false
var _r: Dictionary = {}
var _hunt_t0 := -1.0
var _hiders: Dictionary = {}          # slot -> {revealed_s, revealed_by, caught_s, hits}

func _on() -> bool:
	return enabled and _active and multiplayer.is_server()

func _since_hunt() -> float:
	return maxf(SensoryBus.now() - _hunt_t0, 0.0) if _hunt_t0 >= 0.0 else 0.0

## A round starts (host). `hider_slots`: the slots that hide.
func begin(round_no: int, map_seed: int, theme: String, hunter_slot: int, hunter_is_ai: bool, hide_s: float, hunt_s: float, hider_slots: Array) -> void:
	if not enabled or not multiplayer.is_server():
		return
	_active = true
	_hunt_t0 = -1.0
	last_record = {}
	_hiders.clear()
	for s in hider_slots:
		_hiders[int(s)] = {"revealed_s": -1.0, "revealed_by": "", "caught_s": -1.0}
	_r = {"round": round_no, "seed": map_seed, "theme": theme, "players": hider_slots.size() + (0 if hunter_is_ai else 1),
		"hunter_slot": hunter_slot, "hunter_ai": hunter_is_ai, "hide_s": hide_s, "hunt_s": hunt_s,
		"abilities": {"hider": {}, "hunter": {}}, "outcomes": {}}

func hunt_started() -> void:
	if _on():
		_hunt_t0 = SensoryBus.now()

## An ability or action used (SensoryBus counts them), by role ("hider" or "hunter").
func ability(role: String, action: String) -> void:
	if not _on():
		return
	var d: Dictionary = _r["abilities"][role if role == "hunter" else "hider"]
	d[action] = int(d.get(action, 0)) + 1

## The hunter learned where a hider is: only the first time per hider counts. `how`: the event type (SCREECH, STEP, CHITTER ...),
## "sonar_glimpse" (the hunter's pulse bounced off it) or "strike" (caught without having been detected).
func detected(slot: int, how: String) -> void:
	if not _on() or _hunt_t0 < 0.0 or not _hiders.has(slot):
		return
	var h: Dictionary = _hiders[slot]
	if float(h["revealed_s"]) >= 0.0:
		return
	h["revealed_s"] = snappedf(_since_hunt(), 0.1)
	h["revealed_by"] = how

## Chase and escape outcomes, counted by name: strike_hit, strike_miss, strike_caught, hit_taken, close_call_escape, decoy_followed.
func outcome(kind: String) -> void:
	if not _on():
		return
	var o: Dictionary = _r["outcomes"]
	o[kind] = int(o.get(kind, 0)) + 1

func is_undetected(slot: int) -> bool:
	return _on() and _hunt_t0 >= 0.0 and _hiders.has(slot) and float((_hiders[slot] as Dictionary)["revealed_s"]) < 0.0

func caught(slot: int) -> void:
	if not _on() or not _hiders.has(slot):
		return
	var h: Dictionary = _hiders[slot]
	if float(h["caught_s"]) < 0.0:
		h["caught_s"] = snappedf(_since_hunt(), 0.1)
		if float(h["revealed_s"]) < 0.0:
			h["revealed_s"] = h["caught_s"]
			h["revealed_by"] = "strike"

## The round is over. Builds the record, appends it to the file and returns it.
func end(hunter_won: bool, caught_n: int, total_n: int) -> Dictionary:
	if not _on():
		return {}
	var first_det := -1.0
	var first_catch := -1.0
	var hs := []
	for slot in _hiders:
		var h: Dictionary = _hiders[slot]
		var revealed := float(h["revealed_s"])
		var caught_s := float(h["caught_s"])
		if revealed >= 0.0 and (first_det < 0.0 or revealed < first_det):
			first_det = revealed
		if caught_s >= 0.0 and (first_catch < 0.0 or caught_s < first_catch):
			first_catch = caught_s
		hs.append({"slot": slot, "first_revealed_s": revealed if revealed >= 0.0 else null, "first_revealed_by": h["revealed_by"] if revealed >= 0.0 else "never",
			"caught_s": caught_s if caught_s >= 0.0 else null})
	_r["time"] = Time.get_datetime_string_from_system()
	_r["result"] = "hunter" if hunter_won else "hiders"
	_r["hunt_duration_s"] = snappedf(_since_hunt(), 0.1)
	_r["caught"] = caught_n
	_r["total"] = total_n
	_r["first_detection_s"] = first_det if first_det >= 0.0 else null
	_r["first_catch_s"] = first_catch if first_catch >= 0.0 else null
	_r["hiders"] = hs
	_active = false
	last_record = _r.duplicate(true)
	_write(last_record)
	return last_record

func _write(rec: Dictionary) -> void:
	var dir := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir)):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_line(JSON.stringify(rec))
	f.close()
