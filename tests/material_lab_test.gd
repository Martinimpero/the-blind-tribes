extends Node
## Textured sensory terrain prototype: off by default, switchable, and the lab repaints the walls with all five materials without
## touching the geometry (density) or what each material is worth when dug (hardness comes from the material).
## The look itself needs a window and human eyes (docs/MATERIALS.md). Run: godot --headless --path . res://tests/material_lab_test.tscn
var failed := 0
var t := 0.0
var lab: Node
var d0 := PackedFloat32Array()
func ok(c: bool, m: String) -> void:
	print("MATLAB %s: %s" % ["ok  " if c else "FAIL", m])
	if not c:
		failed += 1
func _ready() -> void:
	ok(AudioPrefs.get_flag("tex_terrain", false) == false or FileAccess.file_exists("user://audio.cfg"), "the textured look is off unless the player turns it on")
	var src := FileAccess.get_file_as_string("res://shaders/perception.gdshader")
	for f in ["pat_earth", "pat_sediment", "pat_soft", "pat_hard", "pat_masonry"]:
		ok(src.contains("float %s(" % f), "the shader has a distinct pattern: %s" % f)
	ok(src.contains("uniform float tex_on = 0.0"), "off by default in the shader too")
	lab = load("res://scenes/material_lab.tscn").instantiate() if ResourceLoader.exists("res://scenes/material_lab.tscn") else MaterialLab.new()
	add_child(lab)
func _physics_process(delta: float) -> void:
	t += delta
	if t < 3.0:
		return
	var rend := MaterialLab.find_renderer(lab)
	ok(rend != null, "the lab has the perception renderer")
	if rend == null:
		get_tree().quit(1)
		return
	var vol: TerrainVolume = rend.cave.volume
	var seen := {}
	for m in vol.material:
		seen[m] = true
	ok(seen.size() == 5, "all five materials are in the world (%d)" % seen.size())
	ok(float(rend._mat.get_shader_parameter("tex_on")) == 1.0, "the lab switches the textured look on")
	rend.set_textured(false)
	ok(float(rend._mat.get_shader_parameter("tex_on")) == 0.0, "and it can be switched off")
	# repainting changes materials only
	var before := vol.density.duplicate()
	MaterialLab.repaint(rend.cave, rend.cave._world(Vector3(20, 2, 20)), 6.0)
	ok(before == vol.density, "repainting never changes the shape of the cave")
	ok(vol.hardness_at(10, 10, 10) == TerrainVolume.HARDNESS[vol.material[vol.idx(10, 10, 10)]], "hardness follows the material")
	ok(get_tree().get_nodes_in_group("predator").is_empty(), "the lab has no hunter")
	print("MATLAB DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
