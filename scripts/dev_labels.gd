extends RefCounted
## Dev-mode labels (debug builds only). F3 toggles them. Labels are depth-tested, so they
## only show where you could actually see the thing.

static var on: bool = OS.is_debug_build()

static func make(text: String, color: Color, height: float = 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.modulate = color
	l.outline_modulate = Color(0, 0, 0, 1)
	l.outline_size = 8
	l.font_size = 40
	l.pixel_size = 0.0035
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.shaded = false
	l.double_sided = true
	l.position.y = height
	l.visible = on
	l.add_to_group("dev_label")
	return l

static func toggle(tree: SceneTree) -> void:
	on = not on
	for l in tree.get_nodes_in_group("dev_label"):
		(l as Label3D).visible = on

static func faction_color(faction: int) -> Color:
	match faction:
		0: return Color(0.6, 0.85, 1.0)   # tribe
		1: return Color(0.2, 1.0, 0.3)    # prey
		2: return Color(1.0, 0.15, 0.1)   # predator
		_: return Color(1.0, 0.85, 0.3)   # world / ambient
