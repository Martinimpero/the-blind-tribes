extends Node
## Host/join over ENet (Spec L). Solo testing is simply a host with no client:
## Godot's default offline multiplayer peer reports is_server() == true, so there is one code path.
##
## Command line (after `--`):  --host   --join=IP   --latency=MS (simulated round trip)
##                             --port=N --net-test (scripted two-instance test, see net_test_driver.gd)

const DEFAULT_PORT := 24680

signal session_started(is_host: bool)
signal joined          # client: connected to the host
signal peer_joined(id: int)  # host: a client connected

var mode: String = "solo"     # solo | host | client
var connected: bool = false
var test_mode: bool = false
var bot_mode: bool = false   # a bot plays this peer's player, open-ended (play_coop.ps1 bot)
var terrain_seed: int = -1   # >= 0: play in a generated terrain cave (--terrain[=SEED]); both peers must match
var sim_mode: bool = false   # bots play a whole session (scripts/sim_bot.gd)

## Simulated round-trip latency in ms. Every outgoing message waits half of it (see `later`).
var simulated_latency_ms: int = 0

func _ready() -> void:
	multiplayer.connected_to_server.connect(func() -> void:
		connected = true
		joined.emit())
	multiplayer.server_disconnected.connect(func() -> void:
		print("NET: host disconnected")
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		mode = "solo"
		connected = false)
	multiplayer.connection_failed.connect(func() -> void:
		push_error("could not connect to the host")
		get_tree().quit(1))
	multiplayer.peer_connected.connect(func(id: int) -> void:
		if multiplayer.is_server():
			peer_joined.emit(id))
	var port := DEFAULT_PORT
	var join_ip := ""
	var host := false
	for a in OS.get_cmdline_user_args():
		if a == "--host":
			host = true
		elif a.begins_with("--join="):
			join_ip = a.trim_prefix("--join=")
		elif a.begins_with("--latency="):
			simulated_latency_ms = int(a.trim_prefix("--latency="))
		elif a.begins_with("--port="):
			port = int(a.trim_prefix("--port="))
		elif a == "--bot":
			bot_mode = true
			sim_mode = true
		elif a == "--sim":
			sim_mode = true
		elif a == "--terrain":
			terrain_seed = 1
		elif a.begins_with("--terrain="):
			terrain_seed = int(a.trim_prefix("--terrain="))
		elif a == "--net-test":
			test_mode = true
	if host:
		print("NET: hosting on port %d, simulated latency %d ms" % [port, simulated_latency_ms])
		host_game(port)
	elif join_ip != "":
		print("NET: joining %s:%d, simulated latency %d ms" % [join_ip, port, simulated_latency_ms])
		join_game(join_ip, port)

func is_host() -> bool:
	return multiplayer.is_server()

func host_game(port: int = DEFAULT_PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, 1)
	if err == OK:
		multiplayer.multiplayer_peer = peer
		mode = "host"
		session_started.emit(true)
	return err

func join_game(ip: String, port: int = DEFAULT_PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err == OK:
		multiplayer.multiplayer_peer = peer
		mode = "client"
		session_started.emit(false)
	return err

func has_remote_peer() -> bool:
	return multiplayer.multiplayer_peer != null and multiplayer.get_peers().size() > 0

## Runs `send` now, or after half the simulated round trip. All outgoing gameplay RPCs go
## through here, so the latency simulation covers every message in both directions.
func later(send: Callable) -> void:
	if simulated_latency_ms <= 0:
		send.call()
	else:
		get_tree().create_timer(simulated_latency_ms / 2000.0).timeout.connect(send)
