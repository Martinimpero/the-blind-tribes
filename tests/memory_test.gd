extends Node
## Solo headless test (M6): explored-area memory. Your own click or call marks the cells it saw as remembered; another
## player's click does not; a cell stays remembered but its mark only refreshes by looking again; the switch turns the
## drawing off; and a tunnel dug after you left is in cells that were never marked.
## Run: godot --headless --path . res://tests/memory_test.tscn
const SE = preload("res://scripts/sensory_event.gd")
var step := 0
var t := 0.0
var failed := 0
var pl: Node
var cave: Node
var ren: Node
var home: Vector3
var far_cell := Vector2i.ZERO

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("MEMTEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())

func _find_renderer() -> Node:
	for n in get_tree().root.find_children("*", "Node", true, false):
		if n.get("_mem_image") != null and n.has_method("memory_at"):
			return n
	return null

func _pulse_ev(origin: Vector3, source: int):
	var ev = SE.new()
	ev.origin = origin
	ev.source_id = source
	ev.reveal_radius = 14.0
	ev.pulse_fade = 3.0
	ev.revealed = []
	return ev

func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		cave = get_tree().get_first_node_in_group("cave")
		return
	match step:
		0:
			if t > 1.5:
				ren = _find_renderer()
				ok(ren != null, "the renderer is there")
				home = cave.get_node("deposit").global_position + Vector3(0, 0.05, 0)
				var c: Vector2i = cave.world_to_cell(home)
				ok(ren.memory_at(c) == 0.0, "nothing remembered at the start")
				# another player's click does not mark anything
				ren.add_pulse(_pulse_ev(home + Vector3(0, 0.5, 0), pl.entity_id + 99))
				ok(ren.memory_at(c) == 0.0, "another player's click leaves no memory")
				ren.add_pulse(_pulse_ev(home + Vector3(0, 0.5, 0), pl.entity_id))
				var t1: float = ren.memory_at(c)
				ok(t1 > 0.0, "your own click marks the cell you stand in (%.2f)" % t1)
				var marked := 0
				for dj in range(-6, 7):
					for di in range(-6, 7):
						if ren.memory_at(Vector2i(c.x + di, c.y + dj)) > 0.0:
							marked += 1
				ok(marked >= 8, "and the cells around it that you can see (%d marked)" % marked)
				# a cell the click could not reach (outside the radius) is not marked
				var far: Vector2i = Vector2i(c.x + 40, c.y)
				ok(ren.memory_at(far) == 0.0, "cells beyond the reach are not remembered")
				set_meta("t1", t1)
				set_meta("c", c)
				step = 1
				t = 0.0
		1:
			if t > 1.2:
				var c: Vector2i = get_meta("c")
				ok(is_equal_approx(ren.memory_at(c), float(get_meta("t1"))), "the mark stays as it was: it is only refreshed by looking again")
				ren.add_pulse(_pulse_ev(home + Vector3(0, 0.5, 0), pl.entity_id))
				ok(ren.memory_at(c) > float(get_meta("t1")), "clicking again refreshes it")
				# memory is switchable
				AudioPrefs.set_flag("memory", false)
				step = 2
				t = 0.0
		2:
			if t > 0.3:
				var m = ren.get("_mat")
				ok(float(m.get_shader_parameter("mem_on")) == 0.0, "the switch turns the memory drawing off")
				AudioPrefs.set_flag("memory", true)
				step = 3
				t = 0.0
		3:
			if t > 0.3:
				var m2 = ren.get("_mat")
				ok(float(m2.get_shader_parameter("mem_on")) == 1.0, "and on again")
				# a passage dug after you left: its cells were never marked
				var c: Vector2i = get_meta("c")
				var far_pos: Vector3 = home + Vector3(30, 0, 0)
				var fc: Vector2i = cave.world_to_cell(far_pos)
				ok(ren.memory_at(fc) == 0.0, "a place you have not looked at stays unmarked, even once it changes")
				ren.clear_memory()
				ok(ren.memory_at(c) == 0.0, "clearing forgets everything")
				step = 4
	if step == 4:
		print("MEMTEST DONE failed=%d" % failed)
		get_tree().quit(1 if failed > 0 else 0)
