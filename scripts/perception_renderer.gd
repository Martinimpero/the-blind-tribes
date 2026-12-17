extends Node
## Black world, near-field contours, pulse contour waves (up to 8 active), silhouettes,
## ghosts and contact sense (Spec F). The line drawing is a post-process shader
## (shaders/perception.gdshader) on a full-screen quad parented to the camera.
##
## Rules that prevent accidental vision: lines only; nothing beyond the reveal radius;
## nothing without line of sight from the pulser (the host snapshots creatures, and the
## visibility mask below is computed with raycasts from the pulse origin).

const Tuning = preload("res://resources/tuning.gd")
const SE = preload("res://scripts/sensory_event.gd")
const DevLabels = preload("res://scripts/dev_labels.gd")
const Propagation = preload("res://scripts/propagation.gd")

const MAX_PULSES := 8
const MAX_PINGS := 12

var T := Tuning.get_default() as Tuning
var cave: Node3D
var player: Node3D
var camera: Camera3D

var _mat := ShaderMaterial.new()
var _vis_image: Image
var _vis_tex: ImageTexture
var _mem_image: Image          # M6: per cell, the clock time you last saw it with your own click or call (0 = never)
var _mem_tex: ImageTexture
var _pulse_a := PackedVector4Array()
var _pulse_b := PackedVector4Array()
var _next_slot: int = 0
var _ping_a := PackedVector4Array()
var _ping_b := PackedVector4Array()
var _ping_c := PackedVector4Array()
var _next_ping: int = 0
var _silhouettes: Array = []  # {node, start, fade}
var _contacts: Dictionary = {}  # entity id -> MeshInstance3D
var _close: Dictionary = {}     # entity id -> MeshInstance3D: another player seen at close range while it makes noise
var _noise_t: Dictionary = {}   # entity id -> seconds (ticks) of the last sound from it that I heard or felt

func _clock() -> float:
	return Time.get_ticks_msec() / 1000.0

func setup(p_camera: Camera3D, p_cave: Node3D, p_player: Node3D) -> void:
	camera = p_camera
	cave = p_cave
	player = p_player
	_mat.shader = load("res://shaders/perception.gdshader")
	_vis_image = Image.create(cave.GW, cave.GH * MAX_PULSES, false, Image.FORMAT_R8)
	_vis_tex = ImageTexture.create_from_image(_vis_image)
	_mem_image = Image.create(cave.GW, cave.GH, false, Image.FORMAT_RF)
	_mem_tex = ImageTexture.create_from_image(_mem_image)
	_mat.set_shader_parameter("mem_tex", _mem_tex)
	_mat.set_shader_parameter("mem_opacity", T.memory_opacity)
	_mat.set_shader_parameter("mem_floor", T.memory_floor)
	_mat.set_shader_parameter("mem_fade", T.memory_fade_s)
	_mat.set_shader_parameter("mem_on", 1.0 if AudioPrefs.get_flag("memory", true) else 0.0)
	for i in MAX_PULSES:
		_pulse_a.append(Vector4.ZERO)
		_pulse_b.append(Vector4.ZERO)
	for i in MAX_PINGS:
		_ping_a.append(Vector4.ZERO)
		_ping_b.append(Vector4.ZERO)
		_ping_c.append(Vector4(1.0, 1.0, 1.0, 1.0))
	_mat.set_shader_parameter("ping_a", _ping_a)
	_mat.set_shader_parameter("ping_b", _ping_b)
	_mat.set_shader_parameter("ping_c", _ping_c)
	_mat.set_shader_parameter("vis_tex", _vis_tex)
	_mat.set_shader_parameter("grid_origin", Vector2(cave.X0, cave.Z0))
	_mat.set_shader_parameter("grid_size", Vector2(cave.GW * cave.CELL, cave.GH * cave.CELL))
	_mat.set_shader_parameter("contour", 0.4 if cave.has_method("is_terrain") and cave.is_terrain() else 0.0)
	_mat.set_shader_parameter("near_radius", T.nearfield_radius)
	_mat.set_shader_parameter("reveal_all", 1.0 if NetSession.demo_level else 0.0)
	var pool_arr: Array = []
	for _i in 64:
		pool_arr.append(Vector4.ZERO)
	var pools: Array = cave.all_water() if cave.has_method("all_water") else (cave.get("pools") if cave.get("pools") != null else [])
	var np := mini(pools.size(), 64)
	for i in np:
		var pl: Dictionary = pools[i]
		# the floor of the basin crosses the water surface where its depth profile reaches the waterline
		var frac := clampf(2.0 * (-float(pl["surface"])) / float(pl["depth"]) - 1.0, -1.0, 1.0)
		var wl: float = float(pl["r"]) * acos(frac) / PI
		pool_arr[i] = Vector4(pl["pos"].x, pl["surface"], pl["pos"].z, wl)
	_mat.set_shader_parameter("pool_a", pool_arr)
	_mat.set_shader_parameter("pool_n", np)
	_setup_material_colours()
	set_textured(AudioPrefs.get_flag("textured", true))
	_mat.set_shader_parameter("near_opacity", T.nearfield_opacity)
	_mat.set_shader_parameter("edge_threshold", T.edge_threshold)
	_push_pulses()
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = _mat
	mi.extra_cull_margin = 16384.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(mi)

