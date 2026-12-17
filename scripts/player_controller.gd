extends CharacterBody3D
## Player movement (Spec G): creep / walk / run / crawl, pounce, dodge, pulses.
## Choosing a speed means choosing a loudness. Solo play runs as a host with no client.
##
## Controls (lead's M4.1 map): WASD move, Shift run, Ctrl creep (hold), C crawl (toggle),
## Q short sonar click, E long sonar pulse, LMB melee (LMB while running = lunge), RMB (hold) dig, F interact,
## Space jump (Space again in the air next to a surface = cling; Space while clinging = let go; hold Space while falling = glide),
## Alt dodge, Z / X tribe calls "here" / "danger", Esc release mouse.

const Tuning = preload("res://resources/tuning.gd")
const SE = preload("res://scripts/sensory_event.gd")
const SensoryEmitter = preload("res://scripts/sensory_emitter.gd")
const HealthScript = preload("res://scripts/health.gd")

var T := Tuning.get_default() as Tuning

# Entity interface used by SensoryBus
var entity_id: int = 0
var faction: int = SE.Faction.TRIBE
var size_class: int = SE.Size.M
var signature: int = SE.Signature.TRIBE_RHYTHM

# State read by SensoryEmitter, PlayerPerception and the debug overlay
var is_local: bool = true
var camera: Camera3D
var current_mode: String = "walk"
var _real_speed := 0.0
var _curr_prev_pos := Vector3.ZERO
var is_moving: bool = false
var still_time: float = 0.0
var crawling: bool = false
var digging_now: bool = false    # true while a bite is in progress (the creature model plays its dig animation)
var carrying: bool = false
var injured: bool = false
var downed: bool = false
var pushing: bool = false
var held_food: Node3D = null
var hits: int = 0
var dead: bool = false
var health: Node
var rescuing: Node3D = null  # the downed teammate being revived right now

## Networking (see NetSync). A puppet is the host's copy of a client's player, or the
## client's copy of the host's player; it is moved by packets and has no camera.
var fixed_id: int = 0          # 1 or 2 in a session: the same on every peer
var net_pitch: float = 0.0
var net_lunging: bool = false
var net_interact_held: bool = false
var net_interact_pressed: bool = false
## Test driver (net_test_driver.gd): acts as if the mouse were captured and keys were held.
var test_drive: bool = false
var test_dir: Vector2 = Vector2.ZERO
var test_interact: bool = false
var test_pounce: bool = false
var test_mode: String = "walk"
var test_crawl: bool = false
var test_dig: bool = false
## Digging (M4, provisional numbers): hold F to claw at the rock where you look.
const DUG_SLOPE_DEG := 70.0      # in tunnels the player dug, any incline can be climbed (owner decision C1)
const DIG_REACH := 1.6          # m from the eyes
const DIG_RADIUS := 0.55        # m: a hider's bite: a narrow tunnel about 1.1 m across (level tunnels need >= 0.55 to stand in, see tunnel_probe)
## The hunter is a big animal: its body does not fit a hider's tunnel (1.1 m), so it must widen one, and its claws are made for
## breaking through, not for patient excavation: slow and wide by itself, fast and loud only with the pursuit dig.
const HUNTER_RADIUS := 0.42
const HUNTER_HEIGHT := 1.25
const HUNTER_DIG_RADIUS := 0.95
const HUNTER_BITE_SECONDS := 0.4    # per bite in earth, the hunter's own digging: faster than a hider (DIG_SECONDS 0.6)
const HUNTER_CLING_MULT := 1.6      # the hunter climbs walls and ceilings faster than a hider
const TONGUE_PULL_SPEED := 8.5      # m/s: how fast a caught hider is reeled in
var _reel_left: float = 0.0
var _reel_id: int = 0
const RAMPAGE_BITE_SECONDS := 0.25  # per bite in earth during the pursuit dig (loud)
var _rampage_left: float = 0.0
var _hush_left: float = 0.0       # a hider keeping still: makes far less noise (shown on the HUD; the host applies the rule)
const DIG_POWER := 2            # claws: earth, sediment, soft rock. Hard rock needs a stronger tool.
const DIG_SECONDS := 0.6        # per bite in earth; times the material hardness (about 0.8 m of tunnel per second in earth, half that in soft rock)
var dig_hint: String = ""       # for the HUD: what F would do right now
var _dig_acc: float = 0.0
## Clinging (M8.1, provisional numbers): V sticks you to the nearest rock surface and you walk on it,
## walls and ceilings included. The body's up vector follows the surface; the camera follows the body.
const CLING_REACH := 1.1         # m: how far from the body a surface can be grabbed
const CLING_SPEED := 0.6         # share of the normal mode speed while clinging
const CLING_TURN := 6.0          # 1/s: how fast the up vector follows the surface (corners)
var clinging: bool = false
var cling_up: Vector3 = Vector3.UP
var test_cling: bool = false     # test driver: want to cling
## Gliding (M8.5, provisional numbers): hold G in the air to slow the fall and carry your speed forward.
## It is a glide, not flight: there is no lift, so you can never gain height, only trade it for distance.
const GLIDE_SPEED := 5.5         # m/s forward in a level glide
const GLIDE_SINK := 1.6          # m/s of sinking in a level glide (free fall reaches 8 m/s after a 3 m drop)
const GLIDE_STEER := 0.5         # strafe speed as a share of the glide speed
var gliding: bool = false
var test_glide: bool = false
var test_capture: bool = false   # test driver: behave as if the mouse were captured (real input actions count, headless)
var water_depth: float = 0.0     # m of water over the feet (0 on dry ground), from the cave's pools
var test_jump: bool = false      # test driver: one jump press
const JUMP_SPEED := 4.2          # m/s upward: about 0.9 m of height
const DOUBLE_TAP_S := 0.6        # a second Space press within this time while airborne = cling
var _last_space_t: float = -10.0
var _space_used: bool = false    # this tick's Space press was spent on letting go: it must not also jump
var _glide_block: bool = false   # after clinging or letting go, holding Space does not start a glide until Space is released
var net_gliding: bool = false    # a puppet's state, set by NetSync
var net_clinging: bool = false   # a puppet's state, set by NetSync
var net_up: Vector3 = Vector3.UP
var net_fwd: Vector3 = Vector3.FORWARD
var _cling_on: bool = false      # the toggle
var _safe_pos: Vector3 = Vector3.INF   # the last ground this body stood on (the way back from falling out of the map)
var _safe_t: float = 0.0
var _cling_target: Vector3 = Vector3.UP
var _last_yaw: float = 0.0
var _cam_basis := Basis.IDENTITY
var _cam_blend: float = 0.0
var _prev_up: Vector3 = Vector3.UP     # body up vector at the last two physics ticks (the camera interpolates it)
var _curr_up: Vector3 = Vector3.UP
var _was_held: bool = false
var _test_prev: bool = false

