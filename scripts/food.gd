extends Node3D
## A prey carcass (Spec H, G, C5). One carry. Held in front of whoever carries it, or slid
## along the floor in front of a crawling player who holds interact (pushing, A8).
## Silent by itself; the drag sounds come from the player's SensoryEmitter.

var cave: Node3D
var carried_by: Node3D = null
var pushed_by: Node3D = null
var net_id: int = 0

func _ready() -> void:
	add_to_group("food")
	NetSync.food_register(self)
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.1
	mesh.height = 0.4
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.rotation.z = PI * 0.5
	mi.position.y = 0.1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var DevLabels = preload("res://scripts/dev_labels.gd")
	add_child(DevLabels.make("FOOD", Color(1.0, 0.85, 0.3), 0.5))

func _physics_process(_delta: float) -> void:
	if not multiplayer.is_server():
		return  # clients show the host's snapshot
	if carried_by != null:
		if not is_instance_valid(carried_by):
			carried_by = null
			return
		var fwd: Vector3 = -carried_by.global_transform.basis.z
		fwd.y = 0.0
		global_position = carried_by.global_position + fwd.normalized() * 0.45 + Vector3.UP * 0.5
	elif pushed_by != null:
		if not is_instance_valid(pushed_by):
			pushed_by = null
			return
		var fwd: Vector3 = -pushed_by.global_transform.basis.z
		fwd.y = 0.0
		var target: Vector3 = pushed_by.global_position + fwd.normalized() * 0.6
		var c: Vector2i = cave.world_to_cell(target)
		if cave.is_open(c.x, c.y):
			global_position = Vector3(target.x, 0.0, target.z)