## Colour of an outline by what the surface is made of. Sound rings stay white, so they cannot be mistaken for the map.
const MAT_COLOURS := [
	Color(0.56, 0.37, 0.22),  # earth: dark soil brown (luminance 0.40)
	Color(0.86, 0.72, 0.44),  # sediment: bright sand (0.73)
	Color(0.50, 0.60, 0.46),  # soft rock: mossy green-grey (0.57)
	Color(0.55, 0.66, 0.80),  # hard rock: pale slate blue (0.65)
	Color(0.50, 0.42, 0.58),  # masonry: dusky lilac (0.45)
# The five differ in brightness as well as hue, so they stay apart for players who cannot tell the hues; the patterns do the rest.
]
# Water is cyan (see perception.gdshader). Every material is also told apart by its PATTERN, not only its colour.

## The textured sensory terrain (the default; the audio panel can switch it off, see docs/MATERIALS.md).
func set_textured(on: bool) -> void:
	_mat.set_shader_parameter("tex_on", 1.0 if on else 0.0)

func _setup_material_colours() -> void:
	var vol = cave.get("volume") if cave != null else null
	if vol == null or not (vol is TerrainVolume):
		_mat.set_shader_parameter("mat_on", 0.0)
		return
	var w: int = vol.nx + 1
	var h: int = vol.nz + 1
	var layers: Array[Image] = []
	for y in vol.ny + 1:
		var data := PackedByteArray()
		data.resize(w * h)
		for z in h:
			for x in w:
				data[x + w * z] = vol.material[vol.idx(x, y, z)]
		layers.append(Image.create_from_data(w, h, false, Image.FORMAT_R8, data))
	var tex := ImageTexture3D.new()
	tex.create(Image.FORMAT_R8, w, h, vol.ny + 1, false, layers)
	_mat.set_shader_parameter("mat_tex", tex)
	_mat.set_shader_parameter("mat_dims", Vector3(w, vol.ny + 1, h))
	_mat.set_shader_parameter("mat_offset", Vector3(0.0, float(cave.get("FLOOR")), 0.0))
	_mat.set_shader_parameter("mat_voxel", vol.voxel)
	var cols := PackedVector3Array()
	for c in MAT_COLOURS:
		cols.append(Vector3(c.r, c.g, c.b))
	_mat.set_shader_parameter("mat_col", cols)
	_mat.set_shader_parameter("mat_on", 1.0)

func _push_pulses() -> void:
	_mat.set_shader_parameter("pulse_a", _pulse_a)
	_mat.set_shader_parameter("pulse_b", _pulse_b)

## A short sonar ring left on nearby surfaces by a sound. kind 1 = air (any surface),
## kind 2 = tremor (floor only, double ring).
## Rings of the same kind that would start on top of each other (a run of footsteps, two sounds from one place) are merged: the
## newer one is dropped, so a busy moment does not turn the map into a tangle of overlapping circles. Returns false when merged.
const RING_MERGE_DIST := 1.6
const RING_MERGE_S := 0.5
var _recent_rings: Array = []   # {pos, kind, t}

