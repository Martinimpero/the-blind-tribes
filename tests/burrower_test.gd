extends Node
## Solo headless test (M9): the burrower. Starts in rock away from the start chamber; hears only ground noise from the tribe
## (not a click or a call); tunnels towards it digging real terrain edits; hard rock, pools and the start chamber stop it;
## loses interest; surges and hits a player within reach once (telegraphed), then rests; the player can hear it coming.
## Run: godot --headless --path . res://tests/burrower_test.tscn
const Tuning = preload("res://resources/tuning.gd")
const SE = preload("res://scripts/sensory_event.gd")
var t := 0.0
var step := 0
var failed := 0
var cave: Node
var b: Node3D
var player: Node3D
var T
var sync: Node
var seen: Array = []
var tunnel_a: Vector3
var tunnel_b: Vector3

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("BURROWER %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = 1
	T = Tuning.get_default()
	SensoryBus.event_received.connect(func(ev) -> void:
		if ev.type == SE.Type.BURROW:
			seen.append(ev))
	add_child(load("res://scenes/main.tscn").instantiate())

func run_for(seconds: float, delta: float = 0.05) -> void:
	for i in int(seconds / delta):
		b._physics_process(delta)

func _physics_process(delta: float) -> void:
	t += delta
	if cave == null:
		cave = get_tree().get_first_node_in_group("cave")
		b = get_tree().get_first_node_in_group("burrower")
		player = SensoryBus.entities.get(1)
		sync = get_tree().get_first_node_in_group("terrain_sync")
		return
	if step == 0 and t > 2.0:
		ok(b != null, "a burrower exists in the cave")
		if b == null:
			print("BURROWER DONE failed=%d" % failed)
			get_tree().quit(1)
			return
		b.set_physics_process(false)         # the test drives it by hand
		var start: Vector3 = (cave.get_node("spawn_1") as Node3D).global_position
		ok(Vector2(b.global_position.x - start.x, b.global_position.z - start.z).length() >= T.burrower_min_start_dist, "it starts far from the start chamber")
		var lp: Vector3 = cave._local(b.global_position + Vector3.UP * 1.0)
		ok(cave.volume.sample(lp) > 0.0, "and inside the rock")
		ok(b.state == b.S.DORMANT, "it is dormant")
		# hearing: no click, no call; a run is felt only when close enough
		var here: Vector3 = b.global_position
		SensoryBus.emit_preset("click", here + Vector3(3, 0, 0), 1)
		ok(b.state == b.S.DORMANT, "a click is not felt (no tremor)")
		SensoryBus.emit_preset("call", here + Vector3(3, 0, 0), 1)
		ok(b.state == b.S.DORMANT, "a call is not felt")
		SensoryBus.emit_preset("player_run", here + Vector3(60, 0, 0), 1)
		ok(b.state == b.S.DORMANT, "a far run is not felt")
		SensoryBus.emit_preset("player_creep", here + Vector3(6, 0, 0), 1)
		ok(b.state == b.S.DORMANT, "a creeping step 6 m away is not felt")
		SensoryBus.emit_preset("player_run", here + Vector3(6, 0, 0), 1)
		ok(b.state == b.S.TUNNEL, "a run 6 m away is felt: it starts to tunnel")
		# tunnelling: find a direction it can go and give it a target 5 m that way
		b._enter(b.S.DORMANT)
		var dir := Vector3.ZERO
		for a in 12:
			var d := Vector3.RIGHT.rotated(Vector3.UP, a * TAU / 12.0)
			if b.can_enter(here + d * 1.2) and b.can_enter(here + d * 3.0) and b.can_enter(here + d * 5.0):
				dir = d
				break
		ok(dir != Vector3.ZERO, "there is some way to dig out of its start")
		b._pause_until = 0.0
		var edits0: int = sync.edit_log.size()
		var tgt := here + dir * 6.0
		SensoryBus.emit_preset("player_dig_rock", tgt, 1)
		ok(b.state == b.S.TUNNEL, "digging noise in the rock draws it")
		seen.clear()
		run_for(9.0)
		ok(b.global_position.distance_to(here) > 3.0, "it moved %.1f m towards the sound" % b.global_position.distance_to(here))
		ok(sync.edit_log.size() > edits0 + 2, "it dug real terrain edits (%d)" % (sync.edit_log.size() - edits0))
		var mid: Vector3 = here + dir * 2.0
		ok(cave.volume.sample(cave._local(mid + Vector3.UP * 1.0)) < 0.0, "the way behind it is open air now")
		ok(cave.volume.sample(cave._local(mid + Vector3.UP * 0.3)) < 0.0, "a tunnel with a floor at the cave's floor level")
		ok(seen.size() >= 3 and seen[0].faction == SE.Faction.PREDATOR and seen[0].ground_radius > 20.0, "it grinds loudly and shakes the ground (%d events)" % seen.size())
		tunnel_a = here
		tunnel_b = here + dir * 3.0
		# loses interest
		run_for(T.burrower_lose_s + 2.0)
		ok(b.state == b.S.DORMANT, "with no more tremor it goes dormant again")
		step = 1
		t = 0.0
	elif step == 1 and t < 1.5:
		return
	elif step == 1:
		ok(cave.path_points(tunnel_a, tunnel_b, false).size() > 0, "creatures can walk the new tunnel (the walking grid has a path through it)")
		# hard rock: a slab across its way stops it
		var here: Vector3 = b.global_position
		var vol: TerrainVolume = cave.volume
		var dir: Vector3 = b._dir
		var wall_c: Vector3 = here + dir * 3.0
		var lp: Vector3 = cave._local(wall_c + Vector3.UP * 1.0)
		var n := 0
		for dx in range(-8, 9):
			for dz in range(-8, 9):
				for dy in range(-6, 7):
					var cx := roundi(lp.x / vol.voxel) + dx
					var cy := roundi(lp.y / vol.voxel) + dy
					var cz := roundi(lp.z / vol.voxel) + dz
					if vol.get_d(cx, cy, cz) >= 0.0:
						vol.material[vol.idx(cx, cy, cz)] = TerrainVolume.Mat.HARD_ROCK
						n += 1
		ok(n > 0, "a block of hard rock is placed ahead (%d samples)" % n)
		ok(not b.can_enter(wall_c), "it cannot enter hard rock")
		b._pause_until = 0.0
		var p0: Vector3 = b.global_position
		SensoryBus.emit_preset("player_dig_rock", here + dir * 8.0, 1)
		run_for(8.0)
		ok(b.global_position.distance_to(wall_c) > 1.0 or b.global_position.distance_to(p0) < 2.5, "it is stopped by the hard rock (moved %.1f m)" % b.global_position.distance_to(p0))
		# refuge and pools
		var r0: Dictionary = cave.generator.rooms[0]
		var chamber := Vector3(r0["pos"].x, 0.0, r0["pos"].z)
		ok(not b.can_enter(chamber), "it cannot enter the start chamber")
		ok(not b.can_enter(cave.pools[0]["pos"]), "it cannot enter a pool")
		ok(not b.can_enter(chamber + Vector3(float(r0["r"]) + 1.0, 0, 0)), "nor come within 2 m of the start chamber")
		b.set_physics_process(false)
		b.global_position = chamber + Vector3(float(r0["r"]) + 4.0, 0, 0)
		var n0 := seen.size()
		SensoryBus.emit_preset("player_run", chamber, 1)
		ok(b.state == b.S.DORMANT, "noise from inside the start chamber is ignored")
		step = 2
		t = 0.0
	elif step == 2:
		# the hit: a player right next to it
		player.global_position = cave._room_pos(2) + Vector3.UP * 0.05
		b.global_position = player.global_position + Vector3(1.4, 0, 0)
		b.state = b.S.DORMANT
		b._pause_until = 0.0
		b._enter(b.S.TUNNEL)
		b._heard_t = b._t
		b.target = player.global_position
		var hits0: int = player.hits
		seen.clear()
		b._physics_process(0.05)
		ok(b.state == b.S.SURGE, "a player within reach: it surges up (telegraph)")
		ok(seen.any(func(ev): return ev.variant == 1), "the telegraph is a loud event")
		ok(player.hits == hits0, "no hit during the telegraph")
		run_for(T.burrower_telegraph + 0.3)
		ok(player.hits == hits0 + 1, "then one hit (%d -> %d)" % [hits0, player.hits])
		ok(b.state == b.S.DORMANT and b._pause_until > b._t, "and it rests for a while")
		SensoryBus.emit_preset("player_run", player.global_position + Vector3(2, 0, 0), 1)
		ok(b.state == b.S.DORMANT, "a tremor during the rest does not start it again")
		step = 3
		t = 0.0
	elif step == 3:
		# the player hears it
		var perception: Node = get_tree().get_first_node_in_group("perception")
		var pp = null
		for n in get_tree().root.find_children("*", "Node", true, false):
			if n.has_method("_own_feedback") and n.get("last_results") != null:
				pp = n
				break
		ok(pp != null, "the player's perception is there")
		if pp != null:
			var got := false
			for off in [Vector3(9, 0, 0), Vector3(-9, 0, 0), Vector3(0, 0, 9), Vector3(0, 0, -9)]:      # a stream or lake in the way cuts the ground path: try each side
				pp.last_results.clear()
				b.global_position = player.global_position + off
				SensoryBus.emit_preset("burrower_dig", b.global_position, 0)
				for r in pp.last_results:
					if r["name"] == "BURROW" and r["s_ground"] > 0.0:
						got = true
				if got:
					break
			ok(got, "from 9 m away the player feels the tremor of its digging")
		step = 4
	elif step == 4:
		print("BURROWER DONE failed=%d" % failed)
		get_tree().quit(1 if failed > 0 else 0)
