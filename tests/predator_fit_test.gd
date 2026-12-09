extends Node
## Where does the predator fit? Headless (M4 refuge check). Digs horizontal tunnels of several radii
## through a 6 m wall between two pockets and asks the navigation whether the small and the big
## (predator) class can get through, plus a tall narrow slit that has head room but no width.
## Run: godot --headless --path . res://tests/predator_fit_test.tscn
const Tuning = preload("res://resources/tuning.gd")
var failed := 0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("FITTEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _world(build: Callable) -> Array:
	var tv := TerrainVolume.new(Vector3i(60, 24, 40), 0.5)
	var floor_y := 2.0
	tv.carve_capsule(Vector3(4, floor_y + 1.0, 10), Vector3(9, floor_y + 1.0, 10), 1.4, 99)
	tv.carve_capsule(Vector3(15, floor_y + 1.0, 10), Vector3(20, floor_y + 1.0, 10), 1.4, 99)
	for i in tv.material.size():
		tv.material[i] = TerrainVolume.Mat.EARTH
	var w := TerrainWorld.new()
	add_child(w)
	w.setup(tv)
	var nav := TerrainNav.new()
	add_child(nav)
	nav.setup(w)
	build.call(w, floor_y)
	return [w, nav]

func _ready() -> void:
	await get_tree().process_frame
	var T := Tuning.get_default() as Tuning
	var a := Vector3(5, 2.5, 10)
	var b := Vector3(19, 2.5, 10)
	var min_big := -1.0
	var min_small := -1.0
	var monotonic := true
	var seen_big := false
	print("FITTEST radius  small  big   (round tunnel, floor level, through a 6 m wall)")
	for r in [0.35, 0.45, 0.55, 0.65, 0.75, 0.8, 0.85, 0.9, 1.0, 1.2, 1.5]:
		var res := _world(func(w: TerrainWorld, fy: float) -> void:
			w.dig_capsule(Vector3(9, fy + r, 10), Vector3(15, fy + r, 10), r, 2))
		var nav: TerrainNav = res[1]
		var s := nav.reachable(a, b, false)
		var g := nav.reachable(a, b, true)
		print("FITTEST   %.2f   %s   %s" % [r, "yes" if s else "no ", "yes" if g else "no"])
		if s and min_small < 0.0:
			min_small = r
		if g and min_big < 0.0:
			min_big = r
		if seen_big and not g:
			monotonic = false
		seen_big = seen_big or g
		(res[0] as Node).queue_free()
		(res[1] as Node).queue_free()
	print("FITTEST smallest round tunnel that lets a small creature through: %.2f m radius; the predator: %.2f m radius" % [min_small, min_big])
	ok(min_small > 0.0 and min_small < 0.6, "small creatures fit crawl-size tunnels (%.2f m)" % min_small)
	ok(min_big > min_small and min_big >= 0.75, "the predator needs a clearly bigger tunnel than a small creature (%.2f m radius)" % min_big)
	ok(min_big <= 1.0, "a 1.0 m radius tunnel (2 m wide) lets the predator through")
	ok(monotonic, "once a tunnel is wide enough, every wider tunnel also lets the predator through (no alignment accidents)")
	var bite := _world(func(w: TerrainWorld, fy: float) -> void:
		w.dig_capsule(Vector3(9, fy + 0.65, 10), Vector3(15, fy + 0.65, 10), 0.65, 2))
	print("FITTEST a single player bite (radius 0.65) lets the predator through: ", (bite[1] as TerrainNav).reachable(a, b, true))
	# a slit: 0.6 m wide, 3 m tall: head room but no width
	var slit := _world(func(w: TerrainWorld, fy: float) -> void:
		var z := fy + 0.3
		while z < fy + 3.0:
			w.dig_capsule(Vector3(9, z, 10), Vector3(15, z, 10), 0.3, 2)
			z += 0.3)
	ok((slit[1] as TerrainNav).reachable(a, b, false), "a 0.6 m wide slit is passable for small creatures")
	ok(not (slit[1] as TerrainNav).reachable(a, b, true), "but not for the predator, however tall it is")
	print("FITTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
