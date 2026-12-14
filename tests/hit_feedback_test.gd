extends Node
## Hit feedback: a hider is told when it is hit and caught, a hunter is told when its strike misses, and the pause page explains
## every ability of both roles. Run: godot --headless --path . res://tests/hit_feedback_test.tscn
var failed := 0
var t := 0.0
var pl: Node
func ok(c: bool, m: String) -> void:
	print("HITFX %s: %s" % ["ok  " if c else "FAIL", m])
	if not c:
		failed += 1
func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())
func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		return
	if t < 2.0:
		return
	pl.set_role("hider")
	pl.health._grace_until = -1.0
	pl.health.take_hit(null)
	ok(pl.hit_fx_kind == "hit_taken" and pl.hit_fx_left > 1.0, "the first hit tells the hider: " + pl.hit_fx_kind)
	pl.health._grace_until = -1.0
	pl.health.take_hit(null)
	ok(pl.hit_fx_kind == "hit_caught", "the second tells it it is caught: " + pl.hit_fx_kind)
	pl.set_role("hunter")
	pl.hit_fx_kind = ""
	pl.hit_fx_left = 0.0
	pl._hunter_catch(pl.global_position, pl.global_position + Vector3(0, 0, 3), true)
	ok(pl.hit_fx_kind == "strike_miss", "a strike on nothing says MISSED: " + pl.hit_fx_kind)
	for n in ["SCREECH", "FALSE CALL", "BURROW", "HUSH"]:
		ok(UiText.pause_help("hider").contains(n), "pause page (hider) explains " + n)
	for n in ["STRIKE", "STOMP", "ROAR", "LISTEN", "TRAIL", "PURSUIT DIG"]:
		ok(UiText.pause_help("hunter").contains(n), "pause page (hunter) explains " + n)
	ok(UiText.pause_help("hider").contains("LOUD SONAR") and UiText.pause_help("hider").contains("DIG"), "and the shared controls")
	print("HITFX DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
