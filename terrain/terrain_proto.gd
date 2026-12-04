extends Node3D
## Development-only excavation prototype (not part of the game flow).
## Open res://terrain/terrain_proto.tscn. WASD + Q/E fly, mouse looks, left click digs (power 2)
## where you look, right click digs with power 99 (also hard rock), M switches surface nets/blocky,
## R regenerates with a new seed. The HUD prints rebuild cost and whether the start room still
## reaches every other room (the data question a navigation system would ask).

var world: TerrainWorld
var gen: TerrainGenerator
var cam: Camera3D
var label: Label
var seed_value := 42
var yaw := 0.0
var pitch := 0.0

func _ready() -> void:
	cam = Camera3D.new()
	add_child(cam)
	var light := OmniLight3D.new()
	light.omni_range = 18.0
	light.light_energy = 2.0
	cam.add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color.BLACK
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.25, 0.25, 0.3)
	add_child(env)
	label = Label.new()
	label.position = Vector2(12, 8)
	var layer := CanvasLayer.new()
	layer.add_child(label)
	add_child(layer)
	_generate()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _generate() -> void:
	if world != null:
		world.queue_free()
	var vol := TerrainVolume.new(Vector3i(80, 32, 80), 0.5)
	gen = TerrainGenerator.new()
	gen.generate(vol, seed_value)
	world = TerrainWorld.new()
	add_child(world)
	world.setup(vol)
	cam.global_position = gen.rooms[0]["pos"]

func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		yaw -= e.relative.x * 0.003
		pitch = clampf(pitch - e.relative.y * 0.003, -1.5, 1.5)
		cam.rotation = Vector3(pitch, yaw, 0)
	elif e is InputEventMouseButton and e.pressed:
		var from := cam.global_position
		var dir := -cam.global_transform.basis.z
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * 12.0, 1))
		if not hit.is_empty():
			world.dig_sphere(hit["position"] + dir * 0.3, 1.2, 2 if e.button_index == MOUSE_BUTTON_LEFT else 99)
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_M:
			world.mesher_kind = "blocky" if world.mesher_kind == "surface_nets" else "surface_nets"
			world.dirty = {}
			for c in world.chunks.keys():
				world.dirty[c] = true
			world.rebuild_dirty()
		elif e.keycode == KEY_R:
			seed_value += 1
			_generate()
		elif e.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _process(delta: float) -> void:
	var v := Vector3(Input.get_axis("ui_left", "ui_right"), 0, Input.get_axis("ui_up", "ui_down"))
	if Input.is_key_pressed(KEY_A): v.x -= 1
	if Input.is_key_pressed(KEY_D): v.x += 1
	if Input.is_key_pressed(KEY_W): v.z -= 1
	if Input.is_key_pressed(KEY_S): v.z += 1
	if Input.is_key_pressed(KEY_E): v.y += 1
	if Input.is_key_pressed(KEY_Q): v.y -= 1
	cam.global_position += cam.global_transform.basis * v * 6.0 * delta
	var linked := true
	for i in range(1, gen.rooms.size()):
		if not world.volume.reachable(gen.rooms[0]["pos"], gen.rooms[i]["pos"]):
			linked = false
	label.text = "seed %d | %s | triangles %d | last rebuild %d chunks %.1f ms | all rooms reachable: %s" % [
		seed_value, world.mesher_kind, world.total_triangles(), world.last_rebuilt_chunks, world.last_rebuild_ms, linked]
