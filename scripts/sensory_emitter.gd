extends Node
## Component (host only): turns a player's movement mode and velocity into step,
## drag and breathing events (Spec B, G). One source of truth for footsteps.

const Tuning = preload("res://resources/tuning.gd")

var player: Node3D  # PlayerController

var _acc: Dictionary = {}
var _last_key: String = ""
var _was_wet := false

func _physics_process(delta: float) -> void:
	if player == null or not multiplayer.is_server():
		return
	var T := Tuning.get_default() as Tuning
	if player.downed or player.dead:
		return  # Health emits distress while downed
	var mult := T.injured_radius_mult if player.injured else 1.0
	var clinging: bool = player.clinging or player.net_clinging
	var depth := 0.0
	var cave := player.get_tree().get_first_node_in_group("cave")
	if cave != null and cave.has_method("water_depth_at"):
		depth = cave.water_depth_at(player.global_position)
	var wet: bool = depth > T.wade_depth and not clinging and not (player.gliding or player.net_gliding)
	if player.role == "hunter":
		# The hunter is big and heavy: it sounds like the predator, not like a tribe member.
		if player.held:
			return
		if player.gliding or player.net_gliding:
			_tick("hunter_glide", delta, 1.0)       # a heavy rush of air, not a hider's glide
		elif player.is_moving and clinging:
			_tick("hunter_cling", delta, 1.0)       # big claws on stone, never ordinary footsteps
		elif player.is_moving and depth > T.wade_depth:
			_tick("predator_wade", delta, 1.0)
		elif player.is_moving:
			_tick("predator_run" if player.current_mode == "run" else "predator_walk", delta, 0.5 if player.current_mode == "creep" else 1.0)
		else:
			_tick("predator_breath", delta, 1.0)
		return
	if wet and not _was_wet:
		SensoryBus.emit_preset("player_splash", player.global_position, player.entity_id, mult)   # stepping into the water
	_was_wet = wet
	if player.gliding or player.net_gliding:
		_tick("player_glide", delta, mult)      # wind in the air, no footsteps
	elif player.is_moving and clinging:
		_tick("player_cling", delta, mult)      # claws on stone replace footsteps
	elif player.is_moving and depth > T.wade_depth:
		var wm: String = player.current_mode if player.current_mode in ["creep", "walk", "run"] else "creep"
		_tick("player_wade_" + wm, delta, mult)         # sloshing instead of footsteps
		if player.pushing:
			_tick("push_drag", delta, 1.0)
		elif player.carrying:
			_tick("carry_drag", delta, 1.0)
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
