extends SceneTree
## Dev tool: draws a top-down plan of each authored map (open cells by material, as the sonar would colour them) into assets/ui/map_N.png
## for the lobby. Run: godot --headless --path . --script res://tests/make_map_thumbs.gd
const COL := [Color(0.55, 0.40, 0.26), Color(0.62, 0.52, 0.34), Color(0.48, 0.47, 0.50), Color(0.38, 0.40, 0.46), Color(0.72, 0.66, 0.52)]

func _init() -> void:
	for id in [1, 2, 3, 4]:
		var vol := TerrainVolume.new(AuthoredMap.dims(id))
		var gen := TerrainGenerator.new()
		AuthoredMap.build(vol, gen, id * 1000)
		var d := AuthoredMap.dims(id)
		var img := Image.create(d.x, d.z, false, Image.FORMAT_RGB8)
		for z in d.z:
			for x in d.x:
				var c := Color(0.045, 0.04, 0.05)
				var open := 0
				var mat := 0
				for y in d.y:
					var i := vol.idx(x, y, z)
					if vol.density[i] < 0.0:
						open += 1
					else:
						mat = vol.material[i]
				if open > 0:
					var base: Color = COL[clampi(mat, 0, 4)]
					c = base.darkened(clampf(1.0 - open / 8.0, 0.0, 0.6) * 0.5)
				img.set_pixel(x, z, c)
		var scale := 400.0 / float(d.x)
		img.resize(400, int(d.z * scale), Image.INTERPOLATE_BILINEAR)
		img.save_png("res://assets/ui/map_%d.png" % id)
		print("thumb ", id, " ", d)
	quit()
