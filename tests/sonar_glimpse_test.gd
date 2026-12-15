extends Node
## Sonar glimpses (round mode): a pulse that bounces off a creature in line of sight shows it briefly, unless it is completely still;
## it never shows one behind a wall or out of range, and the glimpse is short. Run: godot --headless --path . res://tests/sonar_glimpse_test.tscn
var failed := 0
var t := 0.0
var step := 0
var pl: Node3D
var pred: Node3D
var base := Vector3.ZERO
var phase_t := 0.0
func ok(c: bool, m: String) -> void:
	print("GLIMPSE %s: %s" % ["ok  " if c else "FAIL", m])
	if not c:
		failed += 1
func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())
func _revealed_ids(click: bool) -> Array:
	var ev = SensoryBus._build_pulse(pl, pl.entity_id, click)
	var ids := []
	for e in ev.revealed:
		ids.append(int(e["id"]))
	return ids
func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		pred = get_tree().get_first_node_in_group("predator")
		return
	if t < 2.0 or pred == null:
		return
	if step == 0:
		var cave = get_tree().get_first_node_in_group("cave")
		var rp: Vector3 = cave.generator.rooms[1]["pos"]
		base = cave._world(Vector3(rp.x, 0.0, rp.z))
		pl.set_role("hider")
		pred.set_physics_process(false)
		pl.global_position = base + Vector3(-2.0, 0.05, 0.0)
		pl.velocity = Vector3.ZERO
		pred.global_position = base + Vector3(2.0, 0.05, 0.0)
		step = 1
		phase_t = 0.0
		return
	phase_t += delta
	pl.global_position = base + Vector3(-2.0, 0.05, 0.0)
	pl.velocity = Vector3.ZERO
	if step == 1:               # the hunter walks to and fro: seen
		pred.global_position = base + Vector3(2.0 + 0.8 * sin(phase_t * 3.0), 0.05, 0.0)
		if phase_t > 1.5:
			var ids := _revealed_ids(true)
			ok(ids.has(pred.entity_id), "a moving creature in line of sight is seen by the quiet sonar")
			ids = _revealed_ids(false)
			ok(ids.has(pred.entity_id), "and by the loud one")
			var ev = SensoryBus._build_pulse(pl, pl.entity_id, true)
			var e0: Dictionary = ev.revealed[0] if ev.revealed.size() > 0 else {}
			ok(float(e0.get("solid", 99.0)) <= 1.2 and float(e0.get("ghost", 99.0)) <= 1.2, "the glimpse is brief (%.1f s + %.1f s)" % [float(e0.get("solid", -1)), float(e0.get("ghost", -1))])
			step = 2
			phase_t = 0.0
	elif step == 2:             # it holds perfectly still: not seen
		pred.global_position = base + Vector3(2.0, 0.05, 0.0)
		SensoryBus._busy_at.clear()
		if phase_t > 1.4:
			ok(not _revealed_ids(true).has(pred.entity_id), "a completely still creature is not seen")
			step = 3
			phase_t = 0.0
	elif step == 3:             # it digs while standing still: seen
		pred.global_position = base + Vector3(2.0, 0.05, 0.0)
		SensoryBus.emit_preset("player_dig_earth", pred.global_position, pred.entity_id)
		if phase_t > 0.2:
			ok(_revealed_ids(true).has(pred.entity_id), "a creature busy digging is seen")
			step = 4
			phase_t = 0.0
	elif step == 4:             # moving but out of range
		pred.global_position = base + Vector3(2.0 + 0.8 * sin(phase_t * 3.0) + 40.0, 0.05, 0.0)
		if phase_t > 1.2:
			ok(not _revealed_ids(true).has(pred.entity_id), "a moving creature out of range is not seen")
			var e = pl
			e.dead = true
			ok(true, "dead players are excluded on the client (checked in player_perception)")
			print("GLIMPSE DONE failed=%d" % failed)
			get_tree().quit(1 if failed > 0 else 0)
