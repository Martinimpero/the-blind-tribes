extends Node
## Headless regression tests. Run: ./tests/run_tests.ps1  (exit code 0 = pass).
## Each test builds its own creatures and places them in the start chamber (open floor
## in both maps); nothing depends on the live AI of the main scene.

const Tuning = preload("res://resources/tuning.gd")
const SE = preload("res://scripts/sensory_event.gd")
const Propagation = preload("res://scripts/propagation.gd")
const PreyBrain = preload("res://scripts/prey_brain.gd")
const FoodScript = preload("res://scripts/food.gd")
const PredatorBrain = preload("res://scripts/predator_brain.gd")
const DevLabels = preload("res://scripts/dev_labels.gd")

var main: Node
var cave: Node3D
var pl: CharacterBody3D
var rend: Node
var chamber: Node
var failures: Array[String] = []
var passed: int = 0

func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		passed += 1
		print("  ok    ", name)
	else:
		failures.append(name)
		print("  FAIL  ", name, "  ", detail)

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
	await get_tree().process_frame

func place_player(pos: Vector3, yaw: float = 0.0) -> void:
	pl.global_position = pos
	pl._prev_pos = pos
	pl._curr_pos = pos
	pl.rotation.y = yaw
	await frames(3)

func make_prey(pos: Vector3, static_test: bool = false) -> Node3D:
	var p: Node3D = PreyBrain.new()
	p.cave = cave
	p.static_test = static_test
	p.static_pos = pos
	main.add_child(p)
	p.global_position = pos
	return p

func step_event(mode: String, air: float, origin: Vector3) -> RefCounted:
	var ev = SE.new()
	ev.type = SE.Type.STEP
	ev.faction = SE.Faction.TRIBE
	ev.mode = mode
	ev.air_radius = air
	ev.origin = origin
	ev.source_id = pl.entity_id
	return ev

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(2)
	cave = main.get_node("Cave")
	pl = get_tree().get_first_node_in_group("players")
	pl.set_process_unhandled_input(false)
	for n in main.get_children():
		if n.get("_silhouettes") != null:
			rend = n
		if n.get("count") != null and n is CanvasLayer:
			chamber = n
	for p in get_tree().get_nodes_in_group("prey"):
		p.remove_from_group("prey")
		p.queue_free()
	for p in get_tree().get_nodes_in_group("predator"):
		p.remove_from_group("predator")
		p.queue_free()
	await frames(2)
	print("Running tests (map: %s)" % ("simple" if cave.SIMPLE_MAP else "full cave"))

	await test_propagation()
	await test_event_mode()
	await test_prey_reactions()
	await test_pounce()
	await test_food_and_deposit()
	await test_hide_timer()
	await test_hide_exit()
	await test_predator()
	await test_health()
	await test_pull()
	await test_refuge()
	await test_pulse_clear_and_colours()

	print("\n%d passed, %d failed" % [passed, failures.size()])
	for f in failures:
		print("  FAILED: ", f)
	get_tree().quit(1 if failures.size() > 0 else 0)

func test_propagation() -> void:
	print("Propagation")
	var ear := Vector3(6, 0.5, -22)
	var ev = step_event("walk", 8.0, Vector3(6, 0.0, -19))  # on the floor, 3 m away, open chamber
	var r: Dictionary = Propagation.evaluate(ev, ear, Vector3(6, 0.05, -22), 1.0, 1.0)
	check("floor-level sound in an open room is not occluded", not r["occluded"], str(r))
	check("... and has the straight-line strength 1 - 3/8", absf(float(r["s_air"]) - (1.0 - 3.0 / 8.0)) < 0.05, str(r["s_air"]))
	var ev2 = step_event("walk", 14.0, Vector3(13.5, 0.3, -22))  # inside solid rock beside the chamber
	var r2: Dictionary = Propagation.evaluate(ev2, ear, Vector3(6, 0.05, -22), 1.0, 1.0)
	check("sound behind a wall is flagged occluded", r2["occluded"], str(r2))

