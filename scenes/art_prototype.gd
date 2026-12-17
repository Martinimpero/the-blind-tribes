extends Control
## Art-direction prototype: the same scene twice. Left: the physical world (lit models: what exists). Right: what a creature
## perceives of it (the real sensory shader outlines the geometry by rock type; the creatures are NOT drawn, except one that a sonar
## clash reveals for a moment as a pale silhouette). Models are blockouts built by tools/blender/make_prototype_models.py.
## Run from the menu (Advanced) or: godot --path . res://scenes/art_prototype.tscn   (ART_SHOT=file.png saves a picture and quits)
const MODELS := "res://assets/models/"
const RENDERER := preload("res://scripts/perception_renderer.gd")

func _ready() -> void:
	theme = UiTheme.make()
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.03)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_top = 40
	row.offset_bottom = -70
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	_panel(row, false, "THE PHYSICAL WORLD  (what exists)")
	_panel(row, true, "WHAT A CREATURE PERCEIVES  (what the player is shown)")
	var note := Label.new()
	note.text = "Models exist in the world; they never give vision. In the sensory view the rock is outlined by type (earth orange, masonry magenta), and the creatures are not drawn unless a sonar clash shows one for a moment."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	note.offset_top = -62
	note.offset_left = 16
	note.offset_right = -16
	add_child(note)
	var back := Button.new()
	back.text = "Back"
	back.position = Vector2(12, 6)
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(NetSession.MENU_SCENE))
	add_child(back)
	var shot := OS.get_environment("ART_SHOT")
	if shot != "":
		await get_tree().create_timer(2.0).timeout
		get_viewport().get_texture().get_image().save_png(shot)
		get_tree().quit()

func _panel(row: HBoxContainer, senses: bool, caption: String) -> void:
	var holder := Control.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(holder)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(svc)
	var vp := SubViewport.new()
	vp.own_world_3d = true                # each panel is its own world: the senses panel must not see the lit one
	vp.msaa_3d = Viewport.MSAA_4X if not senses else Viewport.MSAA_DISABLED
	svc.add_child(vp)
	_world(vp, senses)
	var l := Label.new()
	l.text = caption
	l.position = Vector2(10, 6)
	l.add_theme_color_override("font_color", UiTheme.ACCENT)
	holder.add_child(l)

## The creatures are rigged: show them mid-animation (the sheet in docs/phase2 shows all eleven).
func _play(n: Node, anim: String, at: float = 0.0) -> void:
	var ap := n.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null and ap.has_animation(anim):
		ap.play(anim)
		ap.seek(at * ap.get_animation(anim).length, true)
		if at > 0.0:
			ap.pause()

func _model(name: String, pos: Vector3, scale: float, yaw: float) -> Node3D:
	var n: Node3D = (load(MODELS + name + ".glb") as PackedScene).instantiate()
	n.position = pos
	n.scale = Vector3.ONE * scale
	n.rotation.y = yaw
	return n

