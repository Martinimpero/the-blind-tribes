extends Node
## Join-address parsing used by the menu: plain address, with port, with scheme, with stray spaces, empty, bad port.
func _ready() -> void:
	var failed := 0
	var cases := [
		["192.168.1.20", ["192.168.1.20", 24680]],
		["  192.168.1.20  ", ["192.168.1.20", 24680]],
		["192.168.1.20:25000", ["192.168.1.20", 25000]],
		["udp://100.64.1.2:24680", ["100.64.1.2", 24680]],
		["my.host.name", ["my.host.name", 24680]],
		["", ["", 24680]],
		["10.0.0.5:80", ["10.0.0.5", 24680]],
		["10.0.0.5:abc", ["10.0.0.5", 24680]],
	]
	for c in cases:
		var got: Array = NetSession.parse_address(c[0])
		var ok: bool = got[0] == c[1][0] and got[1] == c[1][1]
		print("ADDRTEST %s : '%s' -> %s" % ["ok  " if ok else "FAIL", c[0], got])
		if not ok:
			failed += 1
	print("ADDRTEST DONE failed=%d" % failed)
	get_tree().quit(failed)