func test_event_mode() -> void:
	print("SensoryEvent")
	var ev = SensoryBus.emit_preset("player_run", Vector3(6, 0.05, -24), pl.entity_id)
	check("emit_preset sets mode from the preset", ev.mode == "run", ev.mode)
	var copy = SE.new()
	copy.fill(ev.to_dict())
	check("mode survives the network round trip", copy.mode == "run")
	var inj = SensoryBus.emit_preset("player_walk", Vector3(6, 0.05, -24), pl.entity_id, 1.5)
	check("injured walk is 9 m but keeps mode walk", is_equal_approx(inj.air_radius, 9.0) and inj.mode == "walk")

func test_prey_reactions() -> void:
	print("PreyBrain reactions")
	var prey := make_prey(Vector3(6, 0, -20))
	prey._enter(prey.S.UNAWARE)
	# walk, mid strength (s ~ 0.44): ALERT. Injury scaling must not turn it into a run (9 m).
	var walk = step_event("walk", 9.0, Vector3(6, 0.05, -23.5))
	SensoryBus.event_received.emit(walk)
	check("mid-strength walk (even injured, 9 m) only alerts", prey.state == prey.S.ALERT, str(prey.state))
	prey._enter(prey.S.UNAWARE)
	var run = step_event("run", 14.0, Vector3(6, 0.05, -23.5))
	SensoryBus.event_received.emit(run)
	check("mid-strength run makes it bolt", prey.state == prey.S.BOLT, str(prey.state))
	prey._enter(prey.S.UNAWARE)
	var creep = step_event("creep", 2.0, Vector3(6, 0.05, -21.6))
	SensoryBus.event_received.emit(creep)
	check("a creeping player nearby is ignored at mid strength or below", prey.state in [prey.S.UNAWARE, prey.S.ALERT], str(prey.state))
	prey.queue_free()
	await frames(1)

func test_pounce() -> void:
	print("Pounce")
	var bolting := make_prey(Vector3(3, 0, -24))
	bolting._enter(bolting.S.BOLT)
	check("a bolting prey cannot be pounced", not bolting.on_pounced(pl))
	var calm := make_prey(Vector3(9, 0, -24))
	calm._enter(calm.S.UNAWARE)
	check("a calm prey is killed and leaves food", calm.on_pounced(pl))
	await frames(2)
	check("... food object exists", get_tree().get_nodes_in_group("food").size() >= 1)
	for f in get_tree().get_nodes_in_group("food"):
		f.queue_free()
	bolting.queue_free()
	await frames(1)
	# Sweep: whole-body hit along the 3 m lunge, any distance along it, within 0.8 m sideways.
	var near := make_prey(Vector3(6.6, 0, -21.0), true)
	var far_side := make_prey(Vector3(7.6, 0, -21.0), true)  # 1.6 m off the line
	await place_player(Vector3(6, 0.05, -18.4), 0.0)  # facing -z
	pl._lunge_dir = Vector3(0, 0, -1)
	pl._lunge_from = pl.global_position
	pl._lunge_time = 0.4
	await frames(30)
	check("lunge hits prey 0.6 m off the line, 2.6 m along it", not is_instance_valid(near) or near.is_queued_for_deletion())
	check("lunge misses prey 1.6 m off the line", is_instance_valid(far_side) and not far_side.is_queued_for_deletion())
	for f in get_tree().get_nodes_in_group("food"):
		f.queue_free()
	if is_instance_valid(far_side):
		far_side.queue_free()
	await frames(2)

func test_food_and_deposit() -> void:
	print("Food and deposit")
	var before: int = chamber.count
	var f: Node3D = FoodScript.new()
	f.cave = cave
	main.add_child(f)
	f.global_position = (cave.get_node("deposit") as Node3D).global_position
	await frames(3)
	check("food inside the deposit area is counted once", chamber.count == before + 1, str(chamber.count))
	check("... and consumed", not is_instance_valid(f) or f.is_queued_for_deletion())

