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
signal peer_left(id: int)    # host: the client went away
signal host_lost             # client: the host went away (the session is over)
signal connect_failed        # client started from the menu: the host could not be reached
signal lobby_changed         # lobby state (ready flags, cave settings, who is here) changed

var mode: String = "solo"     # solo | host | client
var connected: bool = false
var test_mode: bool = false
var autoplay := ""                  # "host" or "join:IP": unattended smoke run of one short round (tools/smoke_exported.ps1)
var bot_mode: bool = false   # a bot plays this peer's player, open-ended (play_coop.ps1 bot)
var demo_level: bool = false   # the dev demo level (menu): every cave style, outlined, no creatures
var terrain_seed: int = -1   # >= 0: play in a generated terrain cave (--terrain[=SEED]); both peers must match
var sim_mode: bool = false   # bots play a whole session (scripts/sim_bot.gd)
## Lobby option (host decides, off by default): a hider who stays still for 30 s calls out by itself.
var still_call: bool = false
var material_lab: bool = false   # --material-lab: open the textured-terrain prototype instead of the menu
var tutorial: bool = false       # the guided solo run (menu: Tutorial): the audio-room round (no hunter, no clock) plus the TutorialGuide card
var audio_room: bool = false     # dev: --audio-room: a round with no hunter, everybody a hider, no timer (to test voices with yourself)
var voice_lab: bool = false      # --voice-lab: open the voice lab instead of the menu
var round_flag: bool = false   # the hide-and-seek round: set by the menu and by --round

## The hide-and-seek round is the game. The old food-run session only survives for the scripted tests, which start scenes directly.
func is_round() -> bool:
	return round_flag and not demo_level and not sim_mode and not test_mode

## Simulated round-trip latency in ms. Every outgoing message waits half of it (see `later`).
var simulated_latency_ms: int = 0

## Menu flow (M2): lobby between the menu and the game. Command-line flags keep the old
## direct path (no lobby) so the test scripts behave as before.
var from_menu: bool = false
var session_port: int = DEFAULT_PORT   # port of the current host or join
var last_message: String = ""          # shown on the menu after leaving a session
const MAX_PLAYERS := 4                 # one host plus up to three guests (1 hunter against 3 hiders)
var peer_slot := {1: 1}                # network peer id -> player slot (1 = host, 2..MAX_PLAYERS = guests in join order)
var ready_flags := {1: false}          # player slot -> ready
var random_hunter: bool = true         # human rounds: the hunter is drawn at random each round (tests switch it off: host first, then in turn)
var _hunter_bag: Array = []            # slots not yet drawn in this cycle: everybody hunts once before anyone hunts twice
var _last_hunter := 0
var _picked_round := 0
var round_no: int = 1                  # which round of the match this is; the hunter rotates through the players
var names := {}                        # player slot -> chosen name ("" or missing: "Player N")
var rounds_played: int = 0            # rounds this machine has played to the end (kept in user://profile.cfg): drives the coach tips
var my_name: String = ""               # this machine's chosen name, kept in user://profile.cfg
var scores := {}                       # player slot -> points over the match (PROVISIONAL scoring, see round_manager.gd)
## Loadout: each player brings two abilities for each role (Witch It style), chosen in the lobby or the menu and kept in profile.cfg.
## The host keeps everybody's (`loadouts`, slot -> {role: [a, b]}), shares it, and refuses abilities that were not brought.
const DEFAULT_LOADOUT := {"hider": ["screech", "decoy"], "hunter": ["stomp", "listen"]}
var my_loadout := DEFAULT_LOADOUT.duplicate(true)
var loadouts := {}
var in_game: bool = false              # the world scene is running
const MAIN_SCENE := "res://scenes/main.tscn"
const LOBBY_SCENE := "res://scenes/lobby.tscn"
const MENU_SCENE := "res://scenes/menu.tscn"