func add_ping(center: Vector3, max_radius: float, strength: float, kind: int, duration: float = 0.9,
		color: Color = Color(1.0, 1.0, 1.0), label: String = "") -> bool:
	var now_t := _clock()
	_recent_rings = _recent_rings.filter(func(r: Dictionary) -> bool: return now_t - float(r["t"]) < RING_MERGE_S)
	for r in _recent_rings:
		if int(r["kind"]) == kind and (r["pos"] as Vector3).distance_to(center) < RING_MERGE_DIST and strength <= float(r["s"]) + 0.05:
			return false          # a stronger sound from the same place still gets its ring
	_recent_rings.append({"pos": center, "kind": kind, "t": now_t, "s": strength})
	var slot := _next_ping
	_next_ping = (_next_ping + 1) % MAX_PINGS
	_ping_a[slot] = Vector4(center.x, center.y, center.z, max_radius)
	_ping_b[slot] = Vector4(_clock(), duration, strength, float(kind))
	_ping_c[slot] = Vector4(color.r, color.g, color.b, 1.0)
	_mat.set_shader_parameter("ping_c", _ping_c)
	if label != "":
		var l := DevLabels.make(label, color, 0.4)
		add_child(l)
		l.top_level = true
		l.global_position = center + Vector3.UP * 0.4
		get_tree().create_timer(duration).timeout.connect(l.queue_free)
	_mat.set_shader_parameter("ping_a", _ping_a)
	_mat.set_shader_parameter("ping_b", _ping_b)
	return true

## Called by PlayerPerception for pulses this player receives the reveal for.
## CPU cost of every pulse this peer processed: [reveal radius m, ms, source id] (profiling).
var pulse_log: Array = []

func add_pulse(ev) -> void:
	if ev.source_id == player.entity_id:
		clear_marks()  # each click replaces what the last one showed
	var slot := _next_slot
	_next_slot = (_next_slot + 1) % MAX_PULSES
	var t0 := Time.get_ticks_usec()
	var start := _clock()
	_pulse_a[slot] = Vector4(ev.origin.x, ev.origin.y, ev.origin.z, ev.reveal_radius)
	_pulse_b[slot] = Vector4(start, ev.pulse_fade, T.reveal_wave_speed, 1.0)
	_write_visibility(slot, ev.origin, ev.reveal_radius, ev.source_id == player.entity_id)
	_push_pulses()
	pulse_log.append([ev.reveal_radius, (Time.get_ticks_usec() - t0) / 1000.0, ev.source_id])
	for entry in ev.revealed:
		_spawn_silhouette(entry, start + float(entry.get("delay", 0.0)), float(entry.get("solid", ev.pulse_fade)), ev.origin, ev.reveal_radius, float(entry.get("ghost", -1.0)))

## A live marker of another player, shown for `fade` seconds (sonar clash). It follows the player while the line from `origin`
## stays clear, like the markers of the old creature reveal.
func show_player_marker(id: int, origin: Vector3, radius: float, fade: float) -> void:
	var e = SensoryBus.entities.get(id)
	if e == null or not is_instance_valid(e):
		return
	var entry := {"id": id, "faction": e.get("faction"), "color": e.get("marker_color"),
		"pos": (e as Node3D).global_position, "size": e.get("size_class")}
	_spawn_silhouette(entry, _clock(), fade, origin, radius, 2.0)   # a short ghost only: a clash is a glimpse, not a track

## Removes every pulse contour, creature marker and ghost left by earlier pulses.
func clear_marks() -> void:
	for i in MAX_PULSES:
		_pulse_a[i] = Vector4.ZERO
		_pulse_b[i] = Vector4.ZERO
	_push_pulses()
	for entry in _silhouettes:
		(entry["node"] as Node).queue_free()
	_silhouettes.clear()

