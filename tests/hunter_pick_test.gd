extends Node
## Random hunter per round: everybody hunts once per cycle in random order, never twice in a row, the same answer within a round,
## a player who leaves is skipped, and the order is not always the same.
var failed := 0
func ok(c: bool, what: String) -> void:
	if not c:
		failed += 1
	print("HUNTPICK %s : %s" % ["ok  " if c else "FAIL", what])

func _ready() -> void:
	NetSession.random_hunter = true
	NetSession.peer_slot = {101: 1, 102: 2, 103: 3, 104: 4}
	var firsts := {}
	var no_repeat := true
	var cycles_ok := true
	var stable := true
	for trial in 30:
		NetSession.leave_to_menu_state_for_test()
		NetSession.peer_slot = {101: 1, 102: 2, 103: 3, 104: 4}
		var seq: Array = []
		for r in range(1, 13):
			NetSession.round_no = r
			var h := NetSession.hunter_slot_for_round()
			if NetSession.hunter_slot_for_round() != h:
				stable = false
			seq.append(h)
		for i in range(1, seq.size()):
			if seq[i] == seq[i - 1]:
				no_repeat = false
		for c in 3:
			var cyc := seq.slice(c * 4, c * 4 + 4)
			cyc.sort()
			if cyc != [1, 2, 3, 4]:
				cycles_ok = false
		firsts[seq[0]] = true
	ok(cycles_ok, "every player hunts exactly once per cycle of four rounds")
	ok(no_repeat, "nobody hunts two rounds in a row")
	ok(stable, "asking twice within a round gives the same hunter")
	ok(firsts.size() >= 3, "round 1 hunters vary (%s)" % str(firsts.keys()))
	# two players
	NetSession.leave_to_menu_state_for_test()
	NetSession.peer_slot = {101: 1, 102: 2}
	var two: Array = []
	for r in range(1, 7):
		NetSession.round_no = r
		two.append(NetSession.hunter_slot_for_round())
	ok(two[0] != two[1] and two[1] != two[2] and two[2] != two[3], "two players alternate (%s)" % str(two))
	# a leaver is skipped
	NetSession.leave_to_menu_state_for_test()
	NetSession.peer_slot = {101: 1, 102: 2, 103: 3}
	NetSession.round_no = 1
	NetSession.hunter_slot_for_round()
	NetSession.peer_slot = {101: 1, 103: 3}
	var skipped := true
	for r in range(2, 8):
		NetSession.round_no = r
		if NetSession.hunter_slot_for_round() == 2:
			skipped = false
	ok(skipped, "a player who left never hunts")
	# fixed order for the old tests
	NetSession.random_hunter = false
	NetSession.peer_slot = {101: 1, 102: 2}
	NetSession.round_no = 1
	var a := NetSession.hunter_slot_for_round()
	NetSession.round_no = 2
	ok(a == 1 and NetSession.hunter_slot_for_round() == 2, "fixed order: host first, then the guest")
	print("HUNTPICK DONE failed=%d" % failed)
	get_tree().quit(failed)
