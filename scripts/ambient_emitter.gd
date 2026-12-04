extends Node3D
## Repeats an AMBIENT preset on a timer (drip, stream, test-exit beacon). Host only.

const Tuning = preload("res://resources/tuning.gd")

var preset: String = "ambient_drip"
var _acc: float = 0.0

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	var T := Tuning.get_default() as Tuning
	_acc += delta
	if _acc >= float(T.intervals[preset]):
		_acc = 0.0
		SensoryBus.emit_preset(preset, global_position, 0)
