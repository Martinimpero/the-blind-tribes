extends SceneTree
func _init() -> void:
	for f in ["tribe_mole", "hunter_mole", "ruin_arch", "rock_a"]:
		var ps: PackedScene = load("res://assets/models/%s.glb" % f)
		var n := ps.instantiate()
		var bb := AABB()
		var first := true
		var cnt := 0
		var stack := [n]
		while not stack.is_empty():
			var c: Node = stack.pop_back()
			for k in c.get_children():
				stack.append(k)
			if c is MeshInstance3D:
				cnt += 1
				var a: AABB = (c as MeshInstance3D).get_aabb()
				var t: Transform3D = (c as Node3D).transform
				var p: Node = c.get_parent()
				while p != null and p != n and p is Node3D:
					t = (p as Node3D).transform * t
					p = p.get_parent()
				a = t * a
				bb = a if first else bb.merge(a)
				first = false
		print("MODEL ", f, " meshes=", cnt, " aabb pos=", bb.position, " size=", bb.size)
	quit()
