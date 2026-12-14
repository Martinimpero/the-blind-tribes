extends Node
## Ability bar feedback: using an ability flashes its card and shows what it cost, becoming ready again pulses it.
## Run: godot --headless --path . res://tests/bar_feedback_test.tscn
var failed := 0
func ok(c: bool, m: String) -> void:
	print("BARTEST %s: %s" % ["ok  " if c else "FAIL", m])
	if not c:
		failed += 1
func _ready() -> void:
	var bar := AbilityBar.new()
	add_child(bar)
	var mk := func(cd: float) -> Array:
		return [{"key": "2", "name": "SCREECH", "icon": "screech", "cd": cd, "max": 25.0}]
	bar.set_slots(mk.call(0.0))
	ok(bar._used.is_empty() and bar._note == "", "ready: no flash yet")
	bar.set_slots(mk.call(25.0))
	ok(bar._used.has("2"), "using it flashes the card")
	ok(bar._note.begins_with("Screech"), "and shows its consequence: " + bar._note)
	bar.set_slots(mk.call(10.0))
	ok(not bar._ready_flash.has("2"), "still cooling down: no ready pulse")
	bar.set_slots(mk.call(0.0))
	ok(bar._ready_flash.has("2"), "ready again: the card pulses")
	for n in ["LOUD SONAR", "SCREECH", "FALSE CALL", "BURROW", "HUSH", "STOMP", "ROAR", "LISTEN", "TRAIL", "PURSUIT DIG"]:
		ok(AbilityBar.CONSEQUENCE.has(n), "consequence text for " + n)
	print("BARTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
