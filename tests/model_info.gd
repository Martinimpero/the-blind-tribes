extends SceneTree
func _init() -> void:
	for f in ["tribe_mole", "hunter_mole"]:
		var ps: PackedScene = load("res://assets/models/%s.glb" % f)
		var n := ps.instantiate()
		var stack := [n]
		while not stack.is_empty():
			var c: Node = stack.pop_back()
			stack.append_array(c.get_children())
			if c is MeshInstance3D:
				var m: Mesh = (c as MeshInstance3D).mesh
				var arr := m.surface_get_arrays(0)
				var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				print("MODEL ", f, " verts=", (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), " normals=", nm.size(), " first=", nm[0] if nm.size() > 0 else "none", " xform=", (c as Node3D).transform, " scale=", (c as Node3D).scale)
	quit()
