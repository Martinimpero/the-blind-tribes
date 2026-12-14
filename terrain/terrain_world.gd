class_name TerrainWorld
extends Node3D
## Layer 2, world SYSTEMS for the terrain: owns the volume, builds one mesh and one collision
## body per chunk, and rebuilds only the chunks an excavation touched.
## Other systems (navigation, creature AI, sound and tremor propagation) subscribe to
## `terrain_changed(aabb)` and then re-read the volume (TerrainVolume.reachable, is_empty_at).

signal terrain_changed(aabb: AABB)

## Smooth the collision mesh of the GENERATED rock only (see TerrainMesher.relax). Chunks that were
## dug keep the raw mesh: smoothing perturbs narrow bends enough to jam a body in a 1.4 m tunnel
## (tests/tunnel_probe.gd), and a dug passage must stay as passable as it was dug.
const COLLISION_RELAX := true
const CHUNK := 16                     # cells per chunk edge

var volume: TerrainVolume
var mesher_kind: String = "surface_nets"   # "surface_nets" | "blocky"
var material: Material
var chunks: Dictionary = {}           # Vector3i -> {"body": StaticBody3D, "mi": MeshInstance3D, "tris": int}
var dirty: Dictionary = {}            # Vector3i -> true
var last_rebuild_ms: float = 0.0
var last_rebuilt_chunks: int = 0
## Budgeted mode (the real game): an edit only marks chunks dirty and returns at once; _process then
## rebuilds ONE dirty chunk per frame and runs queued jobs (navigation slabs) while under WORK_BUDGET_MS,
## so a bite costs several small frames instead of one 40 ms hitch. Tests and tools leave it off and
## get the old synchronous rebuild; `flush()` finishes everything immediately.
const WORK_BUDGET_MS := 4.0
var budgeted := false
var _jobs: Array[Callable] = []
var frame_work_max_ms := 0.0           # worst per-frame cost of budgeted work since the last reset
var work_sum := {"mesher": 0.0, "mesh": 0.0, "col": 0.0, "jobs": 0.0}   # lifetime totals (profiling)

## Queue a job (a Callable) to run within the frame budget (or at once when not budgeted).
func enqueue(job: Callable) -> void:
	if budgeted:
		_jobs.append(job)
	else:
		job.call()

func pending() -> int:
	return _jobs.size() + (dirty.size() if budgeted else 0)

## Finish all queued work now.
func flush() -> void:
	while not _jobs.is_empty():
		var j: Callable = _jobs.pop_front()
		j.call()
	rebuild_dirty()

func _process(_delta: float) -> void:
	if not budgeted or (dirty.is_empty() and _jobs.is_empty()):
		return
	var t0 := Time.get_ticks_usec()
	if not dirty.is_empty():
		var c: Vector3i = dirty.keys()[0]
		dirty.erase(c)
		_build_chunk(c)
		last_rebuilt_chunks += 1
	var tj := Time.get_ticks_usec()
	while not _jobs.is_empty() and (Time.get_ticks_usec() - t0) / 1000.0 < WORK_BUDGET_MS:
		var j: Callable = _jobs.pop_front()
		j.call()
	work_sum["jobs"] += (Time.get_ticks_usec() - tj) / 1000.0
	frame_work_max_ms = maxf(frame_work_max_ms, (Time.get_ticks_usec() - t0) / 1000.0)
## Cost breakdown of the latest edit (ms), for profiling: carve (volume), mesher (surface nets),
## mesh (SurfaceTool + normals), relax (collision smoothing), col (trimesh shape), listeners
## (everything connected to terrain_changed: navigation, acoustics, ...). Cheap: a few clock reads.
var prof := {"carve": 0.0, "mesher": 0.0, "mesh": 0.0, "relax": 0.0, "col": 0.0, "listeners": 0.0}

func setup(vol: TerrainVolume) -> void:
	volume = vol
	if material == null:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.45, 0.4, 0.34)
		m.roughness = 1.0
		m.cull_mode = BaseMaterial3D.CULL_BACK
		material = m
	for cz in chunk_count().z:
		for cy in chunk_count().y:
			for cx in chunk_count().x:
				dirty[Vector3i(cx, cy, cz)] = true
	rebuild_dirty()

var dug := {}                     # chunks touched by an edit: raw collision mesh
var dug_mask := {}                # 1 m cells (volume space) touched by an edit: steeper walking allowed there

## True when p (volume space) lies in or next to terrain that was dug (not generated).
func is_dug_near(p: Vector3) -> bool:
	return dug_mask.has(Vector3i(p.floor()))

func chunk_count() -> Vector3i:
	return Vector3i(ceili((volume.nx + 1) / float(CHUNK)), ceili((volume.ny + 1) / float(CHUNK)), ceili((volume.nz + 1) / float(CHUNK)))

## Excavation entry point: edits the data, marks the affected chunks, announces the change.
## Returns the number of samples removed (0 if the material resisted).
func dig_sphere(center: Vector3, radius: float, power: int = 2, rebuild_now: bool = true) -> int:
	var r: Dictionary = volume.carve_sphere(center, radius, power, TerrainVolume.SHELL)
	return _after_edit(r, rebuild_now)