func _world(vp: SubViewport, senses: bool) -> void:
	var root := Node3D.new()
	vp.add_child(root)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 2.6, 7.2)
	cam.fov = 58.0
	root.add_child(cam)
	cam.look_at_from_position(cam.position, Vector3(0, 1.3, 0))
	var pieces: Array = []
	# ground and a back wall (rock), the ruin in the middle, two rocks, a tribe creature near and a hunter far
	var ground := MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = Vector2(20, 14)
	ground.mesh = gm
	ground.position = Vector3(0, 0, -1)
	var wall := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(20, 7, 0.6)
	wall.mesh = wm
	wall.position = Vector3(0, 3.5, -5.5)
	pieces += [ground, wall]
	var arch := _model("ruin_arch", Vector3(0, 0, -2.2), 1.0, 0.0)
	var r1 := _model("rock_a", Vector3(-4.2, 0, -1.8), 1.2, 0.5)
	var r2 := _model("rock_a", Vector3(4.6, 0, -2.6), 1.5, 2.2)
	var tribe := _model("tribe_mole", Vector3(-1.6, 0, 2.2), 1.15, 0.5)
	var hunter := _model("hunter_mole", Vector3(1.9, 0, -0.2), 1.45, -0.6)
	_play(tribe, "walk")
	_play(hunter, "strike", 0.45)
	for n in [arch, r1, r2, tribe, hunter]:
		root.add_child(n)
	for p in pieces:
		root.add_child(p)
	if not senses:
		env.background_color = Color(0.015, 0.014, 0.02)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.20, 0.18, 0.22)
		env.ambient_light_energy = 0.8
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		var e := WorldEnvironment.new()
		e.environment = env
		root.add_child(e)
		var key := OmniLight3D.new()
		key.position = Vector3(-1.0, 3.2, 3.2)
		key.light_color = Color(1.0, 0.72, 0.45)
		key.light_energy = 6.0
		key.omni_range = 14.0
		root.add_child(key)
		var rim := OmniLight3D.new()
		rim.position = Vector3(3.0, 2.0, -4.0)
		rim.light_color = Color(0.45, 0.6, 1.0)
		rim.light_energy = 3.0
		rim.omni_range = 12.0
		root.add_child(rim)
		var gmat := StandardMaterial3D.new()
		gmat.albedo_color = Color(0.30, 0.22, 0.16)
		gmat.roughness = 1.0
		ground.material_override = gmat
		var wmat := StandardMaterial3D.new()
		wmat.albedo_color = Color(0.20, 0.17, 0.15)
		wmat.roughness = 1.0
		wall.material_override = wmat
		return
	# --- the senses panel: the geometry is black, the sensory shader outlines it by material, creatures are hidden ---
	var e2 := WorldEnvironment.new()
	e2.environment = env
	root.add_child(e2)
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color.BLACK
	for n in [arch, r1, r2]:
		_override(n, black)
	ground.material_override = black
	wall.material_override = black
	tribe.visible = false
	hunter.visible = false
	var ghost := _model("tribe_mole", tribe.position, 1.15, 0.5)      # what a sonar clash would show: a flat pale silhouette
	var gh := StandardMaterial3D.new()
	gh.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gh.albedo_color = Color(0.75, 0.88, 1.0, 0.55)
	gh.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_override(ghost, gh)
	root.add_child(ghost)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/perception.gdshader")
	mat.set_shader_parameter("reveal_all", 1.0)
	mat.set_shader_parameter("mem_on", 0.0)
	mat.set_shader_parameter("edge_threshold", 0.012)
	mat.set_shader_parameter("near_opacity", 0.0)
	_set_materials(mat)
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	quad.mesh = qm
	quad.material_override = mat
	quad.extra_cull_margin = 16384.0
	cam.add_child(quad)

func _override(n: Node, m: Material) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_override = m
	for c in n.get_children():
		_override(c, m)

## One material per place: masonry for the ruin, soft rock for the rocks, earth for everything else (a small 3D texture the shader reads).
func _set_materials(mat: ShaderMaterial) -> void:
	var nx := 40
	var ny := 16
	var nz := 28
	var vox := 0.5
	var origin := Vector3(-10.0, -0.5, -7.0)
	var imgs: Array[Image] = []
	for y in ny:
		var im := Image.create(nx + 1, nz + 1, false, Image.FORMAT_R8)
		for z in nz + 1:
			for x in nx + 1:
				var w := origin + Vector3(x, y, z) * vox
				var m := 0
				if absf(w.x) < 3.4 and w.z > -3.6 and w.z < -0.6:
					m = 4                                   # the ruin: masonry
				elif (w.x < -2.8 and w.x > -5.8 and w.z > -3.5 and w.z < -0.5 and w.y < 3.0) or (w.x > 3.0 and w.x < 6.4 and w.z > -4.4 and w.z < -0.8 and w.y < 3.5):
					m = 2                                   # the rocks: soft rock
				elif w.y > 3.0:
					m = 3                                   # the high wall: hard rock
				im.set_pixel(x, z, Color(float(m) / 255.0, 0, 0))
		imgs.append(im)
	var tex := ImageTexture3D.new()
	tex.create(Image.FORMAT_R8, nx + 1, nz + 1, ny, false, imgs)
	mat.set_shader_parameter("mat_tex", tex)
	mat.set_shader_parameter("mat_dims", Vector3(nx + 1, ny, nz + 1))
	mat.set_shader_parameter("mat_offset", -origin)
	mat.set_shader_parameter("mat_voxel", vox)
	mat.set_shader_parameter("mat_on", 1.0)
	mat.set_shader_parameter("mat_col", RENDERER.MAT_COLOURS)
