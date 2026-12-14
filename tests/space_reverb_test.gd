extends Node
## The room's sound follows how open the place is: a tight spot gives a smaller, drier reverb than a big chamber, and the effect
## sits on the master bus. Run: Godot --headless --path . res://tests/space_reverb_test.tscn
var failed := 0
var pl: Node3D
var perc: Node
var t := 0.0
var step := 0
var world: Node

func ok(c: bool, msg: String) -> void:
	print("SPACETEST %s: %s" % ["ok  " if c else "FAIL", msg])
	if not c:
		failed += 1

func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = 1
	world = load("res://scenes/main.tscn").instantiate()
	add_child(world)

func _process(delta: float) -> void:
	t += delta
	pl = get_tree().get_first_node_in_group("players")
	if pl == null or t < 1.5:
		return
	if perc == null:
		for c in world.get_children():
			if c.get_script() == load("res://scripts/player_perception.gd"):
				perc = c
		return
	var tight: Dictionary = perc.reverb_for(0.05)
	var big: Dictionary = perc.reverb_for(0.95)
	ok(float(big["room_size"]) > float(tight["room_size"]) and float(big["wet"]) > float(tight["wet"]), "a big chamber has a longer, wetter reverb than a tight tunnel")
	var found := false
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectReverb:
			found = true
	ok(found, "the reverb sits on the master bus")
	var o: float = perc.measure_openness()
	ok(o >= 0.0 and o <= 1.0, "the measured openness is a fraction (%.2f)" % o)
	print("SPACETEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