func test_hide_timer() -> void:
	print("Prey hide timer")
	var prey := make_prey(Vector3(6, 0, -20))
	prey._enter(prey.S.HIDE)
	prey._hid = true
	prey._timer = 10.0
	SensoryBus.event_received.emit(step_event("walk", 6.0, Vector3(6, 0.05, -22.0)))  # 2 m: mid
	check("a mid-strength sound does not reset the hide timer", is_equal_approx(prey._timer, 10.0), str(prey._timer))
	SensoryBus.event_received.emit(step_event("walk", 6.0, Vector3(6, 0.05, -20.5)))  # 0.5 m: close
	check("a close sound does", is_equal_approx(prey._timer, 0.0), str(prey._timer))
	prey.queue_free()
	await frames(1)

func test_hide_exit() -> void:
	print("Prey leaves hiding")
	var crevice: Vector3 = cave.marker_positions("hide_crevice")[0]
	var prey := make_prey(crevice)
	prey.global_position = crevice
	prey._enter(prey.S.HIDE)
	prey._hid = true
	for i in 60 * 27:
		prey._physics_process(1.0 / 60.0)
	check("after 27 s of silence it comes out (Unaware)", prey.state != prey.S.HIDE, str(prey.state))
	for i in 60 * 20:
		prey._physics_process(1.0 / 60.0)
	check("... and walks away from the crevice", prey.global_position.distance_to(crevice) > 2.5, str(prey.global_position.distance_to(crevice)))
	prey.queue_free()
	await frames(1)

func test_pulse_clear_and_colours() -> void:
	print("Pulses and marker colours")
	await place_player(Vector3(5, 0.05, -22), PI)
	var dummy := make_prey(Vector3(5, 0, -19.5), true)  # 2.5 m ahead (facing +z), open chamber
	dummy.marker_color = Color(1.0, 0.9, 0.1)
	await get_tree().create_timer(3.0).timeout  # let any click cooldown expire
	SensoryBus.request_action(pl.entity_id, "click")
	await frames(3)
	check("a click marks the creature", rend._silhouettes.size() == 1, str(rend._silhouettes.size()))
	if rend._silhouettes.size() == 0:
		return
	var first: Node = rend._silhouettes[0]["node"]
	DevLabels.on = false
	await frames(2)
	var tint: Color = (first as MeshInstance3D).material_override.get_shader_parameter("tint")
	check("outline is neutral outside dev mode", tint.is_equal_approx(rend.NEUTRAL), str(tint))
	DevLabels.on = true
	await frames(2)
	tint = (first as MeshInstance3D).material_override.get_shader_parameter("tint")
	check("outline takes the source colour in dev mode", tint.is_equal_approx(Color(1.0, 0.9, 0.1)), str(tint))
	SensoryBus._ready_at.erase("%d:click" % pl.entity_id)      # skip the quiet sonar's recharge
	SensoryBus.request_action(pl.entity_id, "click")
	await frames(3)
	check("a new click removes the old marker", not is_instance_valid(first) or first.is_queued_for_deletion())
	check("... and shows exactly one fresh marker", rend._silhouettes.size() == 1, str(rend._silhouettes.size()))
	dummy.queue_free()

# ---- predator ---------------------------------------------------------------

func make_predator(pos: Vector3) -> Node3D:
	var p: Node3D = PredatorBrain.new()
	p.cave = cave
	main.add_child(p)
	p.global_position = pos
	return p

func sim(p: Node3D, seconds: float) -> void:
	for i in int(seconds * 60.0):
		p._physics_process(1.0 / 60.0)

func tribe_event(type: int, origin: Vector3, air: float, exact: bool = true, mode: String = ""):
	var ev = SE.new()
	ev.type = type
	ev.faction = SE.Faction.TRIBE
	ev.origin = origin
	ev.air_radius = air
	ev.exact_position = exact
	ev.mode = mode
	ev.source_id = pl.entity_id
	return ev