func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://profile.cfg") == OK:
		my_name = String(cfg.get_value("player", "name", ""))
		rounds_played = int(cfg.get_value("player", "rounds", 0))
		for r in ["hider", "hunter"]:
			my_loadout[r] = _clean_loadout(r, cfg.get_value("loadout", r, DEFAULT_LOADOUT[r]))
	multiplayer.connected_to_server.connect(func() -> void:
		connected = true
		if my_name != "":
			_s_name.rpc_id(1, my_name)
		_s_loadout.rpc_id(1, my_loadout)
		if peer_slot.size() < 2:
			peer_slot = {1: 1, multiplayer.get_unique_id(): 2}     # joined without a lobby (scripted runs): the first guest
		joined.emit())
	multiplayer.server_disconnected.connect(func() -> void:
		print("NET: host disconnected")
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		mode = "solo"
		connected = false
		host_lost.emit())
	multiplayer.connection_failed.connect(func() -> void:
		if from_menu:
			connect_failed.emit()
			return
		push_error("could not connect to the host")
		get_tree().quit(1))
	multiplayer.peer_connected.connect(func(id: int) -> void:
		if multiplayer.is_server():
			var slot := 2
			while slot in peer_slot.values():
				slot += 1
			peer_slot[id] = slot
			_reset_flags()
			peer_joined.emit(id)
			lobby_changed.emit()
			_broadcast_lobby())
	multiplayer.peer_disconnected.connect(func(id: int) -> void:
		if multiplayer.is_server():
			peer_left.emit(id)            # listeners can still look up the leaver's slot
			peer_slot.erase(id)
			_reset_flags()
			lobby_changed.emit()
			_broadcast_lobby())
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
		elif a == "--round":
			round_flag = true
		elif a == "--audio-room":
			audio_room = true
			round_flag = true
		elif a == "--voice-lab":
			voice_lab = true
		elif a == "--material-lab":
			material_lab = true
		elif a == "--net-test":
			test_mode = true
		elif a.begins_with("--autoplay="):
			autoplay = a.trim_prefix("--autoplay=")
	if voice_lab:
		get_tree().change_scene_to_file.call_deferred("res://scenes/voice_lab.tscn")
	elif material_lab:
		get_tree().change_scene_to_file.call_deferred("res://scenes/material_lab.tscn")
	if host:
		print("NET: hosting on port %d, simulated latency %d ms" % [port, simulated_latency_ms])
		host_game(port)
	elif join_ip != "":
		print("NET: joining %s:%d, simulated latency %d ms" % [join_ip, port, simulated_latency_ms])
		join_game(join_ip, port)

func is_host() -> bool:
	return multiplayer.is_server()

## Splits "192.168.1.5", "192.168.1.5:24680" or " host.name:2000 " into [address, port]. Empty address stays empty.
static func parse_address(text: String, default_port: int = DEFAULT_PORT) -> Array:
	var t := text.strip_edges()
	for pre in ["udp://", "enet://", "http://"]:
		if t.begins_with(pre):
			t = t.trim_prefix(pre)
	var port := default_port
	if t.count(":") == 1:
		var parts := t.split(":")
		t = parts[0].strip_edges()
		if parts[1].strip_edges().is_valid_int():
			var pv := int(parts[1].strip_edges())
			if pv >= 1024 and pv <= 65535:
				port = pv
	return [t, port]

## The addresses a friend on the same network (or VPN) can use to reach this machine.
static func local_addresses() -> Array[String]:
	var out: Array[String] = []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	return out

func host_game(port: int = DEFAULT_PORT) -> Error:
	session_port = port
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS - 1)
	if err == OK:
		multiplayer.multiplayer_peer = peer
		mode = "host"
		session_started.emit(true)
	return err

func join_game(ip: String, port: int = DEFAULT_PORT) -> Error:
	session_port = port
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err == OK:
		multiplayer.multiplayer_peer = peer
		mode = "client"
		session_started.emit(false)
	return err

# ---- lobby (menu flow) -----------------------------------------------------------------------

## Whether somebody is in the lobby besides the host.
func has_guest() -> bool:
	return multiplayer.is_server() and has_remote_peer()

## A usable two-ability pick for a role: only abilities of that role, no repeats, topped up from the defaults.
func _clean_loadout(role: String, picks) -> Array:
	var out: Array = []
	if picks is Array:
		for a in picks:
			if String(a) in SensoryBus.ROLE_ABILITIES[role] and not (String(a) in out) and out.size() < SensoryBus.LOADOUT_SIZE:
				out.append(String(a))
	for a in DEFAULT_LOADOUT[role]:
		if out.size() < SensoryBus.LOADOUT_SIZE and not (a in out):
			out.append(a)
	return out

