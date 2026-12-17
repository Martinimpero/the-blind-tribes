extends Node3D
## Week 1 test scene: grey-box cave, one local player, the perception stack, and scripted
## emitters standing in for AI (kill-gate and Propagation tests). Everything is assembled
## here in code so the scene file stays trivial.
##
## Run solo (a host with no client). To test two peers later: NetSession.host_game()/join_game().

const CaveScript = preload("res://scripts/cave.gd")
const TerrainCaveScript = preload("res://terrain/terrain_cave.gd")
const PlayerScript = preload("res://scripts/player_controller.gd")
const PerceptionScript = preload("res://scripts/player_perception.gd")
const RendererScript = preload("res://scripts/perception_renderer.gd")
const HudScript = preload("res://scripts/hud.gd")
const DebugScript = preload("res://scripts/debug_overlay.gd")
const ScriptedEmitter = preload("res://scripts/scripted_emitter.gd")
const AmbientEmitter = preload("res://scripts/ambient_emitter.gd")
const CricketScript = preload("res://scripts/cricket.gd")
const Tuning = preload("res://resources/tuning.gd")
const SE = preload("res://scripts/sensory_event.gd")
const DevLabels = preload("res://scripts/dev_labels.gd")
const PreyBrain = preload("res://scripts/prey_brain.gd")
const PredatorBrain = preload("res://scripts/predator_brain.gd")
const StartChamber = preload("res://scripts/start_chamber.gd")
const SessionUI = preload("res://scripts/session_ui.gd")

var _cave: Node3D

func _ready() -> void:
	add_to_group("world")
	if NetSession.mode == "client" and not NetSession.connected:
		await NetSession.joined  # build the world once the host has accepted us
	SensoryBus.reset()
	NetSync.reset()
	NetSession.in_game = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.BLACK
	env.ambient_light_energy = 0.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var cave: Node3D
	if NetSession.terrain_seed >= 0:
		cave = TerrainCaveScript.new()
		cave.world_seed = NetSession.terrain_seed
		cave.demo = NetSession.demo_level
		cave.name = "Cave"
		add_child(cave)
	else:
		cave = CaveScript.new()
		cave.name = "Cave"
		add_child(cave)  # builds geometry, tremor data, markers in _ready
		TremorGraph.load_from_cave(cave)

	_cave = cave
	if cave.has_method("is_terrain") and DisplayServer.get_name() != "headless":
		var bed := Node.new()
		bed.set_script(load("res://scripts/ambient_bed.gd"))
		bed.name = "AmbientBed"
		add_child(bed)
		var warm_ms: float = load("res://scripts/sound_bank.gd").warm()    # no hitch when a sound first plays
		print("SOUNDBANK warmed in %.0f ms" % warm_ms)
	if cave.has_method("is_terrain"):
		# Terrain edits travel through TerrainSync (host authoritative). There is no digging input yet:
		# the plumbing is ready and tested, the mechanic itself is milestone M4.
		var ts := TerrainSync.new()
		ts.name = "TerrainSync"
		ts.add_to_group("terrain_sync")
		add_child(ts)
		ts.adopt(cave.terrain, cave.world_seed)
		if cave.has_method("pool_zones"):
			ts.protected_zones = cave.pool_zones()       # no digging into or under the pools
		ts.reach_check = func(peer: int, center: Vector3) -> bool:
			var who: Node = SensoryBus.entities.get(NetSession.slot_of(peer))
			return who != null and is_instance_valid(who) and who.global_position.distance_to(cave._world(center)) <= 4.0
	# Player 1 is the host's, player 2 the client's. Solo play has only player 1; a client
	# builds both at once, the host adds player 2 when the client connects (NetSync).
	var is_client := NetSession.mode == "client"
	var player: CharacterBody3D = _make_player("Player", 1, not is_client)
	if is_client:
		# a client builds every player of the session at once; its own is the local one
		var mine := NetSession.my_slot()
		for s in NetSession.slots():
			if s != 1:
				_make_player(_player_node_name(s), s, s == mine)
		player = get_node(_player_node_name(mine))

	var hud: Control = HudScript.new()
	hud.camera = player.camera
	var hud_layer := CanvasLayer.new()
	hud_layer.add_child(hud)
	add_child(hud_layer)

	var renderer: Node = RendererScript.new()
	add_child(renderer)
	renderer.setup(player.camera, cave, player)

	var perception: Node = PerceptionScript.new()
	perception.player = player
	perception.hud = hud
	perception.renderer = renderer
	add_child(perception)

	var dbg: CanvasLayer = DebugScript.new()
	dbg.player = player
	dbg.perception = perception
	dbg.cave = cave
	dbg.env = env
	add_child(dbg)

	var chamber: CanvasLayer
	if NetSession.is_round():
		chamber = RoundManager.new()      # the hide-and-seek round replaces the food session
		chamber.name = "RoundManager"
		chamber.cave = cave
		add_child(chamber)
	else:
		chamber = StartChamber.new()
		chamber.player = player
		chamber.cave = cave
		add_child(chamber)

	var ui: CanvasLayer = SessionUI.new()
	ui.chamber = chamber
	add_child(ui)

	MusicPlayer.ensure(get_tree()).set_mode("off" if NetSession.audio_room and not NetSession.tutorial else "match")
	if NetSession.tutorial:
		add_child(TutorialGuide.new())
	if NetSession.sim_mode:
		var bot := Node.new()
		bot.set_script(load("res://scripts/sim_bot.gd"))
		add_child(bot)
	if NetSession.test_mode:
		var drv := Node.new()
		drv.set_script(load("res://scripts/net_test_driver.gd"))
		add_child(drv)
	if NetSession.demo_level:
		_setup_demo(cave)       # no creatures, no ambient sound: just the player in the outlined level
	else:
		_spawn_test_emitters(cave)
	if NetSession.sim_mode and NetSession.mode == "solo":
		spawn_second_player()   # quick single-process bot run: the second player just stands there
	if NetSession.is_host() and NetSession.has_remote_peer():
		for s in NetSession.slots():
			if s != 1:
				spawn_player_for_slot(s)     # the guests were already connected (lobby): their players appear now
	if not NetSession.demo_level:
		_label_landmarks(cave)
		_print_route_lengths(cave)