func click_at(origin: Vector3):
	return tribe_event(SE.Type.CLICK, origin, 15.0)

func call_at(origin: Vector3):
	return tribe_event(SE.Type.CALL, origin, 40.0)

func reset_player() -> void:
	pl.health.reset()

func test_predator() -> void:
	print("PredatorBrain (scripted noise)")
	# Patrol walks its loop at 2 m/s and makes heavy steps.
	var steps := [0]
	var count_cb := func(ev): if ev.faction == SE.Faction.PREDATOR and ev.type == SE.Type.STEP: steps[0] += 1
	SensoryBus.event_received.connect(count_cb)
	var pa := make_predator(Vector3(13, 0, 4.5))
	pa._wp = 5
	var last := pa.global_position
	var travelled := 0.0
	for i in 600:
		pa._physics_process(1.0 / 60.0)
		travelled += pa.global_position.distance_to(last)
		last = pa.global_position
	check("patrol covers about 20 m in 10 s (2.0 m/s)", travelled > 18.0 and travelled < 21.0, str(travelled))
	check("... still Patrol, emitting heavy steps", pa.state == pa.S.PATROL and steps[0] >= 10, "%d steps" % steps[0])
	SensoryBus.event_received.disconnect(count_cb)
	pa.queue_free()

	# The sonar click is tribe-only: the predator never reacts to it.
	var pz := make_predator(Vector3(13, 0, -9))
	for i in 5:
		SensoryBus.event_received.emit(click_at(Vector3(13, 0, -8)))
	check("clicks are ignored by the predator (even 5 right next to it)", pz.state == pz.S.PATROL and pz.suspicion == 0.0, "%s %.1f" % [pz.state, pz.suspicion])
	pz.queue_free()

	# A call sends it to Investigate; two calls within 6 s reach Hunt (suspicion 2 each, threshold 4).
	var pb := make_predator(Vector3(13, 0, -9))
	SensoryBus.event_received.emit(call_at(Vector3(13, 0, -3)))
	check("a heard call sends it to Investigate", pb.state == pb.S.INVESTIGATE, str(pb.state))
	check("... with suspicion +2 and the exact target", is_equal_approx(pb.suspicion, 2.0) and pb.target.distance_to(Vector3(13, 0, -3)) < 0.1)
	sim(pb, 2.0)
	SensoryBus.event_received.emit(call_at(Vector3(13, 0, -3)))
	check("2 calls reach Hunt", pb.state == pb.S.HUNT and pb.suspicion >= 4.0, "%s %.1f" % [pb.state, pb.suspicion])
	pb.queue_free()

	# Suspicion: no decay for 10 s after the last gain, then -1 per 10 s.
	var pc := make_predator(Vector3(13, 0, -9))
	pc.suspicion = 3.0
	pc._last_gain = pc._t
	sim(pc, 5.0)
	check("no decay inside the 6 s delay", is_equal_approx(pc.suspicion, 3.0), str(pc.suspicion))
	sim(pc, 6.0)
	check("then -1 per 10 s (2.5 after 11 s)", absf(pc.suspicion - 2.5) < 0.15, str(pc.suspicion))
	sim(pc, 30.0)
	check("floors at 0", is_equal_approx(pc.suspicion, 0.0), str(pc.suspicion))
	pc.queue_free()

	# Run steps add 0.5 at most every 2 s; creatures' own events and prey are ignored.
	var pd := make_predator(Vector3(13, 0, -9))
	var run1 = tribe_event(SE.Type.STEP, Vector3(13, 0, -7), 14.0, false, "run")
	SensoryBus.event_received.emit(run1)
	SensoryBus.event_received.emit(run1)
	check("a heard run step adds 0.5, once per 2 s", is_equal_approx(pd.suspicion, 0.5), str(pd.suspicion))
	var prey_ev = tribe_event(SE.Type.STEP, Vector3(13, 0, -7), 14.0, false, "run")
	prey_ev.faction = SE.Faction.PREY
	var before: int = pd.state
	SensoryBus.event_received.emit(prey_ev)
	check("prey events are ignored", pd.state == before and is_equal_approx(pd.suspicion, 0.5))
	pd.queue_free()

	# Investigate: walk to the target, sniff 4 s, then Search; Search ends in Patrol after 20 s.
	var pe := make_predator(Vector3(13, 0, -9))
	SensoryBus.event_received.emit(tribe_event(SE.Type.STEP, Vector3(13, 0, -1), 20.0, true, "walk"))  # 8 m: moderate strength, Investigate not Hunt
	sim(pe, 3.0)
	check("it walks to the target at 3 m/s and sniffs", pe._sniffing, "pos %s" % pe.global_position)
	sim(pe, 4.2)
	check("after the sniff it searches", pe.state == pe.S.SEARCH, str(pe.state))
	sim(pe, 21.0)
	check("search times out into Patrol", pe.state == pe.S.PATROL, str(pe.state))
	pe.queue_free()

	# Hunt: loses track after 4 s of silence.
	var pf := make_predator(Vector3(13, 0, -9))
	pf._enter(pf.S.HUNT)
	pf.target = Vector3(13, 0, 0)
	pf._last_perceived = pf._t
	sim(pf, 3.5)
	check("still Hunt before 4 s without an event", pf.state == pf.S.HUNT, str(pf.state))
	sim(pf, 1.0)
	check("Search after 4 s without an event", pf.state == pf.S.SEARCH, str(pf.state))
	pf.queue_free()

	# Too big for crawlspaces: the route to the start chamber ends outside it.
	var route: Array = cave.path_points(Vector3(6, 0, -9), Vector3(6, 0, -22), true)
	var end: Vector3 = route[route.size() - 1] if route.size() > 0 else Vector3(6, 0, -22)
	check("... and the route is not empty (it goes as near as it can)", route.size() > 0)
	var in_chamber: bool = end.x > 2.0 and end.x < 10.0 and end.z < -18.0
	var in_tunnel: bool = end.x > 5.0 and end.x < 7.0 and end.z < -12.0
	check("the big-creature route to the start chamber stops outside it", not in_chamber and not in_tunnel, str(end))
	var pg := make_predator(Vector3(6, 0, -9))
	pg._enter(pg.S.HUNT)
	pg.target = Vector3(6, 0, -22)
	for i in 30:
		pg._last_perceived = pg._t
		sim(pg, 1.0)
	var pp: Vector3 = pg.global_position
	check("hunting a player inside the chamber it waits near the tunnel mouth", pp.z > -13.0 and pp.z < -6.0, str(pp))
	pg.queue_free()

	# Attack: 0.8 s telegraph, then a hit; then a 3 s pause; downed on the 2nd hit.
	await place_player(Vector3(13, 0.05, -4), 0.0)
	reset_player()
	var ph := make_predator(Vector3(13, 0, -2.9))  # 1.1 m south of the player
	ph._enter(ph.S.HUNT)
	ph.target = Vector3(13, 0, -4)
	var plants := [0]
	var plant_cb := func(ev): if ev.type == SE.Type.PLANT: plants[0] += 1
	SensoryBus.event_received.connect(plant_cb)
	ph._last_standing = ph._t
	var elapsed := 0.0
	var hit_time := -1.0
	var second_time := -1.0
	for i in 60 * 9:
		ph._last_perceived = ph._t
		ph._last_standing = ph._t
		ph._physics_process(1.0 / 60.0)
		elapsed += 1.0 / 60.0
		if hit_time < 0.0 and pl.hits == 1:
			hit_time = elapsed
		if second_time < 0.0 and pl.hits == 2:
			second_time = elapsed
	SensoryBus.event_received.disconnect(plant_cb)
	check("it telegraphs with a plant event first", plants[0] >= 1)
	check("first hit lands after the 0.8 s telegraph", hit_time >= 0.75 and hit_time < 1.1, str(hit_time))
	check("first hit injures the player", true if pl.hits >= 1 else false)
	check("second hit comes after the 3 s pause plus a new telegraph", second_time - hit_time >= 3.6 and second_time - hit_time < 4.4, str(second_time - hit_time))
	check("two hits put the player down", pl.downed and pl.injured)
	ph.queue_free()
	reset_player()

	# Facing is locked at the start of the telegraph: stepping away in time avoids the hit.
	var pi := make_predator(Vector3(13, 0, -2.9))
	pi._enter(pi.S.HUNT)
	pi.target = Vector3(13, 0, -4)
	pi._last_perceived = pi._t
	pi._last_standing = pi._t
	sim(pi, 0.3)
	check("it begins a telegraph at 1.1 m", pi.state == pi.S.ATTACK, str(pi.state))
	await place_player(Vector3(16.5, 0.05, -4), 0.0)
	pi._last_perceived = pi._t
	sim(pi, 0.7)
	check("a player who steps out of range in time is not hit", pl.hits == 0, str(pl.hits))
	pi.queue_free()
	reset_player()

	# C4: a downed player's distress is ignored while a standing player was heard in the last 6 s.
	var pj := make_predator(Vector3(13, 0, -9))
	SensoryBus.event_received.emit(call_at(Vector3(13, 0, -3)))
	pl.downed = true
	var distress = tribe_event(SE.Type.DISTRESS, Vector3(13, 0, -6), 20.0, false)
	SensoryBus.event_received.emit(distress)
	check("distress is ignored while a standing player was just heard (C4)", pj.target.distance_to(Vector3(13, 0, -3)) < 0.1, str(pj.target))
	sim(pj, 7.0)
	SensoryBus.event_received.emit(distress)
	check("... and used after 6 s without one", pj.target.distance_to(Vector3(13, 0, -6)) < 4.5, str(pj.target))
	pj.queue_free()
	reset_player()
	await frames(2)

