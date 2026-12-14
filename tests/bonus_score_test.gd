extends Node
## Bonus points: a decoy the hunter walks up to and a close call survived earn a point each, capped, and spamming earns nothing.
## Run: godot --headless --path . res://tests/bonus_score_test.tscn
const SE = preload("res://scripts/sensory_event.gd")
var failed := 0
var t := 0.0
var rm: Node
var hunter: Node

func ok(c: bool, m: String) -> void:
	if not c:
		failed += 1
	print("BONUSTEST %s: %s" % ["ok  " if c else "FAIL", m])

func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	add_child(load("res://scenes/main.tscn").instantiate())

func _decoy(at: Vector3, owner: int) -> void:
	var ev = SE.new()
	ev.type = SE.Type.TRIBE_CALL
	ev.variant = 2
	ev.origin = at
	ev.source_id = owner
	rm._score_event(ev)

func _physics_process(delta: float) -> void:
	t += delta
	if t < 1.5:
		return
	rm = get_tree().get_first_node_in_group("round")
	hunter = get_tree().get_first_node_in_group("predator")
	if rm == null or hunter == null:
		return
	rm.state = rm.S.HUNT
	_decoy(hunter.global_position + Vector3(1.5, 0, 0), 2)
	rm._tick_bonus()
	ok(int(rm._bonus_of(2)["decoy"]) == 1, "a decoy the hunter walks up to earns a point")
	_decoy(hunter.global_position + Vector3(60, 0, 0), 2)
	rm._tick_bonus()
	ok(int(rm._bonus_of(2)["decoy"]) == 1, "a decoy the hunter ignores earns nothing")
	for i in 6:
		_decoy(hunter.global_position, 2)
		rm._tick_bonus()
	ok(int(rm._bonus_of(2)["decoy"]) == 2, "decoys are capped at 2 a round (%d)" % int(rm._bonus_of(2)["decoy"]))
	rm.state = rm.S.ENDED
	_decoy(hunter.global_position, 3)
	rm._tick_bonus()
	ok(int(rm._bonus_of(3)["decoy"]) == 0, "nothing counts outside the hunt")
	print("BONUSTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