## The dev demo level: one example of every cave style, outlined all the time. Keys 1 to 4 jump to a style's start
## chamber (classic, warren, caverns, galleries).
func _setup_demo(cave: Node3D) -> void:
	for r in cave.demo_regions:
		var l: Label3D = DevLabels.make("%s: start chamber" % r["name"], Color(0.9, 0.9, 0.5), 3.2)
		add_child(l)
		l.global_position = (r["start"] as Vector3) + Vector3(0, 3.2, 0)
	var hud := Label.new()
	hud.text = "DEMO LEVEL  -  keys 1 to 4: classic, warren, caverns, galleries  -  digging, jumping and clinging work as in the game"
	hud.position = Vector2(12, 96)
	hud.modulate = Color(1, 1, 1, 0.8)
	var layer := CanvasLayer.new()
	layer.add_child(hud)
	add_child(layer)
	set_process_unhandled_input(true)

func _unhandled_input(event: InputEvent) -> void:
	if not NetSession.demo_level or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k: int = (event as InputEventKey).physical_keycode - KEY_1
	if k < 0 or k > 3 or _cave == null or not has_node("Player"):
		return
	var r: Dictionary = _cave.demo_regions[k]
	var p: Node3D = get_node("Player")
	p.global_position = (r["start"] as Vector3) + Vector3(-1.2, 0.05, 0)
	p.velocity = Vector3.ZERO

static func _player_node_name(slot: int) -> String:
	return "Player" if slot == 1 else "Player%d" % slot

func _make_player(node_name: String, id: int, local: bool) -> CharacterBody3D:
	var p: CharacterBody3D = PlayerScript.new()
	p.name = node_name
	p.is_local = local
	p.fixed_id = id
	add_child(p)
	p.global_position = (_cave.get_node("spawn_%d" % mini(id, 2)) as Node3D).global_position + Vector3.UP * 0.05 + Vector3(0, 0, 1.2 * maxi(id - 2, 0))
	return p

## Host: the guest left; its player disappears and the session goes on with the host alone.
func remove_player_slot(slot: int) -> void:
	var n := _player_node_name(slot)
	if slot > 1 and has_node(n):
		var p := get_node(n)
		p.remove_from_group("players")
		p.queue_free()

func remove_second_player() -> void:
	remove_player_slot(2)

## Host: the client joined, so its player (a puppet moved by the client's packets) appears.
func spawn_player_for_slot(slot: int) -> void:
	if slot > 1 and not has_node(_player_node_name(slot)):
		_make_player(_player_node_name(slot), slot, false)
		print("NET: player %d joined" % slot)

func spawn_second_player() -> void:
	spawn_player_for_slot(2)

