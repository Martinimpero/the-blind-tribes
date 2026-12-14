extends Node
## Solo headless test (M9.4): the sonar lights up dug tunnels wherever they are. A tunnel dug above or below the
## original floor level (a raised tunnel straight into the rock) used to stay black: the renderer's visibility grid
## only looked at the original floor row. Run: godot --headless --path . res://tests/sonar_dig_test.tscn
const Propagation = preload("res://scripts/propagation.gd")
var t := 0.0
var step := 0
var failed := 0
var pl: Node
var cave: Node
var ts: Node
var rend: Node
var origin := Vector3.ZERO
var dir := Vector3.RIGHT
var probes: Array = []

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("SONARDIG %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())

func _find_renderer(n: Node) -> Node:
	if n.get_script() != null and String(n.get_script().resource_path).ends_with("perception_renderer.gd"):
		return n
	for c in n.get_children():
		var r := _find_renderer(c)
		if r != null:
			return r
	return null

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
			rend = _find_renderer(get_tree().root)
			var r0: Dictionary = cave.generator.rooms[0]
			var c := Vector3(r0["pos"].x, 0.0, r0["pos"].z)
			var toward: Vector3 = cave.generator.rooms[1]["pos"] - r0["pos"]
			toward.y = 0.0
			dir = -toward.normalized()               # away from the start tunnel: rock
			origin = c + Vector3(0, 0.6, 0)
			var rr: float = float(r0["r"])
			# four columns inside the rock beyond the chamber wall, at 1.5 / 2.5 / 3.5 / 4.5 m behind it
			probes.clear()
			for k in 4:
				var p := c + dir * (rr + 1.5 + k)
				var cell: Vector2i = cave.world_to_cell(p)
				probes.append(cell)
				ok(not cave.is_open(cell.x, cell.y) and cave.sight_points(cell.x, cell.y, 0.5).is_empty(), "before digging, column %d in the rock is closed" % k)
			# a raised tunnel: from inside the chamber, 1.0 m above the floor, straight into the rock
			var a: Vector3 = cave._local(c + dir * (rr - 1.0) + Vector3(0, 1.4, 0))
			var b: Vector3 = cave._local(c + dir * (rr + 6.0) + Vector3(0, 1.4, 0))
			ts.request_dig("capsule", a, b, 0.7, 100)      # enough power for any rock: the test is about sight points, not hardness
			step = 1
			t = 0.0
		1:
			if t > 1.0:
				var lit := 0
				var old_open := 0
				var seen := 0
				for cell in probes:
					var pts: Array = cave.sight_points(cell.x, cell.y, 1.0)
					if not pts.is_empty():
						lit += 1
					if cave.is_open(cell.x, cell.y):
						old_open += 1
					for sp in pts:
						if Propagation.has_los(origin, sp):
							seen += 1
							break
				ok(old_open == 0, "the old floor-row grid still calls the raised tunnel closed (%d of 4)" % old_open)
				ok(lit == 4, "but every dug column has a sight point (%d of 4)" % lit)
				ok(seen == 4, "and each is visible from the chamber (%d of 4)" % seen)
				if rend != null:
					rend._write_visibility(0, origin, 12.0)
					var px := 0
					for cell in probes:
						if rend._vis_image.get_pixel(cell.x, cell.y).r > 0.5:
							px += 1
					ok(px == 4, "the renderer marks all four as seen by a click (%d of 4)" % px)
				else:
					print("SONARDIG (no renderer node in headless: renderer check skipped)")
				print("SONARDIG DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)