## Marks the cells the pulser can see (raycast from the origin), then dilates by one cell
## so the wall faces bordering visible floor are drawn too.
func _write_visibility(slot: int, origin: Vector3, radius: float, remember: bool = false) -> void:
	var gw: int = cave.GW
	var gh: int = cave.GH
	var base := slot * gh
	_vis_image.fill_rect(Rect2i(0, base, gw, gh), Color(0, 0, 0, 1))
	var c: Vector2i = cave.world_to_cell(origin)
	var span := int(ceil(radius / cave.CELL)) + 1
	var seen := {}
	for dj in range(-span, span + 1):
		for di in range(-span, span + 1):
			var i := c.x + di
			var j := c.y + dj
			if cave.has_method("sight_points"):
				# generated terrain: every stretch of open air counts, including dug ramps and tunnels
				var cc: Vector3 = cave.cell_center(Vector2i(i, j))
				if Vector2(cc.x - origin.x, cc.z - origin.z).length() > radius:
					continue
				for sp in cave.sight_points(i, j, origin.y):
					if Propagation.has_los(origin, sp):
						seen[Vector2i(i, j)] = true
						break
				continue
			if not cave.is_open(i, j):
				continue
			var center: Vector3 = cave.cell_center(Vector2i(i, j))
			center.y = minf(0.3, cave.ceiling_at(i, j) * 0.5)
			if Vector2(center.x - origin.x, center.z - origin.z).length() > radius:
				continue
			if Propagation.has_los(origin, center):
				seen[Vector2i(i, j)] = true
	var pools = cave.all_water() if cave.has_method("all_water") else cave.get("pools")
	if pools != null:
		# a pool is seen when the waterline is: its centre cell counts as visible if a point just above the water is in sight
		for pl in pools:
			var above := Vector3(pl["pos"].x, float(pl["surface"]) + 0.4, pl["pos"].z)
			if Vector2(above.x - origin.x, above.z - origin.z).length() - float(pl["r"]) <= radius and Propagation.has_los(origin, above):
				seen[cave.world_to_cell(above)] = true
	for cell in seen:
		for dj in range(-1, 2):
			for di in range(-1, 2):
				var x: int = cell.x + di
				var y: int = cell.y + dj
				if x >= 0 and y >= 0 and x < gw and y < gh:
					_vis_image.set_pixel(x, base + y, Color(1, 1, 1, 1))
					if remember:
						_mem_image.set_pixel(x, y, Color(maxf(_clock(), 0.001), 0, 0, 1))
	_vis_tex.update(_vis_image)
	if remember:
		_mem_tex.update(_mem_image)

func _tag_text(e, faction: int) -> String:
	if e != null and is_instance_valid(e) and e.has_method("dev_label"):
		return e.dev_label()
	return ["TRIBE", "PREY", "HOSTILE", "WORLD"][faction]

## Outlines are one neutral colour in normal play; faction colours are a development aid
## (dev mode, F3), so players learn to tell creatures by sound, not by colour.
const NEUTRAL := Color(0.85, 0.92, 1.0)

func _marker_color(faction: int, tint) -> Color:
	if not DevLabels.on:
		return NEUTRAL
	return tint if tint != null else _faction_color(faction)

func _face(mi: MeshInstance3D, e: Node3D) -> void:
	if float(mi.get_meta("lift")) == 0.0:
		mi.rotation.y = e.global_rotation.y
	_animate(mi, e)

## Which of the rig's animations fits what the creature is doing right now (the models are a rigged skeleton; the capsule fallback has none).
static func anim_for(e: Node) -> String:
	if float(e.get("hit_fx_left") if e.get("hit_fx_left") != null else 0.0) > 0.0:
		return "hit"
	if float(e.get("_lunge_time") if e.get("_lunge_time") != null else 0.0) > 0.0:
		return "strike"
	if e.get("clinging") == true:
		return "cling"
	if e.get("gliding") == true:
		return "glide"
	if e.get("digging_now") == true:
		return "dig"
	var v: Vector3 = e.get("velocity") if e.get("velocity") is Vector3 else Vector3.ZERO
	if e is CharacterBody3D and not (e as CharacterBody3D).is_on_floor() and v.y < -3.0:
		return "fall"
	var h := Vector2(v.x, v.z).length()
	if e.get("crawling") == true:
		return "crawl" if h > 0.3 else "idle"
	if h > 5.0:
		return "run"
	return "walk" if h > 0.5 else "idle"

