extends Node
## Solo headless test (M8.5): gliding. Dropped from 4 m, a player without the glide key falls to the floor
## in about a second; with it the fall takes over twice as long and carries forward. It never gains height,
## stays inside the cave (collides with the wall), makes wind events and no footsteps, does nothing on the
## floor, and stops at the landing. Run: godot --headless --path . res://tests/glide_test.tscn
const SE = preload("res://scripts/sensory_event.gd")
var t := 0.0
var step := 0
var failed := 0
var pl: Node
var cave: Node
var start := Vector3.ZERO
var fall_t := 0.0
var glide_t := 0.0
var max_y := 0.0
var glide_events := 0
var step_events := 0
var out_bad := 0
var floor_speed := 0.0
var travelled := 0.0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("GLIDETEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())
	SensoryBus.event_received.connect(func(ev) -> void:
		if ev.source_id != 1:
			return
		if ev.type == SE.Type.GLIDE:
			glide_events += 1
		elif ev.type == SE.Type.STEP:
			step_events += 1)

func _drop() -> void:
	pl.global_position = start + Vector3(0, 4.0, 0)
	pl.velocity = Vector3.ZERO
	pl.rotation.y = TAU * 2.0 / 8.0
	t = 0.0

func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		cave = get_tree().get_first_node_in_group("cave")
		return
	match step:
		0:
			if t > 1.5:
				pl.test_drive = true
				start = cave.get_node("deposit").global_position
				# on the floor the glide key does nothing
				pl.test_glide = true
				pl.test_dir = Vector2(0, -1)
				step = 1
				t = 0.0
		1:
			if t > 1.0:
				ok(not pl.gliding, "holding glide on the floor does not glide")
				pl.test_glide = false
				pl.test_dir = Vector2.ZERO
				pl.global_position = start + Vector3(0, 0.05, 0)
				_drop()
				step = 2
		2:
			if pl.is_on_floor() and t > 0.2:
				fall_t = t
				print("GLIDETEST info free fall from 4 m: %.2f s" % fall_t)
				ok(fall_t > 0.6 and fall_t < 1.6, "free fall takes about a second (%.2f s)" % fall_t)
				pl.test_glide = true
				step_events = 0
				glide_events = 0
				pl.global_position = start + Vector3(0, 0.05, 0)
				_drop()
				var p0: Vector3 = pl.global_position
				max_y = p0.y
				set_meta("p0", p0)
				step = 3
		3:
			max_y = maxf(max_y, pl.global_position.y)
			var l: Vector3 = cave._local(pl.global_position + Vector3.UP * 0.5)
			if cave.volume.get_d(roundi(l.x / 0.5), roundi(l.y / 0.5), roundi(l.z / 0.5)) >= 1.0:
				out_bad += 1
			if pl.is_on_floor() and t > 0.2:
				glide_t = t
				var p0: Vector3 = get_meta("p0")
				travelled = Vector2(pl.global_position.x - p0.x, pl.global_position.z - p0.z).length()
				print("GLIDETEST info glide from 4 m: %.2f s, %.1f m forward" % [glide_t, travelled])
				ok(glide_t > 2.0 * fall_t, "gliding makes the drop last over twice as long (%.2f s against %.2f s)" % [glide_t, fall_t])
				ok(max_y <= p0.y + 0.05, "never gains height (highest point %.2f m above the drop)" % (max_y - p0.y))
				ok(travelled > 2.0, "carries forward (%.1f m)" % travelled)
				ok(out_bad == 0, "stays inside the open cave (%d bad ticks)" % out_bad)
				ok(glide_events >= 2, "makes wind events (%d)" % glide_events)
				ok(step_events == 0, "and no footsteps in the air (%d)" % step_events)
				step = 4
				t = 0.0
		4:
			if t > 0.4:
				ok(not pl.gliding, "the glide ends on landing")
				print("GLIDETEST DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)