func fill_sphere(center: Vector3, radius: float, rebuild_now: bool = true) -> int:
	return _after_edit(volume.fill_sphere(center, radius), rebuild_now)

func dig_capsule(a: Vector3, b: Vector3, radius: float, power: int = 2, rebuild_now: bool = true) -> int:
	var t0 := Time.get_ticks_usec()
	var r: Dictionary = volume.carve_capsule(a, b, radius, power, TerrainVolume.SHELL)
	prof["carve"] = (Time.get_ticks_usec() - t0) / 1000.0
	return _after_edit(r, rebuild_now)

func _after_edit(r: Dictionary, rebuild_now: bool) -> int:
	if r["changed"] == 0:
		return 0
	var box: AABB = r["aabb"]
	mark_dirty(box, true)
	var lo := Vector3i(box.position.floor())
	var hi := Vector3i((box.position + box.size).ceil())
	for z in range(lo.z, hi.z + 1):
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				dug_mask[Vector3i(x, y, z)] = true
	if rebuild_now and not budgeted:
		rebuild_dirty()
	elif budgeted:
		last_rebuilt_chunks = 0
	var t1 := Time.get_ticks_usec()
	terrain_changed.emit(box)
	prof["listeners"] = (Time.get_ticks_usec() - t1) / 1000.0
	return r["changed"]

## A changed sample touches the cells around it, which belong to the chunks that own those
## cells' minimum samples, so extend the box by one sample on every side.
func mark_dirty(box: AABB, by_edit: bool = false) -> void:
	var lo := Vector3i((box.position / volume.voxel).floor()) - Vector3i.ONE
	var hi := Vector3i(((box.position + box.size) / volume.voxel).ceil()) + Vector3i.ONE
	var cc := chunk_count()
	for cz in range(maxi(lo.z / CHUNK if lo.z >= 0 else 0, 0), mini(hi.z / CHUNK, cc.z - 1) + 1):
		for cy in range(maxi(lo.y / CHUNK if lo.y >= 0 else 0, 0), mini(hi.y / CHUNK, cc.y - 1) + 1):
			for cx in range(maxi(lo.x / CHUNK if lo.x >= 0 else 0, 0), mini(hi.x / CHUNK, cc.x - 1) + 1):
				dirty[Vector3i(cx, cy, cz)] = true
				if by_edit:
					dug[Vector3i(cx, cy, cz)] = true

func rebuild_dirty() -> void:
	var t0 := Time.get_ticks_usec()
	var n := 0
	for k in ["mesher", "mesh", "relax", "col"]:
		prof[k] = 0.0
	for c in dirty.keys():
		_build_chunk(c)
		n += 1
	dirty.clear()
	last_rebuilt_chunks = n
	last_rebuild_ms = (Time.get_ticks_usec() - t0) / 1000.0

func triangles_of(chunk: Vector3i) -> PackedVector3Array:
	if mesher_kind == "blocky":
		return TerrainMesher.blocky(volume, chunk, CHUNK)
	return TerrainMesher.surface_nets(volume, chunk, CHUNK)

func _build_chunk(c: Vector3i) -> void:
	var tp := Time.get_ticks_usec()
	var tris := triangles_of(c)
	prof["mesher"] += (Time.get_ticks_usec() - tp) / 1000.0
	work_sum["mesher"] += (Time.get_ticks_usec() - tp) / 1000.0
	var entry: Dictionary = chunks.get(c, {})
	if tris.is_empty():
		if not entry.is_empty():
			entry["body"].queue_free()
			chunks.erase(c)
		return
	if entry.is_empty():
		var body := StaticBody3D.new()
		body.collision_layer = 1          # same layer the cave uses for walls
		var mi := MeshInstance3D.new()
		body.add_child(mi)
		var col := CollisionShape3D.new()
		body.add_child(col)
		add_child(body)
		entry = {"body": body, "mi": mi, "col": col, "tris": 0}
		chunks[c] = entry
	tp = Time.get_ticks_usec()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in tris:
		st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, material)
	entry["mi"].mesh = mesh
	prof["mesh"] += (Time.get_ticks_usec() - tp) / 1000.0
	work_sum["mesh"] += (Time.get_ticks_usec() - tp) / 1000.0
	tp = Time.get_ticks_usec()
	var cs := CHUNK * volume.voxel
	var lo := Vector3(c) * cs
	var col_tris := TerrainMesher.relax(tris, lo, lo + Vector3.ONE * cs, volume.voxel, 2, 0.5) if COLLISION_RELAX and not dug.has(c) else tris
	prof["relax"] += (Time.get_ticks_usec() - tp) / 1000.0
	tp = Time.get_ticks_usec()
	var cst := SurfaceTool.new()
	cst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in col_tris:
		cst.add_vertex(v)
	entry["col"].shape = cst.commit().create_trimesh_shape()
	prof["col"] += (Time.get_ticks_usec() - tp) / 1000.0
	work_sum["col"] += (Time.get_ticks_usec() - tp) / 1000.0
	entry["tris"] = tris.size() / 3

func total_triangles() -> int:
	var n := 0
	for c in chunks.values():
		n += c["tris"]
	return n