func _spawn_test_emitters(cave: Node3D) -> void:
	var human_hunter: bool = NetSession.is_round() and (NetSession.has_remote_peer() or NetSession.mode == "client")
	if not cave.SIMPLE_MAP and not human_hunter:
		_spawn_predator(cave)          # round mode with two players: the host is the hunter instead of the AI
	if NetSession.is_round():
		# Round mode: the predator is the hunter. No prey to hunt for food, no burrower yet; crickets and the water
		# stay as ambient noise that the hunter has to sort out.
		if not cave.SIMPLE_MAP and NetSession.mode != "client" and OS.get_environment("BT_NO_CRICKETS") == "":
			_spawn_crickets(cave)
		_spawn_ambient(cave)
		return
	# Prey: three live individuals (Spec H). The static yellow dummy exists only in the
	# simple test map, where it makes room for a live hunt plus a guaranteed target.
	for i in (2 if cave.SIMPLE_MAP else 3):
		var prey: Node3D = PreyBrain.new()
		prey.cave = cave
		prey.start_spot = i
		add_child(prey)
	if cave.SIMPLE_MAP:
		var dummy: Node3D = PreyBrain.new()
		dummy.cave = cave
		dummy.static_test = true
		dummy.static_pos = Vector3(6.0, 0.0, -4.0)
		dummy.marker_color = Color(1.0, 0.9, 0.1)
		add_child(dummy)
	if not cave.SIMPLE_MAP:
		var director := Node.new()
		director.set_script(load("res://scripts/prey_director.gd"))
		director.cave = cave
		director.name = "PreyDirector"
		add_child(director)
	if not cave.SIMPLE_MAP and NetSession.mode != "client" and OS.get_environment("BT_NO_CRICKETS") == "":    # the guest only hears the host's crickets; BT_NO_CRICKETS is a dev switch for A/B runs
		_spawn_crickets(cave)
	if not cave.SIMPLE_MAP and cave.has_method("is_terrain") and NetSession.mode != "client" and OS.get_environment("BT_NO_BURROWER") == "":
		_spawn_burrower(cave)     # host only: the guest gets its tunnels as terrain edits and hears it through events
	_spawn_ambient(cave)

