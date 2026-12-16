extends Node
## Loadouts (two abilities per role, Witch It style) and the hunter's tongue.
## Run: godot --headless --path . res://tests/loadout_tongue_test.tscn
const SE = preload("res://scripts/sensory_event.gd")
const PC = preload("res://scripts/player_controller.gd")
var failed := 0
var world: Node
var h: Node3D          # the local player (a hider here)
var v: Node3D          # the second player (the hunter here)
var step := 0
var t := 0.0
var roars := 0
var d0 := 0.0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("LOADOUT %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	world = load("res://scenes/main.tscn").instantiate()
	add_child(world)
	SensoryBus.event_received.connect(func(ev):
		if ev.type == SE.Type.GROWL and ev.variant == 1:
			roars += 1)

func _physics_process(delta: float) -> void:
	t += delta
	h = world.get_node_or_null("Player")
	if h == null:
		return
	if not world.has_node("Player2"):
		world.spawn_player_for_slot(2)
		return
	v = world.get_node("Player2")
	match step:
		0:
			if t > 1.0:
				# the pick is cleaned: only the role's own abilities, no repeats, always exactly two
				ok(NetSession._clean_loadout("hider", ["stomp", "decoy", "decoy", "burst", "hush"]) == ["decoy", "burst"], "a loadout keeps only the role's abilities, no repeats, two of them")
				ok(NetSession._clean_loadout("hunter", []).size() == 2 and NetSession._clean_loadout("hunter", ["tongue"]).size() == 2, "a short pick is topped up to two")
				ok("tongue" in SensoryBus.ROLE_ABILITIES["hunter"] and SensoryBus.ROLE_ABILITIES["hunter"].size() >= 5, "the hunter chooses from a pool that includes the tongue")
				ok(PC.HUNTER_BITE_SECONDS < PC.DIG_SECONDS, "the hunter bites through earth faster than a hider (%.1f s against %.1f s)" % [PC.HUNTER_BITE_SECONDS, PC.DIG_SECONDS])
				ok(PC.HUNTER_CLING_MULT > 1.0, "and climbs faster")
				h.set_role("hider")
				h.held = false
				h.test_drive = true
				v.set_role("hunter")
				v.held = false
				NetSession.loadouts[2] = {"hunter": ["stomp", "listen"], "hider": ["screech", "decoy"]}
				ok(v.abilities() == ["stomp", "listen"], "the hunter's bar holds exactly the two it brought")
				SensoryBus.request_action(2, "roar")
				ok(roars == 0, "an ability that was not brought cannot be used (the host refuses it)")
				NetSession.loadouts[2]["hunter"] = ["tongue", "stomp"]
				SensoryBus._ready_at.clear()
				SensoryBus.request_action(2, "roar")
				ok(roars == 0, "still refused with a different pick")
				# the hider 6 m ahead of the hunter, in line
				v.global_position = h.global_position + Vector3(0, 0, 6)
				v.look_at(Vector3(h.global_position.x, v.global_position.y, h.global_position.z), Vector3.UP)
				_next(1)
		1:
			if t > 0.6:
				d0 = h.global_position.distance_to(v.global_position)
				SensoryBus.request_action(2, "tongue")
				ok(h._reel_left <= 0.0, "a perfectly still hider 6 m away is not sensed, so the tongue finds nothing")
				SensoryBus._ready_at.clear()
				SensoryBus._busy_at[1] = SensoryBus.now()          # it digs (a sound the hunter can sense)
				SensoryBus.request_action(2, "tongue")
				ok(h._reel_left > 0.5, "the tongue sticks to a hider in line and reels it in (%.1f s)" % h._reel_left)
				_next(2)
		2:
			if t > 0.7:
				var d1 := h.global_position.distance_to(v.global_position)
				ok(d1 < d0 - 2.0, "the hider is pulled toward the hunter (%.1f m to %.1f m)" % [d0, d1])
				_next(3)
		3:
			if t > 0.2:
				_next(99)                                          # (awaits below: do not re-enter this step)
				# cover breaks the pull: a pillar appears between them
				SensoryBus._ready_at.clear()
				v.global_position = h.global_position + Vector3(0, 0, 5)
				v.look_at(Vector3(h.global_position.x, v.global_position.y, h.global_position.z), Vector3.UP)
				SensoryBus._busy_at[1] = SensoryBus.now()
				SensoryBus.request_action(2, "tongue")
				ok(h._reel_left > 0.5 and SensoryBus._reels.size() >= 1, "a fresh tongue sticks (reel running)")
				var wall := StaticBody3D.new()
				var cs := CollisionShape3D.new()
				var bx := BoxShape3D.new()
				bx.size = Vector3(4, 3, 0.4)
				cs.shape = bx
				wall.add_child(cs)
				world.add_child(wall)
				wall.global_position = (h.global_position + v.global_position) * 0.5 + Vector3(0, 1, 0)
				await get_tree().physics_frame
				await get_tree().physics_frame
				SensoryBus._tick_reels(0.1)
				ok(h._reel_left <= 0.0 and SensoryBus._reels.is_empty(), "something solid between them snaps the tongue: cover breaks the pull")
				wall.queue_free()
				_next(4)
		99:
			pass
		4:
			if t > 0.2:
				SensoryBus._ready_at.clear()
				h._reel_left = 0.0
				v.look_at(Vector3(v.global_position.x + 10.0, v.global_position.y, v.global_position.z), Vector3.UP)    # facing away
				SensoryBus.request_action(2, "tongue")
				ok(h._reel_left <= 0.0, "a tongue flicked the wrong way catches nothing")
				SensoryBus.request_action(2, "tongue")
				print("LOADOUT DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)

func _next(s: int) -> void:
	step = s
	t = 0.0