## Round mode (stage 2): 'hider' (a tribe creature) or 'hunter' (big, fast, strong ground sense, catches hiders by touch).
## All provisional hypotheses to be tuned in prototypes.
const HUNTER_SPEED_MULT := 1.2
const HUNTER_GROUND_MULT := 1.6
const HUNTER_CATCH_REACH := 1.4
## The hunter's strike is committed (provisional numbers): a short wind-up with an audible tell (the planting thud), slower
## movement while committed, the catch resolves at the end of the wind-up, then a recovery before the next strike.
const HUNTER_WINDUP := 0.35
const HUNTER_WINDUP_SLOW := 0.5
const HUNTER_STRIKE_COOLDOWN := 1.4
var role: String = "hider"
var ability_cd: float = 0.0       # round countermeasure (hider: screech, hunter: stomp): seconds until it can be used again
var hit_fx_kind: String = ""      # the last strike result as this player felt it: hit_taken / hit_caught (hider), strike_hit / strike_caught / strike_miss (hunter)
var hit_fx_left: float = 0.0
var overload_left: float = 0.0    # a hunter overwhelmed by a screech: hears nothing and sees white
var _stagger_left: float = 0.0    # shaken by a stomp: slow
var _stomp_slow: float = 0.0      # the hunter's own stomp wind-up: slow, like a strike
var test_ability := false
var test_slot := -1               # tests: use the countermeasure in this slot (0 = R, 1 = V, 2 = B, 3 = T)
var _cds: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]   # cooldowns of slots 1 and up (slot 0 is ability_cd)
var listening_left: float = 0.0   # a hunter listening to the ground: cannot move, feels the ground much better
var _burst_left: float = 0.0      # emergency burrow: digs much faster for a while
var _was_air := false             # landing tracking (a hard landing from a wall or ceiling is heard)
var _air_top_y := 0.0
var _air_glided := false
const LAND_MIN_DROP := 1.6
const LISTEN_GROUND_MULT := 2.5
const BURST_DIG_MULT := 2.4
var held: bool = false           # the hunter is held back during the hiding period: cannot move, act or hear

func is_hunter() -> bool:
	return role == "hunter"

func set_role(r: String) -> void:
	role = r
	if r == "hunter":
		faction = SE.Faction.PREDATOR
		size_class = SE.Size.L
		signature = SE.Signature.LARGE_HEAVY
		crawling = false
	else:
		faction = SE.Faction.TRIBE
		size_class = SE.Size.M
		signature = SE.Signature.TRIBE_RHYTHM

## Body size standing: (radius, height). The hunter is bigger than a hider.
func stand_dims() -> Vector2:
	if role == "hunter":
		return Vector2(HUNTER_RADIUS, HUNTER_HEIGHT)
	return Vector2(T.capsule_radius, T.capsule_height)

func dig_radius() -> float:
	return HUNTER_DIG_RADIUS if role == "hunter" else DIG_RADIUS

## Seconds per bite of this player's claws in a material of this hardness.
func dig_bite_seconds(hardness: int) -> float:
	if role == "hunter":
		return (RAMPAGE_BITE_SECONDS if _rampage_left > 0.0 else HUNTER_BITE_SECONDS) * float(hardness)
	return DIG_SECONDS * float(hardness) / (BURST_DIG_MULT if _burst_left > 0.0 else 1.0)

## Cannot move, pounce or interact: downed, dead or held back.
var incapacitated: bool:
	get: return downed or dead or held

var _pitch: float = 0.0
var _cam_y: float = 0.0
var _cam_xz: Vector2 = Vector2.ZERO
var _prev_pos: Vector3 = Vector3.ZERO
var _curr_pos: Vector3 = Vector3.ZERO
var _capsule := CapsuleShape3D.new()
var _col := CollisionShape3D.new()
var _eye_height: float = 0.5
var _pounce_cd: float = 0.0
var _melee_cd: float = 0.0
var _windup: float = 0.0            # the hunter's strike wind-up left (0 = not winding up)
var _windup_dir: Vector3 = Vector3.FORWARD
var test_melee: bool = false
var _dodge_cd: float = 0.0
var _lunge_time: float = 0.0
var _lunge_dir: Vector3 = Vector3.FORWARD
var _lunge_from: Vector3 = Vector3.ZERO
var _lunge_fx: float = 0.0
var _fx_mat := ShaderMaterial.new()
var _trail_tick: int = 0
var _dash_time: float = 0.0
var _dash_dir: Vector3 = Vector3.ZERO

static func ensure_input_actions() -> void:
	var binds := {
		"move_forward": KEY_W, "move_back": KEY_S, "move_left": KEY_A, "move_right": KEY_D,
		"sprint": KEY_SHIFT, "creep": KEY_CTRL, "crawl_toggle": KEY_C,
		"click": KEY_1, "jump": KEY_SPACE, "dodge": KEY_ALT, "interact": KEY_F,
		"tribe_here": KEY_Z, "tribe_danger": KEY_X, "throw_stone": KEY_G,
		# the numbered bar: 1 the quiet sonar, 2 to 6 the role's moves (hunter: 2 strike, 3 to 6 stomp, roar, listen, trail)
		"melee": KEY_2, "key2": KEY_2, "key3": KEY_3, "key4": KEY_4, "key5": KEY_5, "key6": KEY_6, "key7": KEY_7,
	}
	for action in binds:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var k := InputEventKey.new()
		k.physical_keycode = binds[action]
		InputMap.action_add_event(action, k)
	# Mouse: left = the loud sonar (seeing is a risk), right = dig (hold). Neither has a key.
	var mouse := {"call": MOUSE_BUTTON_LEFT, "dig": MOUSE_BUTTON_RIGHT}
	for action in mouse:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var has := false
		for ev in InputMap.action_get_events(action):
			if ev is InputEventMouseButton:
				has = true
		if has:
			continue
		var m := InputEventMouseButton.new()
		m.button_index = mouse[action]
		InputMap.action_add_event(action, m)
	ControlPrefs.apply_saved()

func _ready() -> void:
	ensure_input_actions()
	collision_layer = 2
	collision_mask = 1
	floor_max_angle = deg_to_rad(T.max_slope_deg)
	# Terrain floors are bumpy trimesh: a short snap lets the body leave the ground for a tick,
	# which toggles is_on_floor() and makes the camera bob. Snap further and stay glued.
	floor_snap_length = 0.4
	floor_constant_speed = true
	_capsule.radius = stand_dims().x
	_capsule.height = stand_dims().y
	_col.shape = _capsule
	_col.position.y = _capsule.height * 0.5
	add_child(_col)
	_eye_height = T.eye_height_stand
	camera = Camera3D.new()
	camera.fov = 85.0
	camera.near = 0.02
	camera.far = 200.0
	add_child(camera)
	# The camera is smoothed by hand (see _process): physics runs at a fixed tick, the
	# screen does not, and a camera parented to the body stutters between the two.
	camera.top_level = true
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_prev_pos = global_position
	_curr_pos = global_position
	camera.current = is_local
	if is_local:
		_build_lunge_screen()
	var emitter := SensoryEmitter.new()
	emitter.player = self
	add_child(emitter)
	health = HealthScript.new()
	health.player = self
	add_child(health)
	entity_id = SensoryBus.register_entity_at(fixed_id, self) if fixed_id > 0 else SensoryBus.register_entity(self)
	add_to_group("players")
	if is_local:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _exit_tree() -> void:
	SensoryBus.unregister_entity(entity_id, self)