func _animate(mi: MeshInstance3D, e: Node) -> void:
	if not mi.has_meta("ap") or e == null:
		return
	var ap: AnimationPlayer = mi.get_meta("ap")
	var want := anim_for(e)
	if ap.current_animation != want:
		ap.play(want, 0.12)

func _retint(mi: MeshInstance3D) -> void:
	(mi.material_override as ShaderMaterial).set_shader_parameter("tint",
		_marker_color(mi.get_meta("faction"), mi.get_meta("tint") if mi.has_meta("tint") else null))

func _faction_color(faction: int) -> Color:
	match faction:
		SE.Faction.PREY: return Color(0.2, 1.0, 0.3)
		SE.Faction.PREDATOR: return Color(1.0, 0.15, 0.1)
		_: return Color(0.6, 0.85, 1.0)

## The creature models (a tribe mole for hiders and critters, a larger ridged one for the hunter) are drawn through the same
## outline shader as the old capsules: a rim and a faint body, depth tested, so they are a silhouette effect only and never give
## conventional vision. Small prey (size 0) keep the plain capsule.
static var _mesh_cache: Dictionary = {}
static func _creature_mesh(size_class: int, faction: int) -> Mesh:
	if size_class == 0:
		return null
	var key := "hunter_mole" if faction == SE.Faction.PREDATOR else "tribe_mole"
	if not _mesh_cache.has(key):
		var ps := load("res://assets/models/%s.glb" % key) as PackedScene
		var found: Mesh = null
		if ps != null:
			var root := ps.instantiate()
			var stack: Array = [root]
			while not stack.is_empty() and found == null:
				var n: Node = stack.pop_back()
				if n is MeshInstance3D:
					found = (n as MeshInstance3D).mesh
				stack.append_array(n.get_children())
			root.free()
		_mesh_cache[key] = found
	return _mesh_cache[key]

static var _scene_cache: Dictionary = {}
## A fresh copy of the rigged creature (skeleton, skinned mesh, animation player) or null when the model has no rig.
static func _rig_instance(faction: int) -> Node3D:
	var key := "hunter_mole" if faction == SE.Faction.PREDATOR else "tribe_mole"
	if not _scene_cache.has(key):
		_scene_cache[key] = load("res://assets/models/%s.glb" % key)
	var ps := _scene_cache[key] as PackedScene
	if ps == null:
		return null
	var root := ps.instantiate() as Node3D
	var found: MeshInstance3D = null
	var stack: Array = [root]
	while not stack.is_empty() and found == null:
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).skin != null:
			found = n
		stack.append_array(n.get_children())
	var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if found == null or ap == null:
		root.free()
		return null
	root.set_meta("mi", found)
	root.set_meta("ap", ap)
	return root

## Creature marker: glowing outline, tinted by faction (prey green, hostile red).
func _make_silhouette(size_class: int, alpha: float, faction: int, tint = null) -> MeshInstance3D:
	var col: Color = _marker_color(faction, tint)
	var scale_by: float = [0.2, 0.3, 0.6][size_class]
	var mesh: Mesh = _creature_mesh(size_class, faction)
	var lift := 0.0
	if mesh == null:
		var cap := CapsuleMesh.new()
		cap.radius = scale_by
		cap.height = scale_by * 3.0
		mesh = cap
		lift = scale_by * 1.5
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/outline.gdshader")
	m.set_shader_parameter("tint", col)
	m.set_shader_parameter("alpha", alpha)
	var rig: Node3D = _rig_instance(faction) if (lift == 0.0 and size_class > 0) else null
	var mi: MeshInstance3D = rig.get_meta("mi") if rig != null else MeshInstance3D.new()
	if rig != null:
		mi.set_meta("ap", rig.get_meta("ap"))
		(rig.get_meta("ap") as AnimationPlayer).play("idle")
	else:
		mi.mesh = mesh
	mi.material_override = m
	mi.set_meta("faction", faction)
	mi.set_meta("tint", tint)
	mi.set_meta("lift", lift)
	if lift == 0.0:
		var k: float = [0.25, 0.38, 0.88][size_class]       # a hunter is more than twice a hider in length and height, and the models differ in shape too
		mi.scale = Vector3.ONE * k
	mi.top_level = true
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tag := DevLabels.make("", col, scale_by * 2.2 + 0.3)
	tag.name = "Tag"
	if lift == 0.0:
		tag.scale = Vector3.ONE / mi.scale.x           # the model is scaled; the label is not
		tag.position.y = (scale_by * 2.2 + 0.3) / mi.scale.x
	mi.add_child(tag)
	if rig != null:
		add_child(rig)
		mi.tree_exited.connect(rig.queue_free)         # freeing the marker frees its skeleton and animation player with it
	else:
		add_child(mi)
	return mi