## Crickets sit at random feeding spots (not the start chamber) and hop between them.
func _spawn_crickets(cave: Node3D) -> void:
	var T := Tuning.get_default() as Tuning
	var spots: Array = []
	for p in cave.marker_positions("feeding_spot"):
		if not cave.in_start_chamber(p):
			spots.append(p)
	if spots.is_empty():
		return
	var pool := spots.duplicate()
	var near: Vector3 = (cave.get_node("spawn_1") as Node3D).global_position
	pool.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_to(near) < b.distance_to(near))
	var rng := RandomNumberGenerator.new()    # not the global stream (see cricket.gd)
	rng.randomize()
	# the two nearest spots keep their place (so some crickets are heard early); the rest are shuffled
	for i in range(pool.size() - 1, 2, -1):
		var j := rng.randi_range(2, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	for i in mini(T.cricket_count, pool.size()):
		var c: Node3D = CricketScript.new()
		c.cave = cave
		c.spots = spots
		add_child(c)
		c.global_position = pool[i]

## The burrower starts inside the rock, away from the start chamber and from every open cave: the farthest of a few
## seeded candidates that lie in diggable rock.
func _spawn_burrower(cave: Node3D) -> void:
	var T := Tuning.get_default() as Tuning
	if T.burrower_count <= 0:
		return
	var vol: TerrainVolume = cave.volume
	var size := vol.size_m()
	var start: Vector3 = (cave.get_node("spawn_1") as Node3D).global_position
	var rng := RandomNumberGenerator.new()
	rng.seed = cave.world_seed * 7919 + 13
	var best := Vector3.INF
	var best_d := -1.0
	for i in 160:
		var lp := Vector3(rng.randf_range(4.0, size.x - 4.0), 3.0, rng.randf_range(4.0, size.z - 4.0))
		var w: Vector3 = cave._world(lp)
		w.y = 0.0
		var d := Vector2(w.x - start.x, w.z - start.z).length()
		if d < T.burrower_min_start_dist or d <= best_d:
			continue
		var ok := true
		for o in [Vector3.ZERO, Vector3(2, 0, 0), Vector3(-2, 0, 0), Vector3(0, 0, 2), Vector3(0, 0, -2), Vector3(0, 1, 0), Vector3(0, -0.5, 0)]:
			var q: Vector3 = lp + o
			var cx := roundi(q.x / vol.voxel)
			var cy := roundi(q.y / vol.voxel)
			var cz := roundi(q.z / vol.voxel)
			if vol.get_d(cx, cy, cz) < 0.5 or vol.hardness_at(cx, cy, cz) > 2:
				ok = false
				break
		if ok:
			best = w
			best_d = d
	if best_d < 0.0:
		print("BURROWER: no rock to start in on this seed, none spawned")
		return
	var b := Node3D.new()
	b.set_script(load("res://scripts/burrower.gd"))
	b.cave = cave
	b.sync = get_tree().get_first_node_in_group("terrain_sync")
	b.name = "Burrower"
	add_child(b)
	b.global_position = best
	print("BURROWER: starts at (%.1f, %.1f), %.1f m from the start" % [best.x, best.z, best_d])

func _spawn_predator(cave: Node3D) -> void:
	var pred: Node3D = PredatorBrain.new()
	pred.cave = cave
	add_child(pred)

func _spawn_ambient(cave: Node3D) -> void:
	# Ambient landmarks: drip at the junction, running stream in the gallery.
	var drip: Node3D = AmbientEmitter.new()
	drip.preset = "ambient_drip"
	add_child(drip)
	drip.global_position = (cave.get_node("drip") as Node3D).global_position + Vector3.UP * 1.5
	if cave.has_node("stream_sound"):
		var stream: Node3D = AmbientEmitter.new()
		stream.preset = "ambient_stream"
		add_child(stream)
		stream.global_position = (cave.get_node("stream_sound") as Node3D).global_position + Vector3.UP * 0.3
	if cave.has_method("water_depth_at"):
		for p in cave.pools:
			var lap: Node3D = AmbientEmitter.new()
			lap.preset = "ambient_lap"
			add_child(lap)
			lap.global_position = (p["pos"] as Vector3) + Vector3(0, 0.1, 0)
	if cave.get("ruins") != null:
		for rn in cave.ruins:
			var creak: Node3D = AmbientEmitter.new()
			creak.preset = "ambient_creak"
			add_child(creak)
			creak.global_position = (rn["pos"] as Vector3) + Vector3(0, 1.2, 0)
			_add_ruin_piece(rn)

## A real model standing at a ruin: a broken arch and a boulder. They are solid (a trimesh collider; the arch's doorway can be
## walked through) and drawn black and unshaded, so, like the rock itself, they exist only in the sensory pass: pulses outline
## them, the near field traces them, and the mask colours nothing. No conventional vision.
const RUIN_SCALE := 0.6
func _add_ruin_piece(rn: Dictionary) -> void:
	var ang: float = rn["angle"]
	var radial := Vector3(cos(ang), 0.0, sin(ang))
	var floor_y: float = (rn["pos"] as Vector3).y
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color(0, 0, 0)
	var yaw := atan2(-radial.x, -radial.z)
	for piece in [["ruin_arch", Vector3.ZERO, RUIN_SCALE, 0.0], ["rock_a", Vector3(1.0, 0, 0), 0.45, 0.9]]:
		var ps := load("res://assets/models/%s.glb" % piece[0]) as PackedScene
		if ps == null:
			continue
		var holder := StaticBody3D.new()
		holder.add_to_group("ruin_piece")
		add_child(holder)
		var inst: Node3D = ps.instantiate()
		holder.add_child(inst)
		var stack: Array = [inst]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			stack.append_array(n.get_children())
			if n is MeshInstance3D:
				var mi := n as MeshInstance3D
				mi.material_override = black
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var col := CollisionShape3D.new()
				col.shape = mi.mesh.create_trimesh_shape()
				col.transform = mi.transform
				holder.add_child(col)
		holder.scale = Vector3.ONE * float(piece[2])
		holder.rotation.y = yaw + float(piece[3])
		var side := Vector3(-radial.z, 0.0, radial.x)
		holder.global_position = Vector3(rn["pos"].x, floor_y, rn["pos"].z) - radial * 0.5 + side * (piece[1] as Vector3).x * 1.4

## Dev labels on the fixed landmarks (F3 toggles; hidden by walls like everything else).
func _label_landmarks(cave: Node3D) -> void:
	var spots := {
		"drip": "DRIP (ambient)", "stream_sound": "STREAM (ambient)",
		"deposit": "START CHAMBER / DEPOSIT",
		"hide_1": "HIDE CREVICE (crawl only)", "hide_2": "HIDE CREVICE (crawl only)",
	}
	for n in spots:
		if not cave.has_node(n):
			continue
		var l: Label3D = DevLabels.make(spots[n], Color(1.0, 0.85, 0.3), 0.0)
		cave.add_child(l)
		l.global_position = (cave.get_node(n) as Node3D).global_position + Vector3.UP * 0.8

func _print_route_lengths(cave: Node3D) -> void:
	if cave.has_method("is_terrain"):
		return
	if cave.SIMPLE_MAP:
		print("Simple test map (cave.gd SIMPLE_MAP)")
		return
	var start: Vector3 = (cave.get_node("spawn_1") as Node3D).global_position
	var arch_a := Vector3(4.0, 0.0, 4.5)     # gallery meets grotto
	var arch_b := Vector3(-8.0, 0.0, 4.5)    # soil tunnel meets grotto
	print("Tremor graph: %d nodes, %d edges" % [TremorGraph.node_count(), cave.tremor_edges.size()])
	print("Route A, start to grotto: %.1f m (spec ~35)" % float(cave.air_path(start, arch_a)["length"]))
	print("Route B, start to grotto west entrance: %.1f m (spec ~45)" % float(cave.air_path(start, arch_b)["length"]))
