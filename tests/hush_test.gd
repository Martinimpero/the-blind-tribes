extends Node
## Hush: a still hider makes a fifth of the noise; moving or digging ends it; it cannot start while moving; the hunter cannot use it.
## Run: godot --headless --path . res://tests/hush_test.tscn
const SE = preload("res://scripts/sensory_event.gd")
var failed := 0
var world: Node
var h: Node3D
var v: Node3D
var step := 0
var t := 0.0
var last_radius := -1.0

func ok(c: bool, m: String) -> void:
	if not c:
		failed += 1
	print("HUSHTEST %s: %s" % ["ok  " if c else "FAIL", m])

func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	world = load("res://scenes/main.tscn").instantiate()
	add_child(world)
	SensoryBus.event_received.connect(func(ev):
		if ev.source_id == 2 and ev.type == SE.Type.STEP:
			last_radius = ev.air_radius)

func _step_radius() -> float:
	last_radius = -1.0
	SensoryBus.emit_preset("player_walk", v.global_position, 2)
	return last_radius

func _physics_process(delta: float) -> void:
	t += delta
	h = world.get_node_or_null("Player")
	if h == null:
		return
	if not world.has_node("Player2"):
		world.spawn_player_for_slot(2)
		return
	v = world.get_node("Player2")
	match step:
		0:
			if t > 1.0:
				h.set_role("hunter")
				v.set_role("hider")
				SensoryBus.request_action(1, "hush")
				ok(not SensoryBus._hush.has(1), "the hunter cannot hush")
				step = 1
				t = 0.0
		1:
			var normal := _step_radius()
			SensoryBus.request_action(2, "hush")
			var quiet := _step_radius()
			ok(SensoryBus._hush.has(2) and quiet > 0.0 and quiet < normal * 0.4, "a hushed hider's steps are far quieter (%.1f m vs %.1f m)" % [quiet, normal])
			v.global_position += Vector3(1.2, 0, 0)
			var moved := _step_radius()
			ok(moved > quiet * 2.0 and not SensoryBus._hush.has(2), "moving ends the hush at once (%.1f m)" % moved)
			SensoryBus._ready_at.clear()
			v.velocity = Vector3(2, 0, 0)
			SensoryBus.request_action(2, "hush")
			ok(not SensoryBus._hush.has(2), "it cannot be started while moving")
			v.velocity = Vector3.ZERO
			SensoryBus._ready_at.clear()
			SensoryBus.request_action(2, "hush")
			ok(SensoryBus._hush.has(2), "it starts when still")
			SensoryBus.emit_preset("player_dig_earth", v.global_position, 2)
			ok(not SensoryBus._hush.has(2), "digging ends it")
			print("HUSHTEST DONE failed=%d" % failed)
			get_tree().quit(1 if failed > 0 else 0)