func _spawn_silhouette(entry: Dictionary, start: float, fade: float, origin: Vector3, radius: float, ghost_s: float = -1.0) -> void:
	var mi := _make_silhouette(entry["size"], 1.0, entry.get("faction", SE.Faction.TRIBE), entry.get("color"))
	mi.global_position = (entry["pos"] as Vector3) + Vector3.UP * float(mi.get_meta("lift"))
	var src_e = SensoryBus.entities.get(entry["id"])
	if src_e is Node3D and is_instance_valid(src_e):
		_face(mi, src_e)
	(mi.get_node("Tag") as Label3D).text = _tag_text(SensoryBus.entities.get(entry["id"]), entry.get("faction", 0))
	_silhouettes.append({"node": mi, "start": start, "fade": fade, "id": entry["id"], "origin": origin, "radius": radius, "ghost": ghost_s if ghost_s > 0.0 else T.ghost_fade})

## F6 switches the explored-area memory (the setting is saved with the audio panel's).
func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6:
		AudioPrefs.set_flag("memory", not AudioPrefs.get_flag("memory", true))
		AudioPrefs.save()

## Forgets everything seen so far (tests).
func clear_memory() -> void:
	_mem_image.fill(Color(0, 0, 0, 1))
	_mem_tex.update(_mem_image)

## When this cell was last seen by this player (clock seconds), 0 if never.
func memory_at(cell: Vector2i) -> float:
	if cell.x < 0 or cell.y < 0 or cell.x >= cave.GW or cell.y >= cave.GH:
		return 0.0
	return _mem_image.get_pixel(cell.x, cell.y).r

var _under := false

## Under water the player is blind: every contour, texture, silhouette and the remembered map are gone (the map is forgotten for good),
## and no pulse reaches the eyes. The sound rings (hearing) stay.
func _update_underwater() -> bool:
	var under: bool = player != null and player.has_method("is_submerged") and player.is_submerged() and not (player.get("dead") == true)
	if under != _under:
		_under = under
		_mat.set_shader_parameter("blind", 1.0 if under else 0.0)
		if under:
			# going under water you forget the map and every pulse, and lose the creatures you were sensing
			clear_marks()
			clear_memory()
			for id in _contacts.keys():
				(_contacts[id] as Node).queue_free()
			_contacts.clear()
			for id in _close.keys():
				(_close[id] as Node).queue_free()
			_close.clear()
	return under

func is_blind() -> bool:
	return _under

func _process(_delta: float) -> void:
	var now := _clock()
	if _update_underwater():
		_mat.set_shader_parameter("now", now)
		return
	_mat.set_shader_parameter("now", now)
	_mat.set_shader_parameter("mem_on", 1.0 if AudioPrefs.get_flag("memory", true) else 0.0)
	var dirty := false
	for i in MAX_PULSES:
		if _pulse_b[i].w > 0.5 and now - _pulse_b[i].x >= _pulse_b[i].y:
			_pulse_b[i] = Vector4.ZERO
			dirty = true
	if dirty:
		_push_pulses()
	# Silhouettes: solid for the contour duration, then a ghost fading over ghost_fade.
	for entry in _silhouettes.duplicate():
		var age: float = now - entry["start"]
		var mi: MeshInstance3D = entry["node"]
		var alpha := 1.0
		_retint(mi)
		if age < 0.0:
			mi.visible = false          # the wave has not reached it yet
			continue
		if age <= entry["fade"]:
			_follow(entry, mi)
		else:
			mi.visible = true
		if age > entry["fade"]:
			alpha = T.ghost_opacity * (1.0 - (age - entry["fade"]) / float(entry["ghost"]))
		if alpha <= 0.0:
			mi.queue_free()
			_silhouettes.erase(entry)
		else:
			(mi.material_override as ShaderMaterial).set_shader_parameter("alpha", alpha)
	_update_contacts()
	_update_close_sight()

