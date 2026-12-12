extends RefCounted
## Static helper (Spec C): one formula for both channels,
##   s = clamp(1 - d_eff / (R * k_listener), 0, 1)
## Air measures d_eff by line of sight or (occluded) by path length x 1.3.
## Ground measures it over the tremor graph.

const Tuning = preload("res://resources/tuning.gd")

## Set by the cave when it is ready.
static var cave: Node3D = null

static var _path_cache: Dictionary = {}

static func has_los(from: Vector3, to: Vector3) -> bool:
	if cave == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return cave.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

## Returns {s_air, s_ground, dir_air, dir_ground, occluded} (directions are world-space unit vectors).
static func evaluate(ev, ear: Vector3, feet: Vector3, k_air: float, k_ground: float) -> Dictionary:
	var T := Tuning.get_default() as Tuning
	var out := {
		"s_air": 0.0, "s_ground": 0.0,
		"dir_air": Vector3.ZERO, "dir_ground": Vector3.ZERO,
		"occluded": false,
	}
	if ev.air_radius > 0.0 and k_air > 0.0:
		var reach: float = ev.air_radius * k_air
		var straight := ear.distance_to(ev.origin)
		if straight <= reach:
			var d_eff: float = straight
			var dir: Vector3 = (ev.origin - ear).normalized()
			if not has_los(_lift(ear), _lift(ev.origin)):
				var path := _air_path(ear, ev.origin, T.path_cache_s)
				d_eff = float(path["length"]) * T.occluded_path_mult
				dir = ((path["first"] as Vector3) - ear).normalized()
				out["occluded"] = true
			out["s_air"] = clampf(1.0 - d_eff / reach, 0.0, 1.0)
			out["dir_air"] = dir
	if ev.ground_radius > 0.0 and k_ground > 0.0:
		var reach_g: float = ev.ground_radius * k_ground
		# tremor distance is never below the straight line (every ground multiplier is >= 1): a listener further
		# away than the reach (plus the node snapping slack) gets nothing, and the path search is skipped. That search
		# is ~0.4 ms, and every footstep used to run it for every listener: frame spikes while walking.
		if Vector2(ev.origin.x - feet.x, ev.origin.z - feet.z).length() > reach_g + 2.0:
			return out
		var d_g: float = cave.ground_d_eff(ev.origin, feet) if cave != null and cave.has_method("ground_d_eff") else TremorGraph.ground_d_eff(ev.origin, feet)
		if d_g < reach_g:
			var s_g := clampf(1.0 - d_g / reach_g, 0.0, 1.0)
			var flat := Vector3(ev.origin.x - feet.x, 0.0, ev.origin.z - feet.z)
			var dir_g := flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
			var blur := deg_to_rad(T.tremor_blur_deg) * (1.0 - s_g)
			dir_g = dir_g.rotated(Vector3.UP, randf_range(-blur, blur))
			out["s_ground"] = s_g
			out["dir_ground"] = dir_g
	return out

## Both LOS ends are lifted off the floor: a ray that ends ON the floor hits it and would
## flag every ground-level sound in an open room as occluded.
static func _lift(p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(p.y, 0.3), p.z)

static func band(s: float) -> int:
	## 0 = none, 1 = far, 2 = mid, 3 = close
	var T := Tuning.get_default() as Tuning
	if s <= 0.0:
		return 0
	if s <= T.band_mid:
		return 1
	if s <= T.band_close:
		return 2
	return 3

static func _air_path(a: Vector3, b: Vector3, ttl: float) -> Dictionary:
	var ca: Vector2i = cave.world_to_cell(a)
	var cb: Vector2i = cave.world_to_cell(b)
	var key := "%d,%d,%d,%d" % [ca.x, ca.y, cb.x, cb.y]
	var t := Time.get_ticks_msec() / 1000.0
	var hit: Dictionary = _path_cache.get(key, {})
	if not hit.is_empty() and t - float(hit["t"]) < ttl:
		return hit
	var res: Dictionary = cave.air_path(a, b)
	res["t"] = t
	_path_cache[key] = res
	return res
