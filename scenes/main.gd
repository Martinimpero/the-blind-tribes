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
		cave.name = "Cave"
		add_child(cave)
	else:
		cave = CaveScript.new()
		cave.name = "Cave"
		add_child(cave)  # builds geometry, tremor data, markers in _ready
		TremorGraph.load_from_cave(cave)

	_cave = cave
	if cave.has_method("is_terrain"):
		# Terrain edits travel through TerrainSync (host authoritative). There is no digging input yet:
		# the plumbing is ready and tested, the mechanic itself is milestone M4.
		var ts := TerrainSync.new()
		ts.name = "TerrainSync"
		ts.add_to_group("terrain_sync")
		add_child(ts)
		ts.adopt(cave.terrain, cave.world_seed)
		ts.reach_check = func(peer: int, center: Vector3) -> bool:
			var who: Node = SensoryBus.entities.get(1 if peer == 1 else 2)
			return who != null and is_instance_valid(who) and who.global_position.distance_to(cave._world(center)) <= 4.0
	# Player 1 is the host's, player 2 the client's. Solo play has only player 1; a client
	# builds both at once, the host adds player 2 when the client connects (NetSync).
	var is_client := NetSession.mode == "client"
	var player: CharacterBody3D = _make_player("Player", 1, not is_client)
	if is_client:
		_make_player("Player2", 2, true)
		player = get_node("Player2")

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

	var chamber: CanvasLayer = StartChamber.new()
	chamber.player = player
	chamber.cave = cave
	add_child(chamber)

	var ui: CanvasLayer = SessionUI.new()
	ui.chamber = chamber
	add_child(ui)

	if NetSession.sim_mode:
		var bot := Node.new()
		bot.set_script(load("res://scripts/sim_bot.gd"))
		add_child(bot)
	if NetSession.test_mode:
		var drv := Node.new()
		drv.set_script(load("res://scripts/net_test_driver.gd"))
		add_child(drv)
	_spawn_test_emitters(cave)
	if NetSession.sim_mode and NetSession.mode == "solo":
		spawn_second_player()   # quick single-process bot run: the second player just stands there
	if NetSession.is_host() and NetSession.has_remote_peer():
		spawn_second_player()   # the guest was already connected (lobby): its player appears now
	_label_landmarks(cave)
	_print_route_lengths(cave)

func _make_player(node_name: String, id: int, local: bool) -> CharacterBody3D:
	var p: CharacterBody3D = PlayerScript.new()
	p.name = node_name
	p.is_local = local
	p.fixed_id = id
	add_child(p)
	p.global_position = (_cave.get_node("spawn_%d" % id) as Node3D).global_position + Vector3.UP * 0.05
	return p

## Host: the guest left; its player disappears and the session goes on with the host alone.
func remove_second_player() -> void:
	if has_node("Player2"):
		var p := get_node("Player2")
		p.remove_from_group("players")
		p.queue_free()

## Host: the client joined, so its player (a puppet moved by the client's packets) appears.
func spawn_second_player() -> void:
	if not has_node("Player2"):
		_make_player("Player2", 2, false)
		print("NET: player 2 joined")

func _spawn_test_emitters(cave: Node3D) -> void:
	if not cave.SIMPLE_MAP:
		_spawn_predator(cave)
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
	_spawn_ambient(cave)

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
	# Test-only marked exit (C3): AMBIENT beacon hum, debug builds only.
	if OS.is_debug_build():
		var beacon: Node3D = AmbientEmitter.new()
		beacon.preset = "ambient_beacon"
		add_child(beacon)
		beacon.global_position = (cave.get_node("test_exit") as Node3D).global_position + Vector3.UP * 0.3

## Dev labels on the fixed landmarks (F3 toggles; hidden by walls like everything else).
func _label_landmarks(cave: Node3D) -> void:
	var spots := {
		"drip": "DRIP (ambient)", "stream_sound": "STREAM (ambient)",
		"test_exit": "BEACON (test exit)", "deposit": "START CHAMBER / DEPOSIT",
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