## While the pulse lasts the marker follows its creature, but only while the pulse origin
## still has line of sight within the reveal radius; otherwise it is hidden, never leaked.
func _follow(entry: Dictionary, mi: MeshInstance3D) -> void:
	var e = SensoryBus.entities.get(entry["id"])
	if e == null or not is_instance_valid(e):
		return
	var pos: Vector3 = (e as Node3D).global_position
	var origin: Vector3 = entry["origin"]
	mi.visible = origin.distance_to(pos) <= float(entry["radius"]) 		and Propagation.has_los(origin, pos + Vector3.UP * 0.3)
	mi.global_position = pos + Vector3.UP * float(mi.get_meta("lift"))
	_face(mi, e)
	(mi.get_node("Tag") as Label3D).text = _tag_text(e, 0)

func note_noise(id: int) -> void:
	_noise_t[id] = Time.get_ticks_msec() / 1000.0

## Close-range sight, both ways and for every role: another PLAYER within close_see_range, in line of sight, that is making noise right
## now (steps, a sonar click, a call, its voice) is drawn live as its model. Silent and still, it stays unseen; behind rock it stays unseen.
func _update_close_sight() -> void:
	var seen := {}
	var now := Time.get_ticks_msec() / 1000.0
	if player != null and player.get("dead") != true and not player.get("held") == true:
		for id in SensoryBus.entities:
			var e: Node3D = SensoryBus.entities[id]
			if e == player or not is_instance_valid(e) or not e.has_method("is_hunter") or e.get("dead") == true:
				continue
			if _contacts.has(id) or e.global_position.distance_to(player.global_position) > T.close_see_range:
				continue
			var t := maxf(float(_noise_t.get(id, -100.0)), float(VoiceChat.last_heard.get(id, -100.0)))
			if now - t > T.close_see_hold:
				continue
			if not Propagation.has_los(player.get_ear_position(), e.global_position + Vector3.UP * 0.3):
				continue
			seen[id] = true
			if not _close.has(id):
				_close[id] = _make_silhouette(e.get("size_class"), 0.85, e.get("faction"), e.get("marker_color"))
			var mi: MeshInstance3D = _close[id]
			mi.global_position = e.global_position + Vector3.UP * float(mi.get_meta("lift"))
			_face(mi, e)
			_retint(mi)
			(mi.get_node("Tag") as Label3D).text = _tag_text(e, e.get("faction"))
	for id in _close.keys():
		if not seen.has(id):
			(_close[id] as Node).queue_free()
			_close.erase(id)

## Contact sense: a creature within 1.0 m is drawn live, body only.
func _update_contacts() -> void:
	var seen := {}
	for id in SensoryBus.entities:
		var e: Node3D = SensoryBus.entities[id]
		if e == player or not is_instance_valid(e):
			continue
		if e.global_position.distance_to(player.global_position) > T.contact_range:
			continue
		seen[id] = true
		if not _contacts.has(id):
			_contacts[id] = _make_silhouette(e.get("size_class"), 0.7, e.get("faction"), e.get("marker_color"))
		var mi: MeshInstance3D = _contacts[id]
		mi.global_position = e.global_position + Vector3.UP * float(mi.get_meta("lift"))
		_face(mi, e)
		_retint(mi)
		(mi.get_node("Tag") as Label3D).text = "CONTACT: " + _tag_text(e, e.get("faction"))
	for id in _contacts.keys():
		if not seen.has(id):
			(_contacts[id] as Node).queue_free()
			_contacts.erase(id)