## The two abilities a player brings in a role. Unknown players get the defaults (or this machine's own pick when it is the local one).
func loadout_for(slot: int, role: String) -> Array:
	if loadouts.has(slot):
		return _clean_loadout(role, (loadouts[slot] as Dictionary).get(role, []))
	if slot == my_slot() or slot <= 1 or not has_remote_peer():
		return _clean_loadout(role, my_loadout[role])
	return DEFAULT_LOADOUT[role]

func set_my_loadout(role: String, picks: Array) -> void:
	my_loadout[role] = _clean_loadout(role, picks)
	var cfg := ConfigFile.new()
	cfg.load("user://profile.cfg")
	cfg.set_value("loadout", role, my_loadout[role])
	cfg.save("user://profile.cfg")
	_publish_loadout()

func _publish_loadout() -> void:
	if multiplayer.is_server():
		loadouts[1] = my_loadout.duplicate(true)
		if has_remote_peer():
			_l_loadouts.rpc(loadouts)
	elif connected:
		_s_loadout.rpc_id(1, my_loadout)

@rpc("any_peer", "call_remote", "reliable")
func _s_loadout(l: Dictionary) -> void:
	if multiplayer.is_server():
		var slot := slot_of(multiplayer.get_remote_sender_id())
		if slot > 0:
			loadouts[slot] = {"hider": _clean_loadout("hider", l.get("hider", [])), "hunter": _clean_loadout("hunter", l.get("hunter", []))}
			_l_loadouts.rpc(loadouts)

@rpc("authority", "call_remote", "reliable")
func _l_loadouts(m: Dictionary) -> void:
	loadouts = m

## What to call a player: the chosen name, else "Player N".
func name_of(slot: int) -> String:
	var n := String(names.get(slot, ""))
	return n if n != "" else "Player %d" % slot

## One more round finished on this machine.
func note_round_played() -> void:
	rounds_played += 1
	var cfg := ConfigFile.new()
	cfg.load("user://profile.cfg")
	cfg.set_value("player", "rounds", rounds_played)
	cfg.save("user://profile.cfg")

## Choose this machine's name (kept for next time; the host tells everybody).
func set_my_name(n: String) -> void:
	n = n.strip_edges().substr(0, 14)
	my_name = n
	var cfg := ConfigFile.new()
	cfg.load("user://profile.cfg")
	cfg.set_value("player", "name", n)
	cfg.save("user://profile.cfg")
	if multiplayer.is_server():
		names[1] = n
		lobby_changed.emit()
		_broadcast_lobby()
	elif connected:
		_s_name.rpc_id(1, n)

@rpc("any_peer", "call_remote", "reliable")
func _s_name(n: String) -> void:
	if multiplayer.is_server():
		var slot := slot_of(multiplayer.get_remote_sender_id())
		if slot > 0:
			names[slot] = n.strip_edges().substr(0, 14)
		lobby_changed.emit()
		_broadcast_lobby()

func slot_of(peer_id: int) -> int:
	return int(peer_slot.get(peer_id, 0))

func my_slot() -> int:
	return slot_of(multiplayer.get_unique_id())

## The network peer that plays a player slot (0 if nobody does).
func peer_of_slot(slot: int) -> int:
	for p in peer_slot:
		if peer_slot[p] == slot:
			return int(p)
	return 0

## The slot that hunts in the current round (host side; picked once per round). With random_hunter every player takes exactly one
## turn per cycle in random order, and nobody hunts twice in a row across a cycle boundary.
func hunter_slot_for_round() -> int:
	var s := slots()
	if not random_hunter:
		return int(s[(round_no - 1) % s.size()])
	if _picked_round == round_no and _last_hunter in s:
		return _last_hunter
	_hunter_bag = _hunter_bag.filter(func(x) -> bool: return x in s)
	if _hunter_bag.is_empty():
		_hunter_bag = s.duplicate()
		_hunter_bag.shuffle()
		if _hunter_bag.size() > 1 and _hunter_bag[0] == _last_hunter:
			_hunter_bag.push_back(_hunter_bag.pop_front())
	_last_hunter = int(_hunter_bag.pop_front())
	_picked_round = round_no
	return _last_hunter

## Test helper: forget the hunter draw history.
func leave_to_menu_state_for_test() -> void:
	_hunter_bag = []
	_last_hunter = 0
	_picked_round = 0

## Host: a fresh match with the same players: scores back to zero, round 1, the hunter draw starts over.
func host_rematch() -> void:
	if not multiplayer.is_server():
		return
	scores = {}
	round_no = 0
	leave_to_menu_state_for_test()
	host_next_round()