## Lunge feedback: orange streaks at the screen edge, and a fading glowing afterimage of
## your body left every other frame along the whole path (the weapon you are sweeping).
func _build_lunge_screen() -> void:
	_fx_mat.shader = load("res://shaders/lunge_screen.gdshader")
	var rect := ColorRect.new()
	rect.material = _fx_mat
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layer := CanvasLayer.new()
	layer.layer = 50
	layer.add_child(rect)
	add_child(layer)

func _spawn_afterimage() -> void:
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.3
	mesh.height = 0.8
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/outline.gdshader")
	m.set_shader_parameter("tint", Color(1.0, 0.35, 0.1))
	m.set_shader_parameter("alpha", 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.top_level = true
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(mi)
	mi.global_position = global_position + Vector3.UP * 0.4
	var tw := mi.create_tween()
	tw.tween_method(func(a: float) -> void: m.set_shader_parameter("alpha", a), 1.0, 0.0, 0.6)
	tw.tween_callback(mi.queue_free)

## Render-rate camera: lerps between the last two physics positions; yaw and pitch apply
## instantly so mouse look has no lag.
func _process(delta: float) -> void:
	spectating = false
	if not is_local:
		_eye_height = move_toward(_eye_height, T.eye_height_crawl if (crawling or downed) else T.eye_height_stand, 2.0 * delta)
		camera.global_transform = Transform3D(
			Basis.from_euler(Vector3(net_pitch, rotation.y, 0.0)), global_position + Vector3.UP * _eye_height)
		return
	_lunge_fx = 1.0 if _lunge_time > 0.0 else maxf(_lunge_fx - delta * 5.0, 0.0)
	_fx_mat.set_shader_parameter("intensity", _lunge_fx)
	var pos := _curr_pos
	if _prev_pos.distance_to(_curr_pos) < 2.0:
		pos = _prev_pos.lerp(_curr_pos, Engine.get_physics_interpolation_fraction())
	var ipos := pos          # the plain interpolated body position (the floor camera below damps it further)
	# Bumpy floors move the body up and down in small steps; the eye follows that with a short
	# damping so the picture glides instead of ticking. Big changes (teleport, snap) pass through.
	if absf(pos.y - _cam_y) > 0.6:
		_cam_y = pos.y
	_cam_y = lerpf(_cam_y, pos.y, 1.0 - exp(-delta / 0.07))
	pos.y = _cam_y
	# Sliding along lumpy rock also makes the body speed up and stall sideways. A very short
	# horizontal damping hides that; it is short enough (about 0.2 m of lag at a full run) not to feel floaty.
	var flat := Vector2(pos.x, pos.z)
	if flat.distance_to(_cam_xz) > 0.6:
		_cam_xz = flat
	_cam_xz = _cam_xz.lerp(flat, 1.0 - exp(-delta / 0.04))
	pos.x = _cam_xz.x
	pos.z = _cam_xz.y
	# the body turns onto a surface in physics ticks; the picture interpolates that turn between ticks.
	# Mouse yaw stays instant (it is already in the current basis and does not change the up vector).
	var up_i := _prev_up.slerp(_curr_up, Engine.get_physics_interpolation_fraction()) if _prev_up.dot(_curr_up) < 0.99999 else _curr_up
	var body_basis := global_transform.basis
	if up_i.dot(body_basis.y) < 0.99999:
		body_basis = (Basis(Quaternion(body_basis.y, up_i.normalized())) * body_basis).orthonormalized()
	var target := body_basis * Basis(Vector3.RIGHT, _pitch)
	if clinging or _cam_blend > 0.0:
		# a clinging camera follows the body's up vector; after grabbing or letting go it eases there
		_cam_blend = maxf(_cam_blend - delta, 0.0)
		_cam_basis = _cam_basis.slerp(target, 1.0 - exp(-10.0 * delta)).orthonormalized() if _cam_blend > 0.0 else target
		camera.global_transform = Transform3D(_cam_basis, ipos + up_i * _eye_height)
		return
	_cam_basis = target
	camera.global_transform = Transform3D(
		Basis.from_euler(Vector3(_pitch, rotation.y, 0.0)), pos + Vector3.UP * _eye_height)

## SPECTATING (changed after the lead's review): a caught hider used to listen through the hunter's ears, which let a player who is
## out relay actionable information (where the hunter is, what it hears) to teammates over voice chat. Now an eliminated player
## perceives NOTHING live that belongs to the hunt: it stays where it fell, hears only the shared ambience of the cave (the same for
## everybody, so worthless to relay) and sees the countdown and the number caught (public on every HUD). The full story arrives
## on the result screen. `spectating` is kept false; the follow-the-hunter code is gone.
var spectating := false
func _spectate_target() -> Node3D:
	return null

## Where the ground is felt from: the body, or the hunter's body while spectating.
func listen_ground_position() -> Vector3:
	var s := _spectate_target() if (dead and is_local) else null
	return s.global_position if s != null else global_position

func get_ear_position() -> Vector3:
	return camera.global_position

## Sensitivity of the ground sense right now (Spec D). Stillness is the amplifier. The hunter feels the ground more.
func get_k_ground() -> float:
	return _k_ground_base() * (HUNTER_GROUND_MULT if role == "hunter" else 1.0)

func _k_ground_base() -> float:
	if listening_left > 0.0:
		return T.k_ground_still * LISTEN_GROUND_MULT
	if downed:
		return T.k_ground_downed
	if is_moving:
		if carrying or current_mode == "run":
			return T.k_ground_run
		match current_mode:
			"walk": return T.k_ground_walk
			"crawl": return T.k_ground_crawl
			_: return T.k_ground_creep
	if still_time >= T.stillness_delay:
		return T.k_ground_still
	if crawling:
		return T.k_ground_crawl
	return T.k_ground_creep

func _unhandled_input(event: InputEvent) -> void:
	if not is_local:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if clinging:
			global_transform.basis = (Basis(cling_up, -event.relative.x * T.mouse_sensitivity) * global_transform.basis).orthonormalized()
		else:
			rotation.y -= event.relative.x * T.mouse_sensitivity
		_pitch = clampf(_pitch - event.relative.y * T.mouse_sensitivity, -1.4, 1.4)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	_pounce_cd = maxf(_pounce_cd - delta, 0.0)
	_melee_cd = maxf(_melee_cd - delta, 0.0)
	_tick_windup(delta)
	ability_cd = maxf(ability_cd - delta, 0.0)
	overload_left = maxf(overload_left - delta, 0.0)
	hit_fx_left = maxf(hit_fx_left - delta, 0.0)
	_stagger_left = maxf(_stagger_left - delta, 0.0)
	_stomp_slow = maxf(_stomp_slow - delta, 0.0)
	listening_left = maxf(listening_left - delta, 0.0)
	_burst_left = maxf(_burst_left - delta, 0.0)
	_rampage_left = maxf(_rampage_left - delta, 0.0)
	_hush_left = maxf(_hush_left - delta, 0.0)
	_reel_left = maxf(_reel_left - delta, 0.0)
	if _hush_left > 0.0 and (velocity.length() > 0.5 or _dig_acc > 0.0):
		_hush_left = 0.0
	for i in _cds.size():
		_cds[i] = maxf(float(_cds[i]) - delta, 0.0)
	_dodge_cd = maxf(_dodge_cd - delta, 0.0)
	if not is_local:
		if multiplayer.is_server():
			# Host side of a client's player: interaction and the pounce sweep are host logic.
			_update_interact(true)
			net_interact_pressed = false  # a press lasts one tick, so it cannot go stale
			if net_lunging:
				_check_pounce_hit(_lunge_from)
			_lunge_from = global_position
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or test_drive or test_capture
	water_depth = _cave_water_depth()
	# Safety net: whatever put a body outside the map (a bad start place, a collision gap), it comes back to the last ground it stood on.
	if is_on_floor() and global_position.y > -2.5:
		_safe_t += delta
		if _safe_t > 0.3:
			_safe_t = 0.0
			_safe_pos = global_position
	elif global_position.y < -4.0 and _safe_pos != Vector3.INF:
		global_position = _safe_pos + Vector3.UP * 0.1
		velocity = Vector3.ZERO
		return
	var input_dir := Vector2.ZERO
	if not incapacitated and captured:
		input_dir = test_dir if test_drive else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	_update_crawl(captured)
	_update_interact(captured)
	_update_mode(captured)
	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var wish := global_transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)
	wish.y = 0.0
	wish = wish.normalized() * _mode_speed() * input_dir.length()

	if captured and not incapacitated:
		_handle_actions(input_dir, wish, forward)
	elif captured and downed:
		_handle_tribe_calls()  # a downed player can still warn teammates

	_update_slope_limit()
	var digging := _update_dig(delta, captured)
	digging_now = digging                              # read by the creature model's animation
	if digging:
		wish = Vector3.ZERO     # clawing: you stay put
	if _cling_step(delta, captured, input_dir):
		_after_move(delta, input_dir)
		return
	gliding = _glide_wanted(captured) and not is_on_floor() and _lunge_time <= 0.0 and _dash_time <= 0.0
	var lunging := _lunge_time > 0.0
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	# Pushing into a wall: the slide keeps handing back a velocity the body did not really have, so the next tick accelerates again and
	# the speed flickers between the wish and nothing (and with it the footsteps and the moving state). Start from the speed the body
	# actually achieved instead, so a blocked body settles at rest.
	var real_h := Vector3(get_real_velocity().x, 0.0, get_real_velocity().z)
	if is_on_floor() and get_floor_normal().y > 0.9 and hv.length() > 0.3 and real_h.length() < hv.length() * 0.4 and _reel_left <= 0.0 and _lunge_time <= 0.0 and _dash_time <= 0.0:
		hv = real_h
	if _reel_left > 0.0:
		var puller = SensoryBus.entities.get(_reel_id)
		if puller != null and is_instance_valid(puller):
			var to_h: Vector3 = puller.global_position - global_position
			to_h.y = 0.0
			if to_h.length() > 1.1:
				hv = to_h.normalized() * TONGUE_PULL_SPEED
			else:
				hv = Vector3.ZERO
				_reel_left = 0.0
		else:
			_reel_left = 0.0
	elif _lunge_time > 0.0:
		_lunge_time -= delta
		hv = _lunge_dir * (T.pounce_distance / T.pounce_time)
	elif _dash_time > 0.0:
		_dash_time -= delta
		hv = _dash_dir * (T.dodge_distance / T.dodge_time)
	elif gliding:
		hv = hv.move_toward(_glide_target(input_dir), 6.0 * delta)
	else:
		hv = hv.move_toward(wish, T.accel * delta)
	velocity.x = hv.x
	velocity.z = hv.z
	var jump_now := test_jump or (captured and not test_drive and Input.is_action_just_pressed("jump"))
	test_jump = false
	if jump_now and not _space_used and is_on_floor() and water_depth <= T.swim_depth and not crawling and not carrying and not pushing and not incapacitated:
		velocity.y = JUMP_SPEED
		_last_space_t = Time.get_ticks_msec() / 1000.0
	elif is_on_floor():
		velocity.y = -0.5
	elif gliding:
		# sink towards a steady rate; looking down dives (faster, steeper), looking up flares (slower)
		velocity.y = minf(move_toward(velocity.y, -_glide_sink(), 14.0 * delta), 0.0)
	else:
		velocity.y -= 9.8 * delta
	move_and_slide()
	_track_landing()

	if lunging:
		_check_pounce_hit(_lunge_from)
		_lunge_from = global_position
		_trail_tick += 1
		if _trail_tick % 2 == 0:
			_spawn_afterimage()
		for k in get_slide_collision_count():
			var n := get_slide_collision(k).get_normal()
			if absf(n.y) < 0.5 and n.dot(_lunge_dir) < -0.5:
				_lunge_time = 0.0  # lunge stops early on hitting a wall (C1)

	_after_move(delta, input_dir)

