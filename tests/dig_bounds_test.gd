extends Node
## Headless test: digging can never open the cave to the void. The outer shell of the volume must stay
## solid whatever is carved (a hole there would let a player or creature leave the map), and generation
## must not change. Run: godot --headless --path . res://tests/dig_bounds_test.tscn
var failed := 0

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("BOUNDSTEST %s: %s" % ["ok  " if cond else "FAIL", what])

## Number of samples within `shell` samples of a volume face that are empty.
func _shell_holes(vol: TerrainVolume, shell: int, shell_y: int = TerrainVolume.SHELL_Y) -> int:
	var n := 0
	for z in range(0, vol.nz + 1):
		for y in range(0, vol.ny + 1):
			for x in range(0, vol.nx + 1):
				if x < shell or y < shell_y or z < shell or x > vol.nx - shell or y > vol.ny - shell_y or z > vol.nz - shell:
					if vol.get_d(x, y, z) < 0.0:
						n += 1
	return n

func _ready() -> void:
	await get_tree().process_frame
	var shell := TerrainVolume.SHELL
	var vol := TerrainVolume.new(Vector3i(40, 24, 40), 0.5)
	var size := vol.size_m()
	# everything a player (or a bug, or a hostile client) could ask for: carve through all six faces and edges
	vol.carve_capsule(Vector3(-2, size.y * 0.5, size.z * 0.5), Vector3(size.x + 2, size.y * 0.5, size.z * 0.5), 3.0, 99, TerrainVolume.SHELL)
	vol.carve_capsule(Vector3(size.x * 0.5, -2, size.z * 0.5), Vector3(size.x * 0.5, size.y + 2, size.z * 0.5), 3.0, 99, TerrainVolume.SHELL)
	vol.carve_capsule(Vector3(size.x * 0.5, size.y * 0.5, -2), Vector3(size.x * 0.5, size.y * 0.5, size.z + 2), 3.0, 99, TerrainVolume.SHELL)
	vol.carve_sphere(Vector3(0, 0, 0), 4.0, 99, TerrainVolume.SHELL)
	vol.carve_sphere(size, 4.0, 99, TerrainVolume.SHELL)
	vol.carve_sphere(Vector3(size.x, 0, size.z * 0.5), 4.0, 99, TerrainVolume.SHELL)
	ok(_shell_holes(vol, shell) == 0, "after carving through every face, the outer %d samples (%.1f m) are still solid (%d holes)" % [shell, shell * vol.voxel, _shell_holes(vol, shell)])
	var inside := 0
	for z in range(shell, vol.nz - shell + 1):
		for x in range(shell, vol.nx - shell + 1):
			if vol.get_d(x, vol.ny / 2, z) < 0.0:
				inside += 1
	ok(inside > 100, "digging inside the volume still works (%d samples emptied at mid height)" % inside)
	# the same through the world: a mesh must close the cave (no triangle row missing at the shell)
	var w := TerrainWorld.new()
	add_child(w)
	w.setup(vol)
	ok(w.total_triangles() > 0, "the carved volume still meshes")
	# the path the game and the network use (TerrainWorld.dig_*): a corner request with full power
	w.dig_sphere(Vector3(0, 0, 0), 5.0, 99)
	w.dig_capsule(Vector3(size.x, size.y, size.z), Vector3(size.x - 3.0, size.y - 3.0, size.z - 3.0), 2.0, 99)
	ok(_shell_holes(vol, shell) == 0, "TerrainWorld.dig_sphere / dig_capsule at the corners also leave the shell solid")
	# generated caves are unchanged by the shell (these checksums were taken before the shell existed)
	var expect := {1: 2558064701, 2: 4275068821, 3: 3498893985, 42: 2530163255}   # hash of the density field only (the shape): taken before SHELL existed; rock types may change without moving a wall
	for seed in [1, 2, 3, 42]:
		var v := TerrainVolume.new(Vector3i(80, 32, 80), 0.5)
		var g := TerrainGenerator.new()
		g.generate(v, seed)
		print("BOUNDSTEST   generated seed %d checksum %d density %d shell holes %d" % [seed, v.checksum(), hash(v.density), _shell_holes(v, 2, 2)])
		ok(_shell_holes(v, 2, 2) == 0 and hash(v.density) == expect[seed], "generated cave seed %d is unchanged by the shell and has a closed outer shell" % seed)
	print("BOUNDSTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
