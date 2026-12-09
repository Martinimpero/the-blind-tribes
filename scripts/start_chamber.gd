extends CanvasLayer
## The start chamber's deposit area and the session HUD (Spec M). A food object inside the
## deposit area counts once and is consumed; at the goal the session is won.

const Tuning = preload("res://resources/tuning.gd")

var T := Tuning.get_default() as Tuning
var player: Node3D
var cave: Node3D
var count: int = 0
var won: bool = false
var lost: bool = false

const DEPOSIT_RADIUS := 3.5

var _counter := Label.new()
var _hint := Label.new()
var _banner := Label.new()
var _status := Label.new()
var _center: Vector3

func _ready() -> void:
	add_to_group("chamber")
	_center = (cave.get_node("deposit") as Node3D).global_position
	for l in [_counter, _hint, _banner, _status]:
		l.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0))
		add_child(l)
	for l in [_counter, _hint]:
		l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		l.grow_vertical = Control.GROW_DIRECTION_BEGIN
		l.offset_left = 16
	_counter.offset_top = -64
	_hint.offset_top = -36
	_hint.add_theme_font_size_override("font_size", 14)
	_status.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_status.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_status.offset_right = -16
	_status.offset_top = 12
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_banner.add_theme_font_size_override("font_size", 40)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_refresh()

func _refresh() -> void:
	_counter.text = "Food  %d / %d" % [count, T.session_goal_food]
	if won:
		_banner.text = "SESSION WON"
	elif lost:
		_banner.text = "SESSION LOST
both players are dead"

func _physics_process(_delta: float) -> void:
	if player == null:
		return
	_status.text = _status_text()
	if not won and not lost:
		var alive := false
		for p in get_tree().get_nodes_in_group("players"):
			if not p.dead:
				alive = true
		if not alive:
			lost = true  # the session ends when both players are dead (Spec K)
			_refresh()
	for f in (get_tree().get_nodes_in_group("food") if multiplayer.is_server() else []):
		var d := Vector2(f.global_position.x - _center.x, f.global_position.z - _center.z).length()
		if d <= DEPOSIT_RADIUS and not f.is_queued_for_deletion():
			if f.carried_by == player:
				player.release_food()
			f.pushed_by = null
			f.remove_from_group("food")
			NetSync.food_removed(f)
			f.queue_free()
			count += 1
			if count >= T.session_goal_food:
				won = true
			_refresh()
	var lines: Array[String] = []
	if player.get("dig_hint") != null and player.dig_hint != "":
		lines.append(player.dig_hint)
	var pounce := _pounce_hint()
	if pounce != "":
		lines.append(pounce)
	var food := _hint_text()
	if food != "":
		lines.append(food)
	_hint.text = "
".join(lines)

func _status_text() -> String:
	var h = player.health
	match h.state:
		h.State.INJURED:
			var rest := "  (rest in the start chamber: %d s)" % int(ceil(T.heal_rest_s - h.rest_progress))
			return "INJURED" + rest
		h.State.DOWNED:
			return "DOWNED  bleed-out %d s   (Z / X to call for help)" % int(ceil(h.bleed_left))
		h.State.DEAD:
			return "DEAD"
	return ""

func _hint_text() -> String:
	if player.rescuing != null:
		return "Reviving... %.1f / %d s (a hit on you cancels it)" % [player.rescuing.health.revive_progress, int(T.revive_s)]
	for p in get_tree().get_nodes_in_group("players"):
		if p != player and p.downed and not p.dead 				and p.global_position.distance_to(player.global_position) <= T.interact_range + 0.3:
			return "Hold F: revive teammate (%d s)" % int(T.revive_s)
	if player.carrying:
		var t := "F: drop    (carrying: slower and loud; you cannot crawl while carrying)"
		var mouth := Vector3(6.0, 0.0, -12.0)  # the crawl tunnel home
		if cave.get("mouth") != null:
			mouth = cave.get("mouth")
		if Vector2(player.global_position.x - mouth.x, player.global_position.z - mouth.z).length() < 9.0:
			t += "
The way home is a crawlspace: drop it at the tunnel mouth, crawl (C), then hold F to push it through"
		return t
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	for f in get_tree().get_nodes_in_group("food"):
		var to: Vector3 = f.global_position - player.global_position
		to.y = 0.0
		var d: float = to.length()
		if player.crawling and d <= T.push_range + 0.3:
			if d > 0.1 and fwd.dot(to / d) < 0.3:
				return "Turn to face the carcass, then hold F to push it (hold F and S to pull it back)"
			return "Hold F: push food (keep crawling forward)   |   hold F and S: pull it back"
		if not player.crawling and d <= 1.2:
			return "F: pick up    (or crawl with C and hold F to push it)"
	return ""

## Why a pounce would or would not land right now (the lunge is 3 m and only hits within
## 0.8 m of the path your body sweeps; it works at any speed, but not crawling or carrying).
func _pounce_hint() -> String:
	var best: Node3D = null
	var best_d := 7.0
	for p in get_tree().get_nodes_in_group("prey"):
		var d: float = Vector2(p.global_position.x - player.global_position.x,
			p.global_position.z - player.global_position.z).length()
		if d < best_d:
			best_d = d
			best = p
	if best == null:
		return ""
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	var to: Vector3 = best.global_position - player.global_position
	to.y = 0.0
	var along: float = to.dot(fwd.normalized())
	var lateral: float = absf(to.x * fwd.z - to.z * fwd.x) / maxf(fwd.length(), 0.001)
	var reach := T.pounce_distance + T.pounce_hit_radius
	var verdict := "Right mouse to lunge (your whole body hurts during the lunge)"
	if player.crawling:
		verdict = "crawling: press C to stand first"
	elif player.carrying:
		verdict = "carrying food: drop it first (F)"
	elif along < -T.pounce_hit_radius or along > reach:
		verdict = "out of lunge reach (%.1f m ahead; reaches %.1f m)" % [along, reach]
	elif lateral > T.pounce_hit_radius:
		verdict = "off the lunge line by %.1f m: turn toward it" % lateral
	elif best.get("state") == 2:
		verdict = "it is bolting: pounce misses"
	return "Nearest prey %.1f m: %s" % [best_d, verdict]