func _glide_wanted(captured: bool) -> bool:
	if clinging or incapacitated or carrying or pushing:
		return false
	if test_drive:
		return test_glide
	return captured and Input.is_action_pressed("jump") and not _glide_block and velocity.y < 0.3   # hold Space once you are falling

func _glide_sink() -> float:
	var k := clampf(-_pitch / 0.8, -1.0, 1.0)       # 1 looking down, -1 looking up, 0 level
	return GLIDE_SINK * (1.0 + k * (1.5 if k > 0.0 else 0.4))

## Where the horizontal velocity heads while gliding: forward along the facing, strafing a little.
func _glide_target(input_dir: Vector2) -> Vector3:
	var f := -global_transform.basis.z
	f.y = 0.0
	f = f.normalized()
	var r := global_transform.basis.x
	r.y = 0.0
	r = r.normalized()
	var k := clampf(-_pitch / 0.8, -1.0, 1.0)
	var speed := GLIDE_SPEED * (1.0 + k * (0.3 if k > 0.0 else 0.25))
	var back := maxf(input_dir.y, 0.0)          # S brakes
	return f * speed * (1.0 - 0.8 * back) + r * input_dir.x * speed * GLIDE_STEER

## Puppets: take the other peer's body orientation (up vector and facing) while it clings,
## or plain yaw otherwise. `blend` 1 snaps, a smaller value eases (client side snapshots).
func apply_net_orientation(is_clinging: bool, up: Vector3, fwd: Vector3, yaw: float, blend: float = 1.0) -> void:
	net_clinging = is_clinging
	if is_clinging and up.length() > 0.5 and fwd.length() > 0.5:
		net_up = up.normalized()
		var f := (fwd - net_up * fwd.dot(net_up)).normalized()
		if f.length() < 0.5:
			return
		net_fwd = f
		var target := Basis(f.cross(net_up).normalized(), net_up, -f).orthonormalized()
		global_transform.basis = target if blend >= 1.0 else global_transform.basis.slerp(target, blend).orthonormalized()
		up_direction = net_up
	else:
		net_up = Vector3.UP
		up_direction = Vector3.UP
		if blend >= 1.0 or global_transform.basis.y.dot(Vector3.UP) < 0.999:
			global_transform.basis = Basis.from_euler(Vector3(0.0, yaw, 0.0))
		else:
			rotation.y = lerp_angle(rotation.y, yaw, blend)

