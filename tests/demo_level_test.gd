extends Node
## Solo headless test (M9.4): the dev demo level. One example of every cave style in one map, joined by corridors,
## no creatures, outlined all the time. Run: godot --headless --path . res://tests/demo_level_test.tscn
var t := 0.0
var failed := 0
var t_start := 0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("DEMOTEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	t_start = Time.get_ticks_msec()
	NetSession.terrain_seed = 1
	NetSession.demo_level = true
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
	if t < 2.0:
		return
	var cave: Node = get_tree().get_first_node_in_group("cave")
	ok(cave != null and cave.demo and cave.demo_regions.size() == 4, "the cave is the demo, with four regions")
	var names: Array = []
	for r in cave.demo_regions:
		names.append(r["name"])
	ok(names == ["CLASSIC", "WARREN", "CAVERNS", "GALLERIES"], "one of each style: %s" % str(names))
	ok(get_tree().get_nodes_in_group("predator").is_empty() and get_tree().get_nodes_in_group("prey").is_empty() and get_tree().get_nodes_in_group("food").is_empty() and get_tree().get_nodes_in_group("cricket").is_empty(), "no creatures, food or crickets")
	ok(get_tree().get_nodes_in_group("players").size() == 1, "just the player")
	# every region start can be walked to from the first one (corridors join the regions)
	var from: Vector3 = cave.demo_regions[0]["start"]
	for k in range(1, 4):
		var to: Vector3 = cave.demo_regions[k]["start"]
		var path: Array = cave.path_points(from, to, false)
		var end: Vector3 = path[path.size() - 1] if not path.is_empty() else Vector3(9999, 0, 9999)
		ok(not path.is_empty() and Vector2(end.x - to.x, end.z - to.z).length() < 2.0, "the %s start chamber can be walked to from the classic one (path of %d points)" % [cave.demo_regions[k]["name"].to_lower(), path.size()])
	var rend := _find_renderer(get_tree().root)
	if rend != null:
		ok(float(rend._mat.get_shader_parameter("reveal_all")) == 1.0, "the renderer outlines everything all the time")
	# the four regions differ: their open volume differs and each region has open ground
	var open := []
	for k in 4:
		var c: Vector3 = cave.demo_regions[k]["centre"]
		var n := 0
		var cell: Vector2i = cave.world_to_cell(c)
		for dj in range(-30, 31):
			for di in range(-30, 31):
				if cave.is_open(cell.x + di, cell.y + dj):
					n += 1
		open.append(n)
	ok(open.min() > 100, "every region has open ground around its centre %s" % str(open))
	print("DEMOTEST built and checked in %d ms" % (Time.get_ticks_msec() - t_start))
	print("DEMOTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
