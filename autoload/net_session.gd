extends Node
## Host/join over ENet (Spec L). Solo testing is simply a host with no client:
## Godot's default offline multiplayer peer reports is_server() == true, so there is one code path.

const DEFAULT_PORT := 24680

signal session_started(is_host: bool)

## Simulated round-trip latency for the Week 3 latency tests (not applied yet).
var simulated_latency_ms: int = 0

func is_host() -> bool:
	return multiplayer.is_server()

func host_game(port: int = DEFAULT_PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, 1)
	if err == OK:
		multiplayer.multiplayer_peer = peer
		session_started.emit(true)
	return err

func join_game(ip: String, port: int = DEFAULT_PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err == OK:
		multiplayer.multiplayer_peer = peer
		session_started.emit(false)
	return err