# ---- health ------------------------------------------------------------------

func hsim(h: Node, seconds: float, hold_from: Node3D = null) -> void:
	for i in int(seconds * 60.0):
		if hold_from != null:
			h.rescue_hold(hold_from, 1.0 / 60.0)
		h._physics_process(1.0 / 60.0)

func test_health() -> void:
	print("Health (injury, downed, rescue)")
	reset_player()
	var h: Node = pl.health
	check("starts healthy", h.state == h.State.HEALTHY)

	# First hit: injured, food dropped, slower and noisier.
	var speed_before: float = pl._mode_speed()
	var f: Node3D = FoodScript.new()
	f.cave = cave
	main.add_child(f)
	f.global_position = pl.global_position
	pl.held_food = f
	f.carried_by = pl
	pl.carrying = true
	pl.take_hit(null)
	check("1st hit: Injured", h.state == h.State.INJURED and pl.injured)
	check("... food is dropped", not pl.carrying and f.carried_by == null)
	check("... speed x0.75", is_equal_approx(pl._mode_speed(), speed_before * 0.75), str(pl._mode_speed()))
	f.queue_free()

	# Healing needs 10 uninterrupted seconds inside the start chamber.
	await place_player(Vector3(30, 0.05, 6), 0.0)   # den, far from the chamber
	hsim(h, 12.0)
	check("resting outside the chamber does not heal", h.state == h.State.INJURED)
	await place_player(Vector3(6, 0.05, -22), 0.0)
	hsim(h, 9.0)
	check("9 s in the chamber is not enough", h.state == h.State.INJURED, str(h.rest_progress))
	hsim(h, 1.5)
	check("10 s in the chamber heals to Healthy", h.state == h.State.HEALTHY and not pl.injured and pl.hits == 0, h.state_name())
	pl.take_hit(null)
	hsim(h, 6.0)
	await place_player(Vector3(30, 0.05, 6), 0.0)
	hsim(h, 1.0)
	await place_player(Vector3(6, 0.05, -22), 0.0)
	check("leaving the chamber resets the rest timer", h.rest_progress < 1.0, str(h.rest_progress))
	reset_player()

	# Second hit: downed, distress every 1 s (air 20), bleed-out 60 s, then dead.
	var distress := [0]
	var cb := func(ev): if ev.type == SE.Type.DISTRESS: distress[0] += 1
	SensoryBus.event_received.connect(cb)
	pl.take_hit(null)
	pl.take_hit(null)
	check("2nd hit: Downed and cannot act", h.state == h.State.DOWNED and pl.downed and pl.incapacitated)
	hsim(h, 5.0)
	check("distress call about every 1 s while downed", distress[0] >= 5 and distress[0] <= 6, str(distress[0]))
	check("bleed-out counts down from 60 s", absf(h.bleed_left - 55.0) < 0.3, str(h.bleed_left))
	SensoryBus.event_received.disconnect(cb)
	hsim(h, 56.0)
	check("bleed-out ends in Dead", h.state == h.State.DEAD and pl.dead)
	reset_player()

	# A hit on a downed player kills instantly (C4).
	pl.take_hit(null)
	pl.take_hit(null)
	pl.take_hit(null)
	check("a hit on a downed player kills", h.state == h.State.DEAD)
	reset_player()

	# Rescue by a teammate (a second player instance).
	var mate: CharacterBody3D = load("res://scripts/player_controller.gd").new()
	mate.is_local = false
	main.add_child(mate)
	mate.global_position = Vector3(6, 0.05, -20)
	await place_player(Vector3(6.5, 0.05, -22), 0.0)
	pl.take_hit(null)
	pl.take_hit(null)
	hsim(h, 10.0)
	var bleed_before: float = h.bleed_left
	var revive_events := [0]
	var rcb := func(ev): if ev.type == SE.Type.REVIVE: revive_events[0] += 1
	SensoryBus.event_received.connect(rcb)
	mate.global_position = Vector3(6.5, 0.05, -20.5)  # 1.5 m: out of the 1.2 m reach
	hsim(h, 2.0, mate)
	check("no revive progress beyond 1.2 m", h.revive_progress == 0.0, str(h.revive_progress))
	mate.global_position = Vector3(6.5, 0.05, -21.2)  # 0.8 m
	hsim(h, 2.0, mate)
	check("holding interact within 1.2 m builds progress", absf(h.revive_progress - 2.0) < 0.1, str(h.revive_progress))
	hsim(h, 0.5)  # let go
	check("letting go resets the 4 s", h.revive_progress == 0.0)
	check("... and the bleed-out keeps running", h.bleed_left < bleed_before - 4.0, "%f vs %f" % [h.bleed_left, bleed_before])
	revive_events[0] = 0
	hsim(h, 3.8, mate)
	check("still Downed just under 4 s", h.state == h.State.DOWNED)
	hsim(h, 0.5, mate)
	check("4 s of holding revives to Injured", h.state == h.State.INJURED and not pl.downed and pl.hits == 1, h.state_name())
	check("... with revive sounds about every 0.5 s", revive_events[0] >= 6 and revive_events[0] <= 9, str(revive_events[0]))
	SensoryBus.event_received.disconnect(rcb)
	reset_player()

	# A hit on the rescuer cancels the rescue.
	pl.take_hit(null)
	pl.take_hit(null)
	hsim(h, 5.0)
	hsim(h, 2.0, mate)
	mate.rescuing = pl
	check("rescue in progress", h.revive_progress > 1.5)
	mate.take_hit(null)
	check("a hit on the rescuer cancels it", h.revive_progress == 0.0 and h.state == h.State.DOWNED and mate.rescuing == null)
	reset_player()
	mate.health.reset()

	# Session lost when both players are dead.
	chamber.won = false
	pl.health._die()
	await frames(2)
	check("one dead player does not end the session", not chamber.lost)
	mate.health._die()
	await frames(2)
	check("both dead: session lost", chamber.lost)
	chamber.lost = false
	reset_player()
	mate.health.reset()
	mate.queue_free()
	await frames(2)

