extends Node3D
## Test stand-in for AI (Week 1 kill gate; also drives Propagation and PerceptionRenderer
## tests): walks back and forth between waypoints, emitting a preset's footstep at its
## real cadence. Registers as an entity so pulses reveal it as a silhouette.

const Tuning = preload("res://resources/tuning.gd")
const SE = preload("res://scripts/sensory_event.gd")

var preset: String = "predator_walk"
var speed: float = 2.0
var points: Array = []
var faction: int = SE.Faction.PREDATOR
var size_class: int = SE.Size.L
var signature: int = SE.Signature.LARGE_HEAVY
var entity_id: int = 0

var _target: int = 1
var _acc: float = 0.0
var _dir: int = 1

func dev_label() -> String:
	return ("HOSTILE (predator stand-in)" if faction == SE.Faction.PREDATOR else "PREY (stand-in)")

func _ready() -> void:
	entity_id = SensoryBus.register_entity(self)
	if points.size() > 0:
		global_position = points[0]

func _exit_tree() -> void:
	SensoryBus.unregister_entity(entity_id, self)

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or points.size() < 2:
		return
	var T := Tuning.get_default() as Tuning
	var goal: Vector3 = points[_target]
	var to := goal - global_position
	to.y = 0.0
	var step := speed * delta
	if to.length() <= step:
		global_position = Vector3(goal.x, global_position.y, goal.z)
		if _target + _dir >= points.size() or _target + _dir < 0:
			_dir = -_dir
		_target += _dir
	else:
		global_position += to.normalized() * step
	_acc += delta
	if _acc >= float(T.intervals[preset]):
		_acc = 0.0
		SensoryBus.emit_preset(preset, global_position, entity_id)
