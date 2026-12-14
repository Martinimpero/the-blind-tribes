extends Node
## The AI hunter and a hider in a narrow dug tunnel: it must notice that what it hears is only reachable through a narrow passage,
## and use the same tools a human hunter has (stomp collapse, pursuit dig) or intercept at an exit, using only what it hears.
## Run: godot --headless --path . res://tests/ai_tunnel_test.tscn
var t := 0.0
var step := 0
var failed := 0
var pl: Node3D
var pred: Node3D
var cave: Node
var ts: Node
var rm: Node
var saw_rampage := false
var saw_stomp := false
var dig_t := 0.0
var closest := 999.0
var narrow_seen := false
var exits_found := -1

func ok(c: bool, m: String) -> void:
	if not c:
		failed += 1
	print("AITUNNEL %s: %s" % ["ok  " if c else "FAIL", m])

func _solid(p: Vector3) -> bool:
	return cave.volume.sample(cave._local(p)) > 0.3

func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		cave = get_tree().get_first_node_in_group("cave")
		ts = get_tree().get_first_node_in_group("terrain_sync")
		pred = get_tree().get_first_node_in_group("predator")
		rm = get_tree().get_first_node_in_group("round")
		return
	if pred == null or cave == null or ts == null or rm == null:
		return
	match step:
		0:
			if t < 1.5:
				return
			var best_dir := Vector3.ZERO
			var rc := Vector3.ZERO
			var rr := 0.0
			for ri in range(1, cave.generator.rooms.size()):
				var rm0: Dictionary = cave.generator.rooms[ri]
				if String(rm0["kind"]) == "refuge":
					continue
				var c := Vector3(rm0["pos"].x, 0.0, rm0["pos"].z)
				for k in 24:
					var a := TAU * float(k) / 24.0
					var d := Vector3(cos(a), 0.0, sin(a))
					var good := true
					for m in [float(rm0["r"]) + 1.0, float(rm0["r"]) + 3.0, float(rm0["r"]) + 5.0, float(rm0["r"]) + 8.0]:
						if not _solid(c + d * m + Vector3(0, 0.5, 0)):
							good = false
					if good:
						best_dir = d
						rc = c
						rr = float(rm0["r"])
						break
				if best_dir != Vector3.ZERO:
					break
			ok(best_dir != Vector3.ZERO, "found a room with solid rock behind a wall")
			var a_w := rc + best_dir * (rr + 0.3) + Vector3(0, 0.5, 0)
			var b_w := rc + best_dir * (rr + 9.0) + Vector3(0, 0.5, 0)
			ts.request_dig("capsule", cave._local(a_w), cave._local(b_w), 0.55, 2)
			pl.set_role("hider")
			pl.global_position = rc + best_dir * (rr + 7.5) + Vector3(0, 0.05, 0)
			pred.global_position = rc + best_dir * (rr - 1.0)
			rm.state = rm.S.HUNT
			rm._hold(false)
			SensoryBus._trail.append({"pos": rc + best_dir * (rr + 5.0), "t": SensoryBus.now() - 5.0})
			step = 1
			t = 0.0
		1:
			dig_t -= delta
			if dig_t <= 0.0:
				dig_t = 0.5
				SensoryBus.emit_preset("hider_burst", pl.global_position + Vector3.UP * 0.4, pl.entity_id)
			if pred._rampage_left > 0.0:
				saw_rampage = true
			if pred._stomp_pause_left > 0.0:
				saw_stomp = true
			if pred._narrow:
				narrow_seen = true
			closest = minf(closest, pred.global_position.distance_to(pl.global_position))
			if t > 50.0 or pl.dead or closest < 2.0:
				ok(narrow_seen, "the AI recognised that the sound it follows is only reachable through a narrow passage")
				ok(saw_rampage or saw_stomp, "it used a tunnel tool (pursuit dig %s, stomp %s)" % [str(saw_rampage), str(saw_stomp)])
				ok(closest < 3.0 or pl.dead, "it reached the hider (closest %.1f m, caught %s)" % [closest, str(pl.dead)])
				var exits: Array = cave.narrow_exits(pl.global_position, pred.global_position)
				ok(exits.size() >= 1, "it can name the exit of the narrow passage (%d exit(s) found)" % exits.size())
				print("AITUNNEL DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)

func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())
