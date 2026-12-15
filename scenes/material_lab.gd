class_name MaterialLab
extends Node
## Material lab (prototype of the textured sensory terrain, see docs/MATERIALS.md). The real game world on the flooded-caverns map,
## with every wall around you repainted by compass sector (earth, sediment, soft rock, hard rock, ancient masonry) and the textured
## pulse look switched on, so all five materials and the water are a few steps apart. The hunter is removed. Walk, press the left
## mouse button for a loud pulse, 1 for a quiet one. Esc: back to the menu.
## Open it from the menu ("Material lab") or with:  TheBlindTribes.exe --material-lab

const SEED := 3

var _done := false

## Repaints every solid sample within `radius_m` of `center` (world coordinates) by compass sector:
## earth, sediment, soft rock, hard rock, masonry, going round. Returns the number of samples changed.
static func repaint(cave: Node, center: Vector3, radius_m: float = 40.0) -> int:
	var vol: TerrainVolume = cave.volume
	var cl: Vector3 = cave._local(center)
	var gx := int(cl.x / vol.voxel)
	var gz := int(cl.z / vol.voxel)
	var rr := int(radius_m / vol.voxel)
	var n := 0
	for z in range(maxi(gz - rr, 0), mini(gz + rr, vol.nz) + 1):
		for x in range(maxi(gx - rr, 0), mini(gx + rr, vol.nx) + 1):
			var ang := atan2(float(z - gz), float(x - gx))
			var sector := clampi(int((ang + PI) / (TAU / 5.0)), 0, 4)
			for y in vol.ny + 1:
				vol.material[vol.idx(x, y, z)] = sector
				n += 1
	return n

static func find_renderer(root: Node) -> Node:
	for c in root.find_children("*", "Node", true, false):
		if c.get_script() != null and str(c.get_script().resource_path).ends_with("perception_renderer.gd"):
			return c
	return null

func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = SEED
	add_child(load("res://scenes/main.tscn").instantiate())

func _process(_d: float) -> void:
	if _done:
		return
	var pl := get_tree().get_first_node_in_group("players")
	var rend := find_renderer(self)
	if pl == null or rend == null or rend.get("cave") == null or rend.cave.get("volume") == null:
		return
	_done = true
	for p in get_tree().get_nodes_in_group("predator"):
		p.queue_free()
	repaint(rend.cave, pl.global_position)
	rend._setup_material_colours()
	rend.set_textured(true)

func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		get_tree().change_scene_to_file("res://scenes/menu.tscn")