func _after_move(delta: float, input_dir: Vector2) -> void:
	_prev_pos = _curr_pos
	_curr_pos = global_position
	_prev_up = _curr_up
	_curr_up = global_transform.basis.y
	if input_dir.length() < 0.1:
		still_time += delta
	else:
		still_time = 0.0
	var along := velocity - up_direction * velocity.dot(up_direction)     # speed along the surface (ignores gravity and the stick)
	# the speed the body really covered, smoothed: a body pressed into a wall is not walking, however hard the slide tries
	var covered := (global_position - _curr_prev_pos).length() / maxf(delta, 0.0001)
	_real_speed = lerpf(_real_speed, covered, 1.0 - exp(-delta / 0.1))
	_curr_prev_pos = global_position
	var walking := _real_speed > (0.2 if is_moving else 0.35)           # hysteresis: starts above 0.35 m/s, stops below 0.2
	is_moving = input_dir.length() >= 0.1 and along.length() > 0.15 and walking and not gliding

## Clinging. Returns true on a tick spent clinging (the body has been moved here).
func _cling_step(delta: float, captured: bool, input_dir: Vector2) -> bool:
	_space_used = false
	if captured and not test_drive:
		if not Input.is_action_pressed("jump"):
			_glide_block = false
		if Input.is_action_just_pressed("jump"):
			var now := Time.get_ticks_msec() / 1000.0
			if clinging:
				_cling_on = false                     # Space while clinging: let go (no jump)
				_space_used = true
			elif not is_on_floor() and not incapacitated and not carrying and now - _last_space_t < DOUBLE_TAP_S:
				_cling_on = true                      # second press in the air: grab the nearest surface, if any
			_last_space_t = now
	if test_drive:
		_cling_on = test_cling
	if _cling_on and not clinging:
		var grab := _cling_ray(global_position + Vector3.UP * 0.5, _grab_dirs(), CLING_REACH)
		if grab.is_empty() or incapacitated:
			_cling_on = false
			return false
		clinging = true
		_glide_block = true
		cling_up = Vector3.UP
		_cling_target = grab["normal"]
		_cam_blend = 0.4
		_cam_basis = camera.global_transform.basis
	elif clinging and (not _cling_on or incapacitated or carrying):
		_cling_release()
		return false
	if not clinging:
		return false
	_lunge_time = 0.0
	_dash_time = 0.0
	gliding = false
	var b := global_transform.basis
	var wish := b * Vector3(input_dir.x, 0.0, input_dir.y)
	wish -= cling_up * wish.dot(cling_up)
	var wl := wish.length()
	wish = wish.normalized() * _mode_speed() * CLING_SPEED * (HUNTER_CLING_MULT if role == "hunter" else 1.0) * input_dir.length() if wl > 0.01 else Vector3.ZERO
	# find the surface to follow: a wall ahead (inside corner), the ground underfoot, or the face
	# beyond the edge (outside corner). Nothing in reach means the grip is lost.
	var center := global_position + cling_up * 0.5
	var hit := {}
	if wish != Vector3.ZERO:
		var ahead := _cling_ray(center, [wish], 0.75)
		if not ahead.is_empty() and (ahead["normal"] as Vector3).dot(cling_up) < 0.5:
			hit = ahead
	if hit.is_empty():
		hit = _cling_ray(center, [-_cling_target], 1.3)      # the surface we are holding (also right after a mid-air grab)
	if hit.is_empty():
		hit = _cling_ray(center, [-cling_up], 1.3)
	if hit.is_empty() and wish != Vector3.ZERO:
		var dirn := wish.normalized()
		hit = _cling_ray(center + dirn * 0.6, [(-cling_up - dirn * 0.9).normalized()], 1.5)
	if hit.is_empty():
		_cling_release()
		_cling_on = false
		return false
	_cling_target = hit["normal"]
	var tg := _cling_target
	if cling_up.dot(tg) < -0.98:
		tg = (tg + b.x * 0.5).normalized()      # straight reversal: turn through the side
	var new_up := cling_up.slerp(tg, 1.0 - exp(-CLING_TURN * delta)).normalized()
	if cling_up.dot(new_up) < 0.99999:
		global_transform.basis = (Basis(Quaternion(cling_up, new_up)) * global_transform.basis).orthonormalized()
	cling_up = new_up
	up_direction = cling_up
	floor_max_angle = deg_to_rad(100.0)
	floor_snap_length = 0.5
	var vp := velocity - cling_up * velocity.dot(cling_up)
	vp = vp.move_toward(wish, T.accel * delta)
	velocity = vp - cling_up * 1.5
	move_and_slide()
	var fw := -global_transform.basis.z
	if Vector2(fw.x, fw.z).length() > 0.3:
		_last_yaw = atan2(-fw.x, -fw.z)
	return true

## A hard landing (a drop of at least 1.6 m that was not a glide) is heard and felt: the price of dropping off a wall or ceiling.
func _track_landing() -> void:
	if clinging or is_on_floor():
		if is_on_floor() and _was_air and is_local and not _air_glided and NetSession.is_round() \
				and _air_top_y - global_position.y >= LAND_MIN_DROP and not dead:
			SensoryBus.request_action(entity_id, "land")
		_was_air = false
		_air_top_y = global_position.y
		_air_glided = false
	else:
		if not _was_air:
			_air_top_y = global_position.y
		_was_air = true
		_air_top_y = maxf(_air_top_y, global_position.y)
		_air_glided = _air_glided or gliding

func _cling_release() -> void:
	# the origin is at the feet: keep the body's centre where it is, so letting go on a ceiling
	# drops you from where you hung and does not leave the capsule inside the rock
	var centre := global_position + cling_up * (stand_dims().y * 0.5)
	global_position = centre - Vector3.UP * (stand_dims().y * 0.5)
	velocity = Vector3.ZERO
	clinging = false
	_was_air = false
	_air_top_y = global_position.y
	_glide_block = true
	cling_up = Vector3.UP
	up_direction = Vector3.UP
	floor_snap_length = 0.4
	global_transform.basis = Basis.from_euler(Vector3(0.0, _last_yaw, 0.0))
	_cam_blend = 0.4

