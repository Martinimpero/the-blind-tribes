extends Node
## Digging balance: a hider digs a NARROW tunnel at a steady pace; the hunter's body does not fit it, its own claws are slow and
## wide, and only the pursuit dig breaks through quickly (loud, and it needs the key). Tests the actual walking and digging, not
## just the numbers. Run: godot --headless --path . res://tests/dig_balance_test.tscn
const SE = preload("res://scripts/sensory_event.gd")
const P = preload("res://scripts/player_controller.gd")
var t := 0.0
var step := 0
var failed := 0
var pl: Node
var cave: Node
var ts: Node
var dirs: Array = []          # solid directions out of the start chamber
var c0 := Vector3.ZERO
var rr := 3.0
var p_start := Vector3.ZERO
var heard_loud := 0.0
var heard_plain := 0.0
var advance_hider := 0.0
var advance_hunter_narrow := 0.0
var advance_rampage := 0.0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("DIGBAL %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())
	SensoryBus.event_received.connect(func(ev) -> void:
		if ev.type == SE.Type.DIG and ev.source_id == 1:
			if step == 7:
				heard_loud = maxf(heard_loud, ev.air_radius)
			elif step == 4:
				heard_plain = maxf(heard_plain, ev.air_radius))

func _solid_dirs() -> void:
	var r0: Dictionary = cave.generator.rooms[0]
	c0 = Vector3(r0["pos"].x, 0.0, r0["pos"].z)
	rr = float(r0["r"])
	for k in 24:
		var a := TAU * float(k) / 24.0
		var d := Vector3(cos(a), 0.0, sin(a))
		var solid := true
		for m in [rr + 0.8, rr + 2.0, rr + 3.5, rr + 5.0, rr + 6.5]:
			var p: Vector3 = cave._local(c0 + d * m + Vector3(0, 0.5, 0))
			if cave.volume.sample(p) < 0.5:
				solid = false
		if solid:
			dirs.append(d)

func _face(d: Vector3, from: Vector3) -> void:
	pl.global_position = from
	pl.velocity = Vector3.ZERO
	pl.rotation.y = atan2(-d.x, -d.z)
	pl._pitch = 0.0

func _advance_along(d: Vector3) -> float:
	return (pl.global_position - p_start).dot(d)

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
			_solid_dirs()
			ok(dirs.size() >= 3, "the start chamber has at least 3 solid walls to test against (%d)" % dirs.size())
			# the numbers: the hunter alone out-digs nobody, the pursuit dig out-digs everybody
			pl.set_role("hider")
			var hider_s: float = pl.dig_bite_seconds(1)
			pl.set_role("hunter")
			var hunter_s: float = pl.dig_bite_seconds(1)
			pl._rampage_left = 5.0
			var rampage_s: float = pl.dig_bite_seconds(1)
			pl._rampage_left = 0.0
			print("DIGBAL bite seconds in earth: hider %.2f, hunter %.2f, pursuit dig %.2f" % [hider_s, hunter_s, rampage_s])
			ok(hunter_s < hider_s, "the hunter's own claws are faster than a hider's (%.2f s against %.2f s)" % [hunter_s, hider_s])
			ok(rampage_s < hider_s * 0.6, "the pursuit dig is much faster than a hider's digging")
			ok(2.0 * P.DIG_RADIUS < P.HUNTER_HEIGHT, "a hider's tunnel (%.2f m) is lower than the hunter's body (%.2f m)" % [2.0 * P.DIG_RADIUS, P.HUNTER_HEIGHT])
			ok(2.0 * P.HUNTER_DIG_RADIUS > P.HUNTER_HEIGHT + 0.3, "the tunnel the hunter digs is wide enough for it")
			# a hider digs and walks into the first wall for 5 s
			pl.set_role("hider")
			pl.test_drive = true
			pl.test_mode = "walk"
			p_start = c0 + dirs[0] * (rr - 1.2) + Vector3(0, 0.05, 0)
			_face(dirs[0], p_start)
			pl.test_dir = Vector2(0, -1)
			pl.test_dig = true
			step = 1
			t = 0.0
		1:
			if t > 5.0:
				advance_hider = _advance_along(dirs[0])
				print("DIGBAL hider advance in 5 s: %.2f m" % advance_hider)
				ok(advance_hider > 1.5, "a hider digs its way forward (%.2f m)" % advance_hider)
				pl.test_dig = false
				pl.test_dir = Vector2.ZERO
				# the hunter at the mouth of that tunnel, walking in
				pl.set_role("hunter")
				pl.global_position = pl.global_position - dirs[0] * (advance_hider - 0.4) + Vector3(0, 0.05, 0)
				p_start = pl.global_position
				_face(dirs[0], pl.global_position)
				pl.test_dir = Vector2(0, -1)
				step = 2
				t = 0.0
		2:
			if t > 3.0:
				advance_hunter_narrow = _advance_along(dirs[0])
				print("DIGBAL hunter walking into the hider's tunnel in 3 s: %.2f m (the hider got %.2f m)" % [advance_hunter_narrow, advance_hider])
				ok(advance_hunter_narrow < advance_hider * 0.35, "the hunter cannot walk the narrow tunnel (%.2f m)" % advance_hunter_narrow)
				pl.test_dir = Vector2.ZERO
				pl.set_role("hider")
				_face(dirs[0], pl.global_position)
				pl.test_dir = Vector2(0, -1)
				step = 3
				t = 0.0
		3:
			if t > 2.5:
				var d := _advance_along(dirs[0])
				ok(d > 1.0, "the same tunnel is no problem for a hider (%.2f m)" % d)
				pl.test_dir = Vector2.ZERO
				step = 4
				t = 0.0
				# hunter digs plainly in a fresh wall
				pl.set_role("hunter")
				p_start = c0 + dirs[1] * (rr - 1.2) + Vector3(0, 0.05, 0)
				_face(dirs[1], p_start)
				pl.test_dir = Vector2(0, -1)
				pl.test_dig = true
		4:
			if t > 5.0:
				advance_hunter_narrow = _advance_along(dirs[1])
				print("DIGBAL hunter plain digging in 5 s: %.2f m" % advance_hunter_narrow)
				pl.test_dig = false
				pl.test_dir = Vector2.ZERO
				var cd0: float = SensoryBus.cooldown_left(1, "charge")
				ok(cd0 == 0.0, "the pursuit dig is ready")
				step = 5
				t = 0.0
		5:
			# the pursuit dig on the third wall, through the real action
			pl.set_role("hunter")
			p_start = c0 + dirs[2] * (rr - 1.2) + Vector3(0, 0.05, 0)
			_face(dirs[2], p_start)
			pl.test_dir = Vector2(0, -1)
			SensoryBus.request_action(1, "charge")     # the hunter's pursuit dig (the host checks the role and the cooldown)
			step = 6
			t = 0.0
		6:
			if t > 0.4:
				ok(pl._rampage_left > 3.0, "the pursuit dig starts (%.1f s of rampage)" % pl._rampage_left)
				pl.test_dig = true
				step = 7
				t = 0.0
		7:
			if t > 4.5:
				advance_rampage = _advance_along(dirs[2])
				print("DIGBAL pursuit dig advance in 4.5 s: %.2f m" % advance_rampage)
				ok(advance_rampage > advance_hunter_narrow * 1.1, "the pursuit dig still gets through faster than plain hunter digging (%.2f m vs %.2f m in 5 s)" % [advance_rampage, advance_hunter_narrow])
				ok(heard_loud > heard_plain, "and it is louder (%.0f m vs %.0f m)" % [heard_loud, heard_plain])
				var cd: float = SensoryBus.cooldown_left(1, "charge")
				ok(cd > 15.0, "and then it recharges for a long time (%.0f s)" % cd)
				pl._rampage_left = 4.0
				pl.apply_effect("overload", 2.0)
				ok(pl._rampage_left == 0.0, "a screech cuts the pursuit dig short (the hiders' counter)")
				print("DIGBAL DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)
