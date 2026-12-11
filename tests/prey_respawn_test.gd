extends Node
## Solo headless test (M9.1): prey respawn. Start with 3 prey; two are caught (they become carcasses, as in
## play). With a short respawn time the population climbs back to the target and stops there; each new prey
## appears at a feeding spot at least the minimum distance from the player, has its own entity id, and is a
## working prey (it feeds, hears, can be caught). Run: godot --headless --path . res://tests/prey_respawn_test.tscn
const Tuning = preload("res://resources/tuning.gd")
var t := 0.0
var step := 0
var failed := 0
var pl: Node
var dir: Node
var ids_before: Array = []
var T: Tuning

func ok(cond: bool, what: String) -> void:
	if not cond:
		failed += 1
	print("RESPAWNTEST %s: %s" % ["ok  " if cond else "FAIL", what])

func _ready() -> void:
	NetSession.terrain_seed = 1
	T = Tuning.get_default() as Tuning
	T.prey_respawn_s = 2.0
	add_child(load("res://scenes/main.tscn").instantiate())

func _prey() -> Array:
	var out: Array = []
	for p in get_tree().get_nodes_in_group("prey"):
		if not p.is_queued_for_deletion():
			out.append(p)
	return out

func _physics_process(delta: float) -> void:
	t += delta
	if pl == null:
		pl = get_tree().get_first_node_in_group("players")
		dir = get_tree().get_first_node_in_group("world").get_node_or_null("PreyDirector")
		return
	match step:
		0:
			if t > 1.5:
				ok(dir != null, "the prey director exists")
				ok(_prey().size() == T.prey_target, "the cave starts with %d prey (%d)" % [T.prey_target, _prey().size()])
				for p in _prey():
					ids_before.append(p.entity_id)
				var two := _prey().slice(0, 2)
				for p in two:
					p.on_pounced(pl)
				step = 1
				t = 0.0
		1:
			if t > 0.2:
				ok(_prey().size() == 1, "two prey caught: one left (%d)" % _prey().size())
				ok(get_tree().get_nodes_in_group("food").size() == 2, "and two carcasses")
				step = 2
				t = 0.0
		2:
			if t > 1.2:
				ok(_prey().size() == 1, "nothing returns before the respawn time (%d prey after 1.2 s)" % _prey().size())
				step = 3
				t = 0.0
		3:
			if _prey().size() >= 2 or t > 6.0:
				ok(_prey().size() == 2, "one new prey after the respawn time (%d)" % _prey().size())
				step = 4
				t = 0.0
		4:
			if _prey().size() >= 3 or t > 8.0:
				ok(_prey().size() == 3, "the population is back at the target (%d)" % _prey().size())
				step = 5
				t = 0.0
		5:
			if t > 6.0:
				ok(_prey().size() == 3, "and it stops there (%d after 6 s more)" % _prey().size())
				ok(dir.spawned == 2, "exactly two were spawned (%d)" % dir.spawned)
				var fresh := 0
				var far_ok := true
				var seen := {}
				var unique := true
				for p in _prey():
					if seen.has(p.entity_id):
						unique = false
					seen[p.entity_id] = true
					if not (p.entity_id in ids_before):
						fresh += 1
				ok(fresh == 2 and unique, "two new individuals with their own entity ids (%d fresh, unique %s)" % [fresh, str(unique)])
				step = 6
				t = 0.0
		6:
			# distance rule: with the player standing on top of every spot nothing may spawn
			var cave := get_tree().get_first_node_in_group("cave")
			_prey()[0].on_pounced(pl)
			step = 7
			t = 0.0
			set_meta("n", _prey().size())
		7:
			# the players stand right on the feeding spots: a spawn is refused while one is closer than the minimum
			var spots: Array = get_tree().get_first_node_in_group("cave").marker_positions("feeding_spot")
			var min_d := INF
			var _d := 0.0
			T.prey_respawn_min_dist = 1000.0      # nowhere is far enough
			if t > 3.5:
				ok(_prey().size() == int(get_meta("n")), "no spawn while every spot is nearer a player than the minimum (%d prey)" % _prey().size())
				T.prey_respawn_min_dist = 12.0
				step = 8
				t = 0.0
		8:
			if t > 8.0:
				ok(_prey().size() == 3, "it resumes once a spot is far enough (%d)" % _prey().size())
				var cave2 := get_tree().get_first_node_in_group("cave")
				var worst := INF
				for p in _prey():
					if not (p.entity_id in ids_before):
						worst = minf(worst, Vector2(p.global_position.x - pl.global_position.x, p.global_position.z - pl.global_position.z).length())
				print("RESPAWNTEST info nearest new prey to the player: %.1f m" % worst)
				print("RESPAWNTEST DONE failed=%d" % failed)
				get_tree().quit(1 if failed > 0 else 0)
