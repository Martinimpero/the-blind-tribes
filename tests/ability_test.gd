extends Node
## Countermeasures: the hider's screech overwhelms a hunter who can hear it; the hunter's stomp drops clingers and staggers
## hiders in range after a committed wind-up. Both have cooldowns, both give the user away, nobody uses the other role's ability.
## Run: godot --headless --path . res://tests/ability_test.tscn
const SE = preload("res://scripts/sensory_event.gd")
var failed := 0
var world: Node
var h: Node3D
var v: Node3D
var step := 0
var t := 0.0
var screeches := 0
var plants := 0
var stomps := 0
var v_noise := 0
var decoys := 0
var decoy_at := Vector3.ZERO
var bursts := 0
var roars := 0
var dangers := 0
var lands := 0
var trail_pts: Array = []

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("ABILITYTEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.my_loadout = NetSession.DEFAULT_LOADOUT.duplicate(true)      # not the picks saved in the player's own profile
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	world = load("res://scenes/main.tscn").instantiate()
	add_child(world)
	SensoryBus.event_received.connect(func(ev):
		if ev.type == SE.Type.SCREECH:
			screeches += 1
		elif ev.type == SE.Type.PLANT and ev.source_id == 1:
			plants += 1
		elif ev.type == SE.Type.STOMP:
			stomps += 1
		elif ev.type == SE.Type.STEP and ev.source_id == 2:
			v_noise += 1
		elif ev.type == SE.Type.TRIBE_CALL and ev.variant == 2:
			decoys += 1
			decoy_at = ev.origin
		elif ev.type == SE.Type.TRIBE_CALL and ev.variant == 1 and ev.source_id == 2:
			dangers += 1
		elif ev.type == SE.Type.DIG and ev.variant == 4:
			bursts += 1
		elif ev.type == SE.Type.GROWL and ev.variant == 1:
			roars += 1
		elif ev.type == SE.Type.LAND:
			lands += 1)
	SensoryBus.trail_shown.connect(func(pts): trail_pts = pts)

func _next(s: int) -> void:
	step = s
	t = 0.0

func _physics_process(delta: float) -> void:
	t += delta
	h = get_node_or_null("Player") if get_node_or_null("Player") != null else world.get_node_or_null("Player")
	if h == null:
		return
	if not world.has_node("Player2"):
		world.spawn_player_for_slot(2)
		return
	v = world.get_node("Player2")
	match step:
		0:
			if t > 1.0:
				h.set_role("hunter")
				h.held = false
				h.test_drive = true
				v.set_role("hider")
				v.global_position = h.global_position + Vector3(4, 0, 0)
				_next(1)
		1:
			if t > 0.3:
				SensoryBus.request_action(1, "screech")          # the hunter cannot screech
				ok(screeches == 0, "a hunter cannot use the hider's screech")
				SensoryBus.request_action(2, "screech")
				_next(2)
		2:
			if t > 0.2:
				ok(screeches == 1, "the hider's screech is a sensory event everybody can hear (gives it away)")
				ok(h.overload_left > 3.0, "a hunter who hears it is overwhelmed (%.1f s)" % h.overload_left)
				SensoryBus.request_action(2, "screech")          # inside the cooldown
				_next(3)
		3:
			if t > 0.3:
				ok(screeches == 1, "a second screech inside the cooldown is ignored")
				_next(4)
		4:
			if t > 3.6:
				ok(h.overload_left <= 0.0, "the overload wears off")
				# a hunter too far to hear it is unaffected: a fresh cooldown key by waiting is slow, so use another hider id
				SensoryBus._ready_at.clear()
				v.global_position = h.global_position + Vector3(300, 0, 0)
				SensoryBus.request_action(2, "screech")
				_next(5)
		5:
			if t > 0.3:
				ok(screeches == 2 and h.overload_left <= 0.0, "a hunter out of earshot is not affected")
				SensoryBus._ready_at.clear()
				v.global_position = h.global_position + Vector3(5, 0, 0)
				v.set_role("hider")
				_next(6)
		6:
			if t > 0.5:
				SensoryBus.request_action(2, "stomp")            # a hider cannot stomp
				ok(plants == 0, "a hider cannot use the hunter's stomp")
				h.test_ability = true                            # the real key path
				_next(7)
		7:
			if t > 0.2:
				ok(plants == 1, "the stomp starts with an audible wind-up (the planting thud)")
				ok(h._stomp_slow > 0.0, "the hunter is slowed while winding up")
				ok(stomps == 0 and v._stagger_left <= 0.0, "nothing happens before the wind-up ends")
				v.net_clinging = true                            # the hider is hanging on the wall
				_next(8)
		8:
			if t > 0.9:
				ok(stomps == 1, "the stomp lands after the wind-up and is a sensory event (the hunter gives itself away)")
				ok(v._stagger_left > 0.0, "a hider in range is staggered")
				ok(v_noise >= 1, "and makes an involuntary noise")
				h.ability_cd = 0.0
				h.test_ability = true                            # inside the host cooldown: no second stomp
				_next(9)
		9:
			if t > 1.2:
				ok(stomps == 1, "a second stomp inside the cooldown is ignored")
				SensoryBus._ready_at.clear()
				v.net_clinging = false
				v._stagger_left = 0.0
				v.global_position = h.global_position + Vector3(25, 0, 0)
				h.ability_cd = 0.0
				h.test_ability = true
				_next(10)
		10:
			if t > 1.2:
				ok(stomps == 2 and v._stagger_left <= 0.0, "a hider out of range is not affected")
				_next(11)
		11:
			# false call: a hider's call lands ahead of it, short of the first wall
			SensoryBus._ready_at.clear()
			v.global_position = h.global_position + Vector3(6, 0, 0)
			v.rotation = Vector3.ZERO
			SensoryBus.request_action(1, "decoy")
			ok(decoys == 0, "a hunter cannot make a false call")
			SensoryBus.request_action(2, "decoy")
			ok(decoys == 1, "a hider's false call is a call event")
			var dd := decoy_at.distance_to(v.global_position)
			ok(dd >= 1.4 and dd <= SensoryBus.DECOY_RANGE + 0.1, "it lands ahead of the hider, within range (%.1f m)" % dd)
			SensoryBus.request_action(2, "decoy")
			ok(decoys == 1, "and has a cooldown")
			ok(SensoryBus._walkers.size() == 1, "the false call spawns a scuttling decoy")
			var wp0: Vector3 = SensoryBus._walkers[0]["pos"]
			var steps0 := v_noise
			SensoryBus._tick_walkers(0.5)
			SensoryBus._tick_walkers(0.5)
			var wp1: Vector3 = SensoryBus._walkers[0]["pos"] if SensoryBus._walkers.size() > 0 else wp0
			ok(wp1.distance_to(wp0) > 0.8, "the decoy moves along the floor (%.1f m in 1 s)" % wp1.distance_to(wp0))
			ok(v_noise > steps0, "and makes footsteps as it goes")
			_next(12)
		12:
			# emergency burrow
			SensoryBus.request_action(2, "burst")
			ok(bursts == 1 and v._burst_left > 4.0, "the emergency burrow is a loud dig event and speeds the hider's digging (%.1f s)" % v._burst_left)
			SensoryBus.request_action(1, "burst")
			ok(bursts == 1, "a hunter cannot use it")
			_next(13)
		13:
			# roar
			SensoryBus.request_action(2, "roar")
			ok(roars == 0, "a hider cannot roar")
			v.global_position = h.global_position + Vector3(6, 0, 0)
			SensoryBus.request_action(1, "roar")
			ok(roars == 1, "the hunter's roar is heard (it gives the hunter away)")
			ok(dangers == 1 and v._stagger_left > 0.0, "a hider within 10 m blurts out a call and flinches")
			SensoryBus._ready_at.clear()
			v.global_position = h.global_position + Vector3(30, 0, 0)
			SensoryBus.request_action(1, "roar")
			ok(roars == 2 and dangers == 1, "a hider far away does not")
			_next(14)
		14:
			# listening to the ground
			h.listening_left = 0.0
			var k0: float = h.get_k_ground()
			SensoryBus.request_action(1, "listen")
			ok(h.listening_left > 3.0, "the hunter listens to the ground (%.1f s)" % h.listening_left)
			ok(h._mode_speed() == 0.0, "and cannot move while it does")
			ok(h.get_k_ground() > k0 * 1.5, "its ground sense is much sharper (%.2f -> %.2f)" % [k0, h.get_k_ground()])
			SensoryBus.request_action(2, "listen")
			ok(v.listening_left <= 0.0, "a hider cannot listen")
			h.listening_left = 0.0
			_next(15)
		15:
			# trail investigation: old digging near the hunter, slightly off; new digging and far digging are not shown
			SensoryBus._trail.clear()
			var base: Vector3 = h.global_position
			SensoryBus._trail.append({"pos": base + Vector3(5, 0, 0), "t": SensoryBus.now() - 30.0})
			SensoryBus._trail.append({"pos": base + Vector3(4, 0, 0), "t": SensoryBus.now() - 1.0})
			SensoryBus._trail.append({"pos": base + Vector3(40, 0, 0), "t": SensoryBus.now() - 30.0})
			SensoryBus.request_action(2, "trail")
			ok(trail_pts.is_empty(), "a hider cannot investigate trails")
			SensoryBus.request_action(1, "trail")
			ok(trail_pts.size() == 1, "the hunter sees only old digging within reach (%d marks)" % trail_pts.size())
			if trail_pts.size() == 1:
				var off: float = (trail_pts[0]["pos"] as Vector3).distance_to(base + Vector3(5, 0, 0))
				ok(off <= SensoryBus.TRAIL_JITTER * 1.5 and float(trail_pts[0]["age"]) > 29.0, "it is a trace of the past, shown slightly off (%.1f m, %.0f s old)" % [off, float(trail_pts[0]["age"])])
			_next(16)
		16:
			# a hard landing is heard; a small hop or a glide is not
			SensoryBus._ready_at.clear()
			h._was_air = true
			h._air_top_y = h.global_position.y + 0.5
			h._track_landing()
			ok(lands == 0, "a small drop makes no landing noise")
			h._was_air = true
			h._air_top_y = h.global_position.y + 3.0
			h._air_glided = true
			h._track_landing()
			ok(lands == 0, "a glide down is silent")
			h._was_air = true
			h._air_top_y = h.global_position.y + 3.0
			h._air_glided = false
			h._track_landing()
			ok(lands == 1, "a hard landing (a drop off a wall or ceiling) is heard and felt")
			print("ABILITYTEST DONE failed=%d" % failed)
			get_tree().quit(1 if failed > 0 else 0)
