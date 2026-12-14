extends Node
## The rock must read as geology once it is coloured: on the surface of the generated caves each material is a real share of the
## walls (nothing vanishes, nothing swallows everything), and neighbouring wall cells are mostly the same material (big regions and
## layers, not confetti).
## Run: godot --headless --path . res://tests/geology_test.tscn
var failed := 0

func ok(c: bool, what: String) -> void:
	if not c:
		failed += 1
	print("GEOTEST %s: %s" % ["ok  " if c else "FAIL", what])

func _ready() -> void:
	var tot := [0, 0, 0, 0, 0]
	var pairs := 0
	var diff := 0
	for sd in [1, 2, 3, 4, 5, 6]:
		var prof := TerrainGenerator.profile_for(sd)
		var vol := TerrainVolume.new(Vector3i(prof["gw"], 32, prof["gh"]), 0.5)
		var gen := TerrainGenerator.new()
		gen.generate(vol, sd, int(prof["rooms"]), true)
		var surf := {}
		for z in range(1, vol.nz):
			for y in range(1, vol.ny):
				for x in range(1, vol.nx):
					var i := vol.idx(x, y, z)
					if vol.density[i] <= 0.0:
						continue
					if vol.density[vol.idx(x + 1, y, z)] <= 0.0 or vol.density[vol.idx(x - 1, y, z)] <= 0.0 or vol.density[vol.idx(x, y + 1, z)] <= 0.0 \
							or vol.density[vol.idx(x, y - 1, z)] <= 0.0 or vol.density[vol.idx(x, y, z + 1)] <= 0.0 or vol.density[vol.idx(x, y, z - 1)] <= 0.0:
						surf[Vector3i(x, y, z)] = int(vol.material[i])
		for c in surf:
			tot[surf[c]] += 1
			for d in [Vector3i(1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 1, 0)]:
				if surf.has(c + d):
					pairs += 1
					if surf[c + d] != surf[c]:
						diff += 1
	var n: int = tot[0] + tot[1] + tot[2] + tot[3]
	print("GEOTEST surface cells %d  earth %.0f%%  sediment %.0f%%  soft %.0f%%  hard %.0f%%  neighbour mismatch %.1f%%" % [n, 100.0 * tot[0] / n, 100.0 * tot[1] / n, 100.0 * tot[2] / n, 100.0 * tot[3] / n, 100.0 * diff / maxi(pairs, 1)])
	for k in 4:
		ok(float(tot[k]) / n > 0.06 and float(tot[k]) / n < 0.6, "material %d is a real share of the walls (%.0f%%)" % [k, 100.0 * tot[k] / n])
	ok(float(diff) / maxi(pairs, 1) < 0.10, "neighbouring wall cells are mostly the same rock (%.1f%% change)" % (100.0 * diff / maxi(pairs, 1)))
	print("GEOTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
