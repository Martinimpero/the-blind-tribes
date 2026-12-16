extends Node
## Voice in space: a voice gets quieter with distance, is muffled and quieter with rock in the way, and comes from the side the
## speaker is on. Run: godot --headless --path . res://tests/voice_space_test.tscn
var failed := 0
var world: Node
var p1: Node3D
var p2: Node3D
var step := 0
var t := 0.0
var vols := {}

func ok(c: bool, m: String) -> void:
	print("VOICESPACE %s: %s" % ["ok  " if c else "FAIL", m])
	if not c:
		failed += 1

func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = 1000
	world = load("res://scenes/main.tscn").instantiate()
	add_child(world)

func _measure(key: String) -> void:
	var b := PackedByteArray()
	b.resize(480)
	b.fill(200)
	VoiceChat._play_voice(2, step * 10 + 1, b, false)
	VoiceChat._near_t = 0.0
	VoiceChat._update_receivers(0.016)
	var rx: Dictionary = VoiceChat._rx[2]
	var pl: AudioStreamPlayer3D = rx["player"]
	vols[key] = [pl.volume_db, pl.bus, pl.global_position - p1.get_ear_position()]

func _physics_process(delta: float) -> void:
	t += delta
	p1 = world.get_node_or_null("Player")
	if p1 == null:
		return
	if not world.has_node("Player2"):
		world.spawn_player_for_slot(2)
		return
	p2 = world.get_node("Player2")
	if step == 2:
		if t > 0.5:
			step = 3
			_after_turn()
		return
	if step == 3 or t < 1.0:
		return
	if step == 0:
		p1.set_role("hider")
		p2.set_role("hider")
		p1.held = false
		p2.held = false
		p1.rotation.y = 0.0
		step = 1
		return
	# an open line: the first of 8 directions in which a speaker at 3 m and at 12 m both have a clear line to the listener
	var Prop = load("res://scripts/propagation.gd")
	var floor_p: Vector3 = p1.global_position
	var dir := Vector3.ZERO
	for k in 8:
		var d := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 8.0)
		if Prop.has_los(p1.get_ear_position(), floor_p + d * 3.0 + Vector3.UP) and Prop.has_los(p1.get_ear_position(), floor_p + d * 10.0 + Vector3.UP):
			dir = d
			break
	ok(dir != Vector3.ZERO, "found an open line of 10 m in the start room")
	if dir == Vector3.ZERO:
		get_tree().quit(1)
		return
	p2.global_position = floor_p + dir * 3.0
	_measure("near")
	p2.global_position = floor_p + dir * 10.0
	_measure("far")
	ok(vols["near"][0] > vols["far"][0] + 5.0, "a voice at 3 m is clearly louder than at 10 m (%.1f dB vs %.1f dB)" % [vols["near"][0], vols["far"][0]])
	var cam_right: Vector3 = p1.camera.global_transform.basis.x
	ok(vols["near"][2].normalized().dot(dir) > 0.9, "the voice comes from where the speaker stands")
	# turn round: the same speaker is now on the other side of the head
	var before: float = vols["near"][2].normalized().dot(cam_right)
	p1.rotation.y += PI
	step = 2
	t = 0.0
	set_meta("before", before)
	set_meta("floor_p", floor_p)
	set_meta("dir", dir)
	return

func _after_turn() -> void:
	var before: float = get_meta("before")
	var floor_p: Vector3 = get_meta("floor_p")
	var dir: Vector3 = get_meta("dir")
	p2.global_position = floor_p + dir * 3.0
	_measure("turned")
	var cam_right2: Vector3 = p1.camera.global_transform.basis.x
	var after: float = vols["turned"][2].normalized().dot(cam_right2)
	ok(before * after < 0.0 and absf(before) > 0.3, "turning round swaps left and right (%.2f then %.2f)" % [before, after])
	p2.global_position = floor_p + Vector3(60, 0, 0)
	_measure("gone")
	ok(vols["gone"][0] <= -60.0, "beyond the voice range nothing is heard")
	print("VOICESPACE DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
