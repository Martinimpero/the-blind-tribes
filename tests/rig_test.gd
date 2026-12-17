extends Node
## The rigged creatures: both models carry a skeleton and the full animation set (loops loop, one-shots do not), the renderer draws them
## through the outline shader with an animation player, picks the animation from what the creature does, and frees the rig with the marker.
## Run: godot --headless --path . res://tests/rig_test.tscn
const R = preload("res://scripts/perception_renderer.gd")
const SE = preload("res://scripts/sensory_event.gd")
const ALL := ["idle", "walk", "run", "crawl", "dig", "climb", "cling", "glide", "fall", "strike", "hit"]
var failed := 0

func ok(c: bool, what: String) -> void:
	if not c:
		failed += 1
	print("RIGTEST %s: %s" % ["ok  " if c else "FAIL", what])

class Fake extends CharacterBody3D:
	var clinging := false
	var gliding := false
	var crawling := false
	var digging_now := false
	var hit_fx_left := 0.0
	var _lunge_time := 0.0

func _ready() -> void:
	for key in ["tribe_mole", "hunter_mole"]:
		var root := (load("res://assets/models/%s.glb" % key) as PackedScene).instantiate()
		var ap: AnimationPlayer = root.find_child("AnimationPlayer", true, false)
		var sk: Skeleton3D = root.find_child("Skeleton3D", true, false)
		ok(ap != null and sk != null and sk.get_bone_count() == 10, "%s has a 10-bone skeleton and an animation player" % key)
		var missing: Array = []
		for a in ALL:
			if not ap.has_animation(a):
				missing.append(a)
		ok(missing.is_empty(), "%s has all %d animations %s" % [key, ALL.size(), str(missing)])
		ok(ap.get_animation("walk").loop_mode != Animation.LOOP_NONE and ap.get_animation("strike").loop_mode == Animation.LOOP_NONE and ap.get_animation("hit").loop_mode == Animation.LOOP_NONE, "%s: loops loop, strike and hit play once" % key)
		root.free()
	var f := Fake.new()
	ok(R.anim_for(f) == "idle", "still: idle")
	f.velocity = Vector3(2, 0, 0)
	ok(R.anim_for(f) == "walk", "slow: walk")
	f.velocity = Vector3(7, 0, 0)
	ok(R.anim_for(f) == "run", "fast: run")
	f.crawling = true
	ok(R.anim_for(f) == "crawl", "crawling: crawl")
	f.crawling = false
	f.digging_now = true
	ok(R.anim_for(f) == "dig", "digging: dig")
	f.gliding = true
	ok(R.anim_for(f) == "glide", "gliding beats digging: glide")
	f.clinging = true
	ok(R.anim_for(f) == "cling", "clinging beats gliding: cling")
	f._lunge_time = 0.3
	ok(R.anim_for(f) == "strike", "a lunge: strike")
	f.hit_fx_left = 0.5
	ok(R.anim_for(f) == "hit", "just hit: hit")
	f.free()
	# the renderer
	var r := R.new()
	add_child(r)
	r.set_process(false)
	var mi: MeshInstance3D = r._make_silhouette(1, 0.8, SE.Faction.PREDATOR, null)
	ok(mi.has_meta("ap") and mi.skin != null and mi.material_override is ShaderMaterial, "a hunter marker is the skinned model with the outline shader and an animation player")
	var rig := mi.get_parent().get_parent()
	var ap2: AnimationPlayer = mi.get_meta("ap")
	ok(ap2.current_animation == "idle", "it starts in idle")
	var mi2: MeshInstance3D = r._make_silhouette(0, 0.8, SE.Faction.PREY, null)
	ok(not mi2.has_meta("ap"), "the smallest prey keeps the plain capsule")
	var rig_node: Node = ap2.get_parent()
	mi.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	ok(not is_instance_valid(rig_node), "freeing the marker frees its rig")
	print("RIGTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
