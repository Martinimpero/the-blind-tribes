extends Node
## Tunnel collapse: a stomp makes recently dug narrow tunnel sections creak (the warning), and 1.4 s later they fill with soft
## rubble, unless somebody is close; the rubble can be dug out at once. Run: godot --headless --path . res://tests/collapse_test.tscn
const SE = preload("res://scripts/sensory_event.gd")
var t := 0.0
var step := 0
var failed := 0
var pl: Node
var cave: Node
var ts: Node
var c0 := Vector3.ZERO
var tunnel_world := Vector3.ZERO
var cracks := 0
var collapses := 0
var warned := false

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("COLLAPSE %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())
	SensoryBus.event_received.connect(func(ev) -> void:
		if ev.type == SE.Type.AMBIENT and ev.variant == 2 and ev.source_id == 0 and ev.size_class == SE.Size.M:
			cracks += 1
		elif ev.type == SE.Type.STONE and ev.size_class == SE.Size.M and ev.source_id == 0:
			collapses += 1)

func _solid(p_world: Vector3) -> bool:
	return cave.volume.sample(cave._local(p_world)) > 0.3

func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		cave = get_tree().get_first_node_in_group("cave")
		ts = get_tree().get_first_node_in_group("terrain_sync")
		return
	match step:
		0:
			if t < 1.5:
				return
			var r0: Dictionary = cave.generator.rooms[0]
			c0 = Vector3(r0["pos"].x, 0.0, r0["pos"].z)
			var rr := float(r0["r"])
			var dir := Vector3.ZERO
			for k in 24:
				var a := TAU * float(k) / 24.0
				var d := Vector3(cos(a), 0.0, sin(a))
				var good := true
				for m in [rr + 1.0, rr + 3.0, rr + 5.0, rr + 7.0]:
					if not _solid(c0 + d * m + Vector3(0, 0.5, 0)):
						good = false
				if good:
					dir = d
					break
			ok(dir != Vector3.ZERO, "found a solid wall to dig a tunnel in")
			# a narrow tunnel like a hider's, straight into the wall, 5 to 8 m from the player
			var a_w := c0 + dir * (rr + 0.5) + Vector3(0, 0.5, 0)
			var b_w := c0 + dir * (rr + 8.0) + Vector3(0, 0.5, 0)
			ts.request_dig("capsule", cave._local(a_w), cave._local(b_w), 0.55, 2)
			tunnel_world = c0 + dir * (rr + 5.0)
			SensoryBus._trail.append({"pos": tunnel_world, "t": SensoryBus.now() - 10.0})
			ok(not _solid(tunnel_world + Vector3(0, 0.45, 0)), "the tunnel is open")
			# the 'hunter' (the player stands in for it) stomps from the chamber centre, 5 m from the tunnel section
			pl.global_position = c0 + Vector3(0, 0.05, 0)
			cracks = 0
			collapses = 0
			SensoryBus._collapse_tunnels(pl)
			step = 1
			t = 0.0
		1:
			if t > 0.5 and not warned:
				warned = true
				ok(cracks >= 1, "the tunnel creaks first (the warning: %d)" % cracks)
				ok(not _solid(tunnel_world + Vector3(0, 0.45, 0)), "nothing has fallen yet")
			if t > 2.2:
				ok(_solid(tunnel_world + Vector3(0, 0.45, 0)), "then it falls")
				ok(collapses >= 1, "with a rumble of rubble")
				var r: int = cave.terrain.dig_sphere(cave._local(tunnel_world + Vector3(0, 0.45, 0)), 0.55, 2)
				ok(r > 0, "and the rubble is soft: a hider's claws clear it (%d samples)" % r)
				# somebody stands next to a section: it must hold
				ts.request_dig("capsule", cave._local(tunnel_world + Vector3(0, 0.45, 0)), cave._local(tunnel_world + Vector3(0.5, 0.45, 0.2)), 0.8, 2)
				SensoryBus._trail.clear()
				SensoryBus._trail.append({"pos": tunnel_world, "t": SensoryBus.now() - 10.0})
				var open_before := not _solid(tunnel_world + Vector3(0, 0.45, 0))
				ok(open_before, "(re-opened for the safety check)")
				var far: Vector3 = tunnel_world + (c0 - tunnel_world).normalized() * 6.0
				pl.global_position = tunnel_world + Vector3(0, 0.05, 0) - (tunnel_world - c0).normalized() * 2.0     # 2 m from the section
				cracks = 0
				SensoryBus._collapse_tunnels(pl)                   # the stomper stands there too
				step = 2
				t = 0.0
		2:
			if t > 2.0:
				ok(cracks == 0, "no warning is even given beside a player (%d)" % cracks)
				ok(not _solid(tunnel_world + Vector3(0, 0.45, 0)), "a section next to a player does not fall")
				# a player walks up during the warning: it holds
				pl.global_position = c0 + Vector3(0, 0.05, 0)
				cracks = 0
				SensoryBus._collapse_tunnels(pl)
				step = 3
				t = 0.0
		3:
			if t > 0.4 and t < 0.6:
				pl.global_position = tunnel_world + Vector3(0, 0.05, 0) - (tunnel_world - c0).normalized() * 1.5
			if t > 2.2:
				ok(cracks >= 1, "the warning was given")
				ok(not _solid(tunnel_world + Vector3(0, 0.45, 0)), "a player who stepped close during the warning is not buried")
				print("COLLAPSE DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)
