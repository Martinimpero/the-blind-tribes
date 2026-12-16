extends Node
## Solo headless test (M9.4): Space does everything in the air, driven by real input actions (not the test hooks):
## tap = jump (about 0.9 m); hold while falling = glide; Space twice in the air next to a wall = cling;
## Space while clinging = let go, with no glide and no jump; a single Space next to a wall does not cling.
## Run: godot --headless --path . res://tests/jump_test.tscn
var step := 0
var t := 0.0
var failed := 0
var pl: Node
var cave: Node
var y0 := 0.0
var gain := 0.0
var glide_seen := false
var min_vy := 0.0
var home := Vector3.ZERO

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("JUMPTEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())

func _to_floor() -> void:
	pl.test_drive = false
	pl.global_position = home
	pl.velocity = Vector3.ZERO
	pl.rotation.y = 0.0

func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		cave = get_tree().get_first_node_in_group("cave")
		if pl != null and OS.get_environment("JUMP_HUNTER") == "1":
			pl.set_role("hunter")
		return
	pl.test_capture = true
	match step:
		0:
			if t > 1.5:
				home = cave.get_node("deposit").global_position + Vector3(0, 0.05, 0)
				_to_floor()
				step = 1
				t = 0.0
		1:
			if t > 1.0:
				ok(pl.is_on_floor(), "standing on the floor")
				y0 = pl.global_position.y
				Input.action_press("jump")
				step = 2
				t = 0.0
				gain = 0.0
				glide_seen = false
		2:
			gain = maxf(gain, pl.global_position.y - y0)
			glide_seen = glide_seen or pl.gliding
			if t > 0.06:
				Input.action_release("jump")
			if t > 1.6:
				ok(gain > 0.6 and gain < 1.3, "a tap on Space jumps about 0.9 m (%.2f m)" % gain)
				ok(pl.is_on_floor() and not glide_seen, "and lands again without gliding")
				_to_floor()
				step = 3
				t = 0.0
		3:
			if t > 1.0:
				Input.action_press("jump")        # jump and keep holding: glide once falling
				step = 4
				t = 0.0
				min_vy = 0.0
		4:
			if t > 0.4:
				min_vy = minf(min_vy, pl.velocity.y)
				glide_seen = glide_seen or pl.gliding
			if t > 1.4:
				ok(glide_seen, "holding Space while falling glides")
				ok(min_vy > -2.5, "and the fall is slow (%.2f m/s)" % min_vy)
				Input.action_release("jump")
				step = 5
				t = 0.0
		5:
			if t > 0.3:
				ok(not pl.gliding, "letting go of Space ends the glide")
				_to_floor()
				step = 6
				t = 0.0
		6:
			# next to the start chamber wall: walk into it with the test driver, then use the real Space key
			if t > 0.5:
				pl.test_drive = true
				pl.test_dir = Vector2(0, -1)
				step = 7
				t = 0.0
		7:
			if t > 6.0:
				pl.test_dir = Vector2.ZERO
				pl.test_drive = false
				pl.velocity = Vector3.ZERO
				step = 8
				t = 0.0
		8:
			if t > 0.5:
				Input.action_press("jump")        # single jump next to the wall
				step = 9
				t = 0.0
		9:
			if t > 0.05:
				Input.action_release("jump")
			if t > 1.8:
				ok(not pl.clinging, "one press next to a wall does not cling")
				_to_floor()
				step = 10
				t = 0.0
		10:
			if t > 0.5:
				pl.test_drive = true
				pl.test_dir = Vector2(0, -1)
				step = 11
				t = 0.0
		11:
			if t > 6.0:
				pl.test_dir = Vector2.ZERO
				pl.test_drive = false
				pl.velocity = Vector3.ZERO
				Input.action_press("jump")
				step = 12
				t = 0.0
		12:
			if t > 0.05:
				Input.action_release("jump")
			if t > 0.3 and not has_meta("second"):
				set_meta("second", true)
				Input.action_press("jump")        # the second press, in the air
			if t > 0.4:
				Input.action_release("jump")
			if t > 0.8:
				ok(pl.clinging, "Space twice in the air next to a wall clings")
				step = 13
				t = 0.0
		13:
			if t > 0.3:
				Input.action_press("jump")        # Space while clinging: let go
				step = 14
				t = 0.0
		14:
			if t > 0.05 and t < 0.1:
				ok(not pl.clinging, "Space while clinging lets go")
			if t > 0.3:
				ok(not pl.gliding, "and holding it does not start a glide")
				var vy: float = pl.velocity.y
				ok(vy <= 0.5, "and does not jump (vertical speed %.2f)" % vy)
				Input.action_release("jump")
				print("JUMPTEST DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)