# ---- pulling a carcass out of a dead end ---------------------------------------------------

func test_pull() -> void:
	print("Carcass pulling")
	reset_player()
	await place_player(Vector3(6, 0.05, -9), 0.0)   # open junction floor, facing -z
	var f: Node3D = FoodScript.new()
	f.cave = cave
	main.add_child(f)
	f.global_position = Vector3(6, 0.0, -9.5)        # 0.5 m in front
	pl.test_drive = true
	pl.test_crawl = true
	pl.test_interact = true
	pl.test_dir = Vector2(0, 1)                      # backward while holding interact
	for i in 90:
		await get_tree().physics_frame
	var z_player: float = pl.global_position.z
	check("crawling backward while holding interact drags the carcass along", f.global_position.z > -9.3 and absf(f.global_position.z - (z_player - 0.6)) < 0.25,
		"player z %.2f food z %.2f" % [z_player, f.global_position.z])
	pl.test_drive = false
	pl.test_crawl = false
	pl.test_interact = false
	pl.test_dir = Vector2.ZERO
	pl.crawling = false
	f.queue_free()
	await frames(2)

# ---- predator character and the start-chamber refuge --------------------------------------

func test_refuge() -> void:
	print("Quiet predator and chamber refuge")
	var T := Tuning.get_default() as Tuning
	check("predator footsteps are quiet (walk air <= 5 m, run air <= 8 m)", T.radii["predator_walk"].x <= 5.0 and T.radii["predator_run"].x <= 8.0)
	var growls := [0]
	var cb := func(ev): if ev.type == SE.Type.GROWL: growls[0] += 1
	SensoryBus.event_received.connect(cb)
	var p := make_predator(Vector3(6, 0, -10.5))
	p._enter(p.S.HUNT)
	check("entering Hunt makes no growl", growls[0] == 0)
	# Target inside the chamber, predator stuck outside: it gives up after 8 s.
	p.target = Vector3(6, 0, -22)
	p.has_target = true
	var gave_up := false
	for i in 12:
		p._last_perceived = p._t
		SensoryBus.event_received.emit(call_at(Vector3(6, 0, -22)))
		sim(p, 1.0)
		if p.state == p.S.SEARCH or p.state == p.S.PATROL:
			gave_up = true
			break
	check("stuck at the refuge, it gives up (Search/Patrol) instead of camping", gave_up, str(p.state))
	SensoryBus.event_received.emit(call_at(Vector3(6, 0, -22)))
	check("... and ignores noise from inside the chamber for a while", p.state != p.S.HUNT and p.state != p.S.INVESTIGATE, str(p.state))
	sim(p, 26.0)
	p.global_position = Vector3(6, 0, -10.5)
	SensoryBus.event_received.emit(call_at(Vector3(6, 0, -22)))
	check("... then reacts to it again", p.state == p.S.INVESTIGATE or p.state == p.S.HUNT, str(p.state))
	# A player inside the chamber cannot be hit, even next to the predator.
	reset_player()
	await place_player(Vector3(6, 0.05, -18.6), 0.0)
	p.global_position = Vector3(6, 0, -17.5)
	p._attack_dir = Vector3(0, 0, -1)
	p._lunge()
	check("a lunge never hits a player inside the chamber", pl.hits == 0, str(pl.hits))
	await place_player(Vector3(6, 0.05, -17.8), 0.0)
	p.global_position = Vector3(6, 0, -16.8)
	p._attack_dir = Vector3(0, 0, -1)
	p._lunge()
	check("... but does hit one just outside it", pl.hits == 1, str(pl.hits))
	SensoryBus.event_received.disconnect(cb)
	p.queue_free()
	reset_player()