func _grab_dirs() -> Array:
	var f := -global_transform.basis.z
	var r := global_transform.basis.x
	return [f, -f, r, -r, Vector3.UP, Vector3.DOWN, (f + Vector3.UP).normalized(), (f + Vector3.DOWN).normalized()]

func _cling_ray(from: Vector3, dirs: Array, length: float) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var best := {}
	var bd := INF
	for d in dirs:
		var q := PhysicsRayQueryParameters3D.create(from, from + (d as Vector3).normalized() * length, 1)
		var h := space.intersect_ray(q)
		if not h.is_empty():
			var dist := from.distance_to(h["position"])
			if dist < bd:
				bd = dist
				best = h
	return best

## Digging. Finds the rock surface along the look direction, and every DIG_SECONDS x hardness
## asks TerrainSync for one bite (host validates; the edit then reaches both peers). Returns true
## while actively clawing so the caller can hold the body still.
func _update_dig(delta: float, captured: bool) -> bool:
	dig_hint = ""
	var sync := get_tree().get_first_node_in_group("terrain_sync") as TerrainSync
	var cave := get_tree().get_first_node_in_group("cave")
	if sync == null or cave == null or not captured or incapacitated or carrying or _lunge_time > 0.0 or _dash_time > 0.0:
		_dig_acc = 0.0
		return false
	var eye := camera.global_position
	var dir := -camera.global_transform.basis.z
	var vol: TerrainVolume = cave.volume
	var hit := Vector3.ZERO
	var found := false
	var s := 0.0
	while s <= DIG_REACH:
		var p: Vector3 = cave._local(eye + dir * s)
		if vol.sample(p) >= 0.0:
			hit = p + dir * 0.15
			found = true
			break
		s += 0.2
	if not found:
		_dig_acc = 0.0
		return false
	# Material of the SOLID sample nearest to the bite point (empty samples carry a material too,
	# which used to make a hard rock face look diggable).
	var c0 := Vector3i((hit / vol.voxel).round())
	var hardness := 1
	var mat := 0
	var best_d := INF
	for dz in range(-1, 2):
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var c := (c0 + Vector3i(dx, dy, dz)).clamp(Vector3i.ZERO, Vector3i(vol.nx, vol.ny, vol.nz))
				if vol.get_d(c.x, c.y, c.z) >= 0.0:
					var d := (Vector3(c) * vol.voxel).distance_squared_to(hit)
					if d < best_d:
						best_d = d
						hardness = vol.hardness_at(c.x, c.y, c.z)
						mat = vol.material[vol.idx(c.x, c.y, c.z)]
	if sync.blocked_by_water(cave._local(global_position), hit, dig_radius()):
		dig_hint = "Water: you cannot dig here"
		_dig_acc = 0.0
		return false
	if hardness > DIG_POWER:
		dig_hint = "Too hard to dig with your claws"
		if not (Input.is_action_pressed("dig") or test_dig):
			_dig_acc = 0.0
			return false
		# Holding right mouse on rock the claws cannot break: a failed strike, with its own loud ring.
		_dig_acc += delta
		if _dig_acc >= 0.8:
			_dig_acc = 0.0
			SensoryBus.request_action(entity_id, dig_action_for(mat))
		return true
	dig_hint = "Hold right mouse: dig"
	var held := Input.is_action_pressed("dig") or test_dig
	if not held:
		_dig_acc = 0.0
		return false
	_dig_acc += delta
	if _dig_acc >= dig_bite_seconds(hardness):
		_dig_acc = 0.0
		# A capsule from the body to the bite, not a lone sphere: digging up or down then leaves a ramp
		# you can walk, instead of a ledge above your head.
		var body: Vector3 = cave._local(global_position + Vector3.UP * 0.35)
		sync.request_dig("capsule", body, hit, dig_radius(), DIG_POWER)
		SensoryBus.request_action(entity_id, dig_action_for(mat))
	return true

## The sound / tremor signature of clawing at a material (TerrainVolume.Mat): hard rock and masonry
## are a failed strike.
static func dig_action_for(mat: int) -> String:
	match mat:
		TerrainVolume.Mat.EARTH: return "dig_earth"
		TerrainVolume.Mat.SEDIMENT: return "dig_sediment"
		TerrainVolume.Mat.SOFT_ROCK: return "dig_rock"
	return "dig_fail"

## Floors steeper than the normal limit are walkable inside dug tunnels (a round dug tunnel has a V floor,
## which adds sideways tilt: tests/tunnel_probe.gd), but generated rock keeps the usual limit.
func _update_slope_limit() -> void:
	var cave := get_tree().get_first_node_in_group("cave")
	var steep := false
	if cave != null and cave.get("terrain") != null:
		steep = (cave.terrain as TerrainWorld).is_dug_near(cave._local(global_position + Vector3.UP * 0.5))
	floor_max_angle = deg_to_rad(DUG_SLOPE_DEG if steep else T.max_slope_deg)

func _handle_tribe_calls() -> void:
	if Input.is_action_just_pressed("tribe_here"):
		SensoryBus.request_action(entity_id, "tribe_here")
	if Input.is_action_just_pressed("tribe_danger"):
		SensoryBus.request_action(entity_id, "tribe_danger")

func is_lunging() -> bool:
	return _lunge_time > 0.0

func interact_held() -> bool:
	return test_interact if test_drive else Input.is_action_pressed("interact")

