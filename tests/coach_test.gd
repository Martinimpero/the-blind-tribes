extends Node
## Coach tips: round 1 starts with the basics, later rounds introduce the advanced abilities, and it stops after three rounds.
## Run: godot --headless --path . res://tests/coach_test.tscn
var failed := 0
func ok(c: bool, m: String) -> void:
	print("COACHTEST %s: %s" % ["ok  " if c else "FAIL", m])
	if not c:
		failed += 1
func _ready() -> void:
	ok(UiText.coach_tip("hider", 0, 0.0, true).begins_with("FIRST ROUND"), "round 1, hiding: the first tip")
	ok(UiText.coach_tip("hider", 0, 50.0, false).contains("loud sonar"), "round 1, 30 s in: the sonar tip")
	ok(UiText.coach_tip("hider", 0, 200.0, false) == "", "round 1, late in the hunt: tips are used up")
	ok(UiText.coach_tip("hider", 1, 0.0, true).contains("FALSE CALL"), "round 2 introduces the false call")
	ok(UiText.coach_tip("hider", 2, 0.0, true).contains("HUSH"), "round 3 introduces hush")
	ok(UiText.coach_tip("hider", 3, 0.0, true) == "", "round 4: no coaching")
	ok(UiText.coach_tip("hunter", 1, 0.0, true).contains("STOMP"), "hunter round 2: stomp")
	ok(UiText.coach_tip("hunter", 2, 0.0, true).contains("PURSUIT DIG"), "hunter round 3: pursuit dig")
	ok(UiText.coach_tip("spectator", 0, 0.0, true) == "", "unknown role: nothing")
	print("COACHTEST DONE failed=%d" % failed)
	get_tree().quit(1 if failed > 0 else 0)
