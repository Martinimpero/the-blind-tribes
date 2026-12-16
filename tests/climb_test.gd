extends Node
## Solo headless test (M8.1): clinging. The player walks to the start chamber wall, grabs it (V), walks up
## the wall and onto the ceiling, stays on the surface, then lets go and falls back to the floor.
## Run: godot --headless --path . res://tests/climb_test.tscn
var step := 0
var t := 0.0
var failed := 0
var pl: Node
var cave: Node
var max_y := 0.0
var min_up_y := 1.0
var worst_out := 0.0
var samples := 0
var yaw_i := int(OS.get_environment("CLIMB_YAW"))
var wall_seen := false
var ceiling_t := 0.0
var released_checked := false

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("CLIMBTEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = int(OS.get_environment("CLIMB_SEED")) if OS.get_environment("CLIMB_SEED") != "" else 1
	if OS.get_environment("CLIMB_ROUND") == "1":
		NetSession.round_flag = true
	add_child(load("res://scenes/main.tscn").instantiate())

func _inside(p: Vector3) -> bool:
	var l: Vector3 = cave._local(p + Vector3.UP * 0.0)
	return cave.volume.get_d(roundi(l.x / 0.5), roundi(l.y / 0.5), roundi(l.z / 0.5)) < 1.0

func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		cave = get_tree().get_first_node_in_group("cave")
		return
	if step >= 2 and step <= 4:
		max_y = maxf(max_y, pl.global_position.y)
		if pl.clinging:
			min_up_y = minf(min_up_y, pl.cling_up.y)
			if pl.cling_up.y < 0.5:
				wall_seen = true
			if not _inside(pl.global_position + pl.cling_up * 0.3):
				worst_out += 1.0
			samples += 1
	match step:
		0:
			if t > 1.5:
				pl.test_drive = true
				if OS.get_environment("CLIMB_HUNTER") == "1":
					pl.set_role("hunter")
					pl.held = false
				var c: Vector3 = cave.get_node("deposit").global_position
				pl.global_position = c + Vector3(0, 0.05, 0)
				pl.rotation.y = TAU * yaw_i / 8.0
				pl.test_dir = Vector2(0, -1)
				step = 1
				t = 0.0
		1:
			# walk until the wall stops us
			if t > 6.0:
				pl.test_dir = Vector2.ZERO
				ok(not pl.clinging, "not clinging before the key is pressed")
				pl.test_cling = true
				step = 2
				t = 0.0
		2:
			if t > 0.3:
				ok(pl.clinging, "V grabs the wall in reach")
				pl.test_dir = Vector2(0, -1)
				step = 3
				t = 0.0
		3:
			# climb: forward along the surface for up to 14 s
			if pl.cling_up.y < -0.5:
				ceiling_t += delta
			if ceiling_t > 2.0 or t > 14.0:
				step = 4
				t = 0.0
		4:
			ok(max_y > 1.8, "climbed above standing height (max y %.2f m)" % max_y)
			ok(wall_seen, "up vector turned onto a wall (min up.y %.2f)" % min_up_y)
			ok(min_up_y < -0.4, "reached the ceiling (min up.y %.2f)" % min_up_y)
			ok(worst_out == 0.0, "stayed in the open cave, never inside rock (%d bad of %d ticks)" % [worst_out, samples])
			ok(pl.clinging, "still clinging at the end")
			pl.test_dir = Vector2.ZERO
			pl.test_cling = false
			step = 5
			t = 0.0
		5:
			if t > 0.2 and not released_checked:
				released_checked = true
				ok(not pl.clinging and pl.cling_up == Vector3.UP, "letting go restores the normal up vector")
			if t > 4.0:
				ok(pl.is_on_floor() and pl.global_position.y < 0.6, "falls back to the floor (y %.2f)" % pl.global_position.y)
				print("CLIMBTEST DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)