## Host correction: the host rejected our position, so go back to where it says we are.
func snap_to(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_prev_pos = pos
	_curr_pos = pos

func _i_held() -> bool:
	if is_local:
		return interact_held()
	return net_interact_held

func _i_pressed() -> bool:
	if is_local:
		if test_drive:  # the bot's press edge
			var edge := test_interact and not _test_prev
			_test_prev = test_interact
			return edge
		return Input.is_action_just_pressed("interact")
	var p := net_interact_pressed
	net_interact_pressed = false
	return p

## G: throw a stone along the view (M9). The host owns the pouch and the cooldown.
func throw_stone() -> void:
	var dir := -camera.global_transform.basis.z
	dir = (dir + Vector3.UP * 0.18).normalized()      # a little loft, as when throwing at a far wall
	SensoryBus.request_throw(entity_id, get_ear_position(), dir)

## The round's countermeasures (hider: screech R, false call V, emergency burrow B; hunter: stomp R, roar V, listen B, trail T).
## The host validates and applies them; the cooldown here is only for the display and to keep a key from spamming requests.
func abilities() -> Array:
	return NetSession.loadout_for(entity_id, "hunter" if role == "hunter" else "hider")

func cooldown_of(slot: int) -> float:
	return ability_cd if slot == 0 else float(_cds[slot])

func use_ability(slot: int = 0) -> void:
	var list := abilities()
	if slot >= list.size() or cooldown_of(slot) > 0.0 or incapacitated or dead or held or carrying or listening_left > 0.0:
		return
	var action: String = list[slot]
	var cd: float = float(SensoryBus.COOLDOWNS[action])
	if slot == 0:
		ability_cd = cd
	else:
		_cds[slot] = cd
	if action == "stomp":
		_stomp_slow = SensoryBus.STOMP_WINDUP
	SensoryBus.request_action(entity_id, action)

func ability_name() -> String:
	return "STOMP" if role == "hunter" else "SCREECH"

## A countermeasure from the host lands on this player ("overload": a screech; "drop" / "stagger": a stomp).
func apply_effect(kind: String, secs: float) -> void:
	if kind.begins_with("reel:"):          # the hunter's tongue has you: reeled in, grip lost
		_reel_id = int(kind.substr(5))
		_reel_left = secs
		_cling_on = false
		if clinging:
			_cling_release()
		return
	match kind:
		"hit_taken", "hit_caught", "strike_hit", "strike_caught", "strike_miss":
			hit_fx_kind = kind
			hit_fx_left = secs
		"overload":
			overload_left = secs
			_rampage_left = 0.0               # a screech cuts a pursuit dig short: the counter to being dug out
		"drop":
			_stagger_left = secs
			_cling_on = false
			if clinging:
				_cling_release()
		"stagger":
			_stagger_left = secs
		"burst":
			_burst_left = secs
		"rampage":
			_rampage_left = secs
		"hush":
			_hush_left = secs
		"listen":
			listening_left = secs
			velocity.x = 0.0
			velocity.z = 0.0

func cancel_lunge() -> void:
	_lunge_time = 0.0
	_dash_time = 0.0

func _handle_actions(input_dir: Vector2, wish: Vector3, forward: Vector3) -> void:
	if Input.is_action_just_pressed("click"):
		SensoryBus.request_action(entity_id, "click")
	if Input.is_action_just_pressed("call"):
		SensoryBus.request_action(entity_id, "call")
	if Input.is_action_just_pressed("tribe_here"):
		SensoryBus.request_action(entity_id, "tribe_here")
	if Input.is_action_just_pressed("tribe_danger"):
		SensoryBus.request_action(entity_id, "tribe_danger")
	if Input.is_action_just_pressed("throw_stone") and not carrying and not clinging:
		throw_stone()
	if NetSession.is_round():
		var first_key := 3 if role == "hunter" else 2      # the hunter's key 2 is the strike
		if Input.is_action_just_pressed("key%d" % first_key) or test_ability:
			test_ability = false
			use_ability(0)
		for i in range(1, abilities().size()):
			if Input.is_action_just_pressed("key%d" % (first_key + i)) or test_slot == i:
				if test_slot == i:
					test_slot = -1
				use_ability(i)
	# Key 2 (hunter): a short claw strike on whatever is right in front; while running (Shift + moving) it is a lunge
	# instead. Digging is the right mouse button (hold), so defending yourself can never start an excavation.
	var lmb := Input.is_action_just_pressed("melee")
	var running := Input.is_action_pressed("sprint") and input_dir.length() > 0.1
	var want_melee := (lmb and not running) or test_melee
	test_melee = false
	if want_melee and role == "hunter":
		if _melee_cd <= 0.0 and _windup <= 0.0 and not incapacitated and _lunge_time <= 0.0:
			_windup = HUNTER_WINDUP
			_windup_dir = forward
			_melee_cd = HUNTER_STRIKE_COOLDOWN
			SensoryBus.request_action(entity_id, "hunter_windup")      # the tell: everyone nearby hears the planting thud
		want_melee = false
	if want_melee and _melee_cd <= 0.0 and not carrying and _lunge_time <= 0.0 and _dash_time <= 0.0:
		_melee_cd = 0.6
		_check_melee_hit(forward)   # strike first, then the noise (the noise would make prey bolt)
		SensoryBus.request_action(entity_id, "melee")
	var want_pounce := (lmb and running) or test_pounce
	test_pounce = false
	if want_pounce and _pounce_cd <= 0.0 and not crawling \
			and not carrying and _lunge_time <= 0.0:
		_lunge_dir = forward
		_lunge_from = global_position
		_lunge_time = T.pounce_time
		_pounce_cd = T.pounce_cooldown
		SensoryBus.request_action(entity_id, "pounce")
	if Input.is_action_just_pressed("dodge") and _dodge_cd <= 0.0 and _dash_time <= 0.0:
		_dash_dir = wish.normalized() if input_dir.length() > 0.1 else -forward
		_dash_time = T.dodge_time
		_dodge_cd = T.dodge_cooldown
		SensoryBus.request_action(entity_id, "dodge")

## Resolves the hunter's committed strike when its wind-up ends (the host decides what it catches).
func _tick_windup(delta: float) -> void:
	if _windup <= 0.0:
		return
	_windup -= delta
	if incapacitated or role != "hunter":
		_windup = 0.0
	elif _windup <= 0.0:
		_windup = 0.0
		_check_melee_hit(_windup_dir)

## Pounce hit: for the whole lunge your body is the weapon. Every physics frame the path
## travelled since the last frame is swept, and any prey within pounce_hit_radius of that
## path is hit (any direction, so no aiming cone). The lunge carries on through a hit.
func _check_melee_hit(forward: Vector3) -> void:
	if not multiplayer.is_server():
		if role == "hunter" and is_local:
			NetSync.send_melee(forward)      # the host decides whether the strike catches a hider
		return
	if role == "hunter":
		_hunter_catch(global_position, global_position + forward.normalized() * HUNTER_CATCH_REACH, true)
		return
	var f := Vector2(forward.x, forward.z).normalized()
	for p in get_tree().get_nodes_in_group("prey"):
		if not p.has_method("on_pounced"):
			continue
		var q := Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z)
		var along := q.dot(f)
		var lateral := absf(q.x * f.y - q.y * f.x)
		if along > -0.1 and along <= 1.1 and lateral <= 0.6:
			p.on_pounced(self)
			return

## The hunter's catch: any living hider within reach of the swept segment is caught (host decides).
func _hunter_catch(from: Vector3, to: Vector3, report: bool = false) -> void:
	var result := "strike_miss"
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var seg := b - a
	var len2 := seg.length_squared()
	for p in get_tree().get_nodes_in_group("players"):
		if p == self or p.dead or p.role == "hunter":
			continue
		var q := Vector2(p.global_position.x, p.global_position.z) - a
		var t := clampf(q.dot(seg) / len2, 0.0, 1.0) if len2 > 0.0001 else 0.0
		if (q - seg * t).length() <= HUNTER_CATCH_REACH * 0.6 and absf(p.global_position.y - global_position.y) < 2.0:
			var was_dead: bool = p.dead
			p.health.take_hit(self)          # round mode: the first hit wounds, the second catches (see Health)
			if p.dead and not was_dead:
				result = "strike_caught"
			elif result != "strike_caught":
				result = "strike_hit"
	if report and NetSession.is_round():
		Telemetry.outcome(result)
		SensoryBus.apply_effect_to(self, result, 1.3)      # the striker is told what the strike did: a hit, a catch or a miss

