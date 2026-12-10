extends Node
## Component (host only): turns a player's movement mode and velocity into step,
## drag and breathing events (Spec B, G). One source of truth for footsteps.

const Tuning = preload("res://resources/tuning.gd")

var player: Node3D  # PlayerController

var _acc: Dictionary = {}
var _last_key: String = ""

func _physics_process(delta: float) -> void:
	if player == null or not multiplayer.is_server():
		return
	var T := Tuning.get_default() as Tuning
	if player.downed or player.dead:
		return  # Health emits distress while downed
	var mult := T.injured_radius_mult if player.injured else 1.0
	var clinging: bool = player.clinging or player.net_clinging
	if player.gliding or player.net_gliding:
		_tick("player_glide", delta, mult)      # wind in the air, no footsteps
	elif player.is_moving and clinging:
		_tick("player_cling", delta, mult)      # claws on stone replace footsteps
	elif player.is_moving:
		_tick("player_" + player.current_mode, delta, mult)
		if player.pushing:
			_tick("push_drag", delta, 1.0)
		elif player.carrying:
			_tick("carry_drag", delta, 1.0)
	else:
		_tick("player_breath", delta, 1.0)

func _tick(preset: String, delta: float, mult: float) -> void:
	var T := Tuning.get_default() as Tuning
	if preset != _last_key and preset.begins_with("player_"):
		# Mode changed: step right away so a state change is audible at once.
		_last_key = preset
		_acc[preset] = 1000.0
	var interval: float = T.intervals[preset]
	_acc[preset] = float(_acc.get(preset, 0.0)) + delta
	if _acc[preset] >= interval:
		_acc[preset] = 0.0
		SensoryBus.emit_preset(preset, player.global_position, player.entity_id, mult)