## Host: start the next round of the match for everybody (the world is rebuilt, the terrain is fresh).
func host_next_round() -> void:
	if not multiplayer.is_server():
		return
	round_no += 1
	if has_remote_peer():
		_l_next.rpc(round_no, scores)
	_enter_game()

@rpc("authority", "call_remote", "reliable")
func _l_next(r: int, sc: Dictionary) -> void:
	round_no = r
	scores = sc
	_enter_game()

## Slots of everybody present, host first.
func slots() -> Array:
	var s: Array = peer_slot.values()
	s.sort()
	return s

func _reset_flags() -> void:
	ready_flags = {}
	for s in peer_slot.values():
		ready_flags[s] = false

## Any peer: my own ready flag. The host's own is set locally.
func set_ready(r: bool) -> void:
	if multiplayer.is_server():
		ready_flags[1] = r
		lobby_changed.emit()
		_broadcast_lobby()
	else:
		_s_ready.rpc_id(1, r)

@rpc("any_peer", "call_remote", "reliable")
func _s_ready(r: bool) -> void:
	if multiplayer.is_server():
		var slot := slot_of(multiplayer.get_remote_sender_id())
		if slot > 0:
			ready_flags[slot] = r
		lobby_changed.emit()
		_broadcast_lobby()

## Host: change the cave (seed >= 0 generated; -1 handcrafted developer map). Resets readiness.
func host_set_cave(seed_value: int) -> void:
	if not multiplayer.is_server():
		return
	terrain_seed = seed_value
	_reset_flags()
	lobby_changed.emit()
	_broadcast_lobby()

func _broadcast_lobby() -> void:
	if multiplayer.is_server() and has_remote_peer():
		_l_state.rpc(ready_flags, peer_slot, terrain_seed, names)

@rpc("authority", "call_remote", "reliable")
func _l_state(flags: Dictionary, slots_map: Dictionary, seed_value: int, names_map: Dictionary = {}) -> void:
	names = names_map
	ready_flags = flags
	peer_slot = slots_map
	terrain_seed = seed_value
	lobby_changed.emit()

## Host: everybody present is ready (a host alone only needs itself).
func can_start() -> bool:
	if not multiplayer.is_server():
		return false
	for s in peer_slot.values():
		if not ready_flags.get(s, false):
			return false
	return true

func host_start() -> void:
	if not can_start():
		return
	round_no = 1
	scores = {}
	_hunter_bag = []
	_last_hunter = 0
	_picked_round = 0
	if has_remote_peer():
		_l_start.rpc(terrain_seed)
	_enter_game()

@rpc("authority", "call_remote", "reliable")
func _l_start(seed_value: int) -> void:
	round_no = 1
	scores = {}
	terrain_seed = seed_value
	_enter_game()

func _enter_game() -> void:
	in_game = true
	if multiplayer.is_server():
		_publish_loadout()
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_SCENE)

## Host: after a session, both peers go back to the lobby (the connection stays).
func host_return_to_lobby() -> void:
	if not multiplayer.is_server():
		return
	if has_remote_peer():
		_l_back.rpc()
	_enter_lobby()

@rpc("authority", "call_remote", "reliable")
func _l_back() -> void:
	_enter_lobby()

func _enter_lobby() -> void:
	in_game = false
	_reset_flags()
	get_tree().paused = false
	get_tree().change_scene_to_file(LOBBY_SCENE)

## Leave whatever session this is (solo, host or client) and go to the start menu.
func leave_to_menu(message: String = "") -> void:
	var peer := multiplayer.multiplayer_peer
	if peer != null and not (peer is OfflineMultiplayerPeer):
		peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	mode = "solo"
	connected = false
	in_game = false
	from_menu = true
	peer_slot = {1: 1}
	ready_flags = {1: false}
	_hunter_bag = []
	_last_hunter = 0
	_picked_round = 0
	round_no = 1
	scores = {}
	last_message = message
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU_SCENE)

func has_remote_peer() -> bool:
	return multiplayer.multiplayer_peer != null and multiplayer.get_peers().size() > 0

## Runs `send` now, or after half the simulated round trip. All outgoing gameplay RPCs go
## through here, so the latency simulation covers every message in both directions.
func later(send: Callable) -> void:
	if simulated_latency_ms <= 0:
		send.call()
	else:
		get_tree().create_timer(simulated_latency_ms / 2000.0).timeout.connect(send)