func _check_pounce_hit(from: Vector3) -> void:
	if not multiplayer.is_server():
		return  # the host decides what a pounce hits
	if role == "hunter":
		_hunter_catch(from, global_position)
		return
	var seg := Vector2(global_position.x - from.x, global_position.z - from.z)
	var len2 := seg.length_squared()
	for p in get_tree().get_nodes_in_group("prey"):
		if not p.has_method("on_pounced"):
			continue
		var q := Vector2(p.global_position.x - from.x, p.global_position.z - from.z)
		var t := clampf(q.dot(seg) / len2, 0.0, 1.0) if len2 > 0.0001 else 0.0
		if (q - seg * t).length() <= T.pounce_hit_radius:
			p.on_pounced(self)

## Damage entry point used by the predator; the rules live in Health.
func take_hit(source: Node) -> void:
	health.take_hit(source)

## Food (G, C5): F picks up / drops while standing; while crawling, hold E to push a carcass
## that is within push range in front of you.
func _update_interact(captured: bool) -> void:
	if not multiplayer.is_server():
		# Client: the host owns food, rescue and carrying. Send the press; the held flag rides
		# along with the movement packets. Results come back in the snapshot.
		var held := captured and not incapacitated and interact_held()
		if held and not _was_held:
			NetSync.send_interact_press()
		_was_held = held
		return
	if carrying and (incapacitated or not is_instance_valid(held_food)):
		release_food()
	pushing = false
	rescuing = null
	var foods := get_tree().get_nodes_in_group("food")
	if not captured or incapacitated:
		for f in foods:
			if f.pushed_by == self:
				f.pushed_by = null
		return
	# Rescue (Spec K): hold interact within 1.2 m of a downed teammate.
	var mate := _nearest_downed_teammate()
	if mate != null:
		if _i_held() and not carrying:
			rescuing = mate
			mate.health.rescue_hold(self, get_physics_process_delta_time())
		return
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	if carrying:
		if _i_pressed():
			release_food()
		return
	var best: Node3D = null
	var best_d := INF
	var reach := T.push_range if crawling else 1.2
	for f in foods:
		var to: Vector3 = f.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > reach or d >= best_d:
			continue
		if crawling and d > 0.1 and fwd.dot(to / d) < 0.3:
			continue
		best = f
		best_d = d
	if crawling:
		pushing = best != null and _i_held()
		for f in foods:
			if f == best and pushing:
				f.pushed_by = self
			elif f.pushed_by == self:
				f.pushed_by = null
	elif best != null and _i_pressed():
		held_food = best
		best.carried_by = self
		best.pushed_by = null
		carrying = true

## Drops the carried food in front of the player (also used on Downed and on deposit).
func release_food() -> void:
	if is_instance_valid(held_food):
		held_food.carried_by = null
		var fwd := -global_transform.basis.z
		fwd.y = 0.0
		held_food.global_position = global_position + fwd.normalized() * 0.5
	held_food = null
	carrying = false

func _update_crawl(captured: bool) -> void:
	if role == "hunter":
		crawling = false        # too big for crawlspaces
		_apply_capsule()
		return
	if test_drive:
		if test_crawl and not crawling and not carrying:
			crawling = true
		elif not test_crawl and crawling and _can_stand():
			crawling = false
	elif captured and Input.is_action_just_pressed("crawl_toggle") and not carrying:
		if not crawling:
			crawling = true
		elif _can_stand():
			crawling = false
	if carrying and crawling and _can_stand():
		crawling = false
	_apply_capsule()

## The body shape follows the stance (standing, crawling) and the role (the hunter is bigger).
func _apply_capsule() -> void:
	var radius := T.crawl_capsule_radius if crawling else stand_dims().x
	var height := T.crawl_capsule_height if crawling else stand_dims().y
	if not is_equal_approx(_capsule.height, height) or not is_equal_approx(_capsule.radius, radius):
		_capsule.radius = radius
		_capsule.height = height
		_col.position.y = height * 0.5
	var eye := T.eye_height_crawl if (crawling or downed) else T.eye_height_stand
	_eye_height = move_toward(_eye_height, eye, 2.0 * get_physics_process_delta_time())

func _nearest_downed_teammate() -> Node3D:
	var best: Node3D = null
	var best_d := T.interact_range
	for p in get_tree().get_nodes_in_group("players"):
		if p == self or not p.downed or p.dead:
			continue
		var d: float = Vector2(p.global_position.x - global_position.x,
			p.global_position.z - global_position.z).length()
		if d <= best_d:
			best = p
			best_d = d
	return best

func _can_stand() -> bool:
	var q := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 0.05,
		global_position + Vector3.UP * T.standup_clearance, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _update_mode(captured: bool) -> void:
	if test_drive:
		current_mode = "crawl" if crawling else test_mode
		return
	if crawling:
		current_mode = "crawl"
	elif captured and Input.is_action_pressed("sprint"):
		current_mode = "run"
	elif captured and Input.is_action_pressed("creep"):
		current_mode = "creep"
	else:
		current_mode = "walk"

func _cave_water_depth() -> float:
	var cave := get_tree().get_first_node_in_group("cave")
	if cave != null and cave.has_method("water_depth_at"):
		return cave.water_depth_at(global_position)
	return 0.0

## Under the surface: the eyes are below the water. A hider is small (eye 0.5 m standing, 0.3 crawling), so a pool deeper than that hides it
## completely: it makes no sonar, no calls and no voice, sees nothing and forgets the map (see SensoryBus.MUTED_UNDERWATER, the renderer).
func is_submerged() -> bool:
	var cave := get_tree().get_first_node_in_group("cave")
	if cave == null or not cave.has_method("water_depth_at"):
		return false
	var eye := T.eye_height_crawl if (crawling or downed) else T.eye_height_stand
	return cave.water_depth_at(global_position + Vector3.UP * eye) > 0.0

func is_wading() -> bool:
	return water_depth > T.wade_depth

func is_swimming() -> bool:
	return water_depth > T.swim_depth

func _mode_speed() -> float:
	var s: float
	match current_mode:
		"creep": s = T.speed_creep
		"run": s = T.carry_run_speed if carrying else T.speed_run
		"crawl": s = T.speed_crawl
		_: s = T.carry_walk_speed if carrying else T.speed_walk
	if role == "hunter":
		s *= HUNTER_SPEED_MULT
		if _windup > 0.0:
			s *= HUNTER_WINDUP_SLOW      # committed: it cannot chase while it strikes
	if injured:
		s *= T.injured_speed_mult
	if listening_left > 0.0:
		return 0.0                   # listening to the ground: it holds perfectly still
	if _stagger_left > 0.0:
		s *= 0.35                    # shaken by a stomp
	if _stomp_slow > 0.0:
		s *= HUNTER_WINDUP_SLOW      # committed to the stomp
	if pushing:
		s = minf(s, T.push_speed)
	if water_depth > T.swim_depth:
		s = minf(s, T.speed_walk) * T.swim_speed_mult      # deep water: no sprint, slow
	elif water_depth > T.wade_depth:
		s *= T.wade_speed_mult
	return s
