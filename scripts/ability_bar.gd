class_name AbilityBar
extends Control
## The numbered bar at the bottom right: one card per move with its key, a drawn icon, its name and the cooldown (a dark fill that
## drains, plus the seconds left). Everything is drawn with primitives, no image files.

const CARD := Vector2(78, 84)
const GAP := 8.0
var slots: Array = []        # [{key, name, icon, cd, max}]
var dim := false             # senses overwhelmed or listening: the whole bar greys out
var _prev := {}              # key -> last cooldown seen
var _used := {}              # key -> seconds left of the "you just used it" flash (a ring that opens out of the card)
var _ready_flash := {}       # key -> seconds left of the "ready again" pulse
## What using it means, shown for a moment above the bar: the cost as well as the effect (everything you do is heard).
const CONSEQUENCE := {
	"LOUD SONAR": "Loud sonar: you lit the walls, and everyone nearby heard it",
	"SCREECH": "Screech: the hunter is deafened, but everyone heard you",
	"FALSE CALL": "False call: a decoy scuttles off ahead of you, making noise for 9 s",
	"BURROW": "Burrow: a fast tunnel, and a very loud one",
	"HUSH": "Hush: stay still, you are nearly silent until you move",
	"STOMP": "Stomp: fresh tunnels near you creak and will collapse; everyone heard it",
	"ROAR": "Roar: hiders nearby are scared into moving, and everyone heard it",
	"LISTEN": "Listen: you hear the ground, but your own senses are dulled",
	"TRAIL": "Trail: the paths hiders walked recently glow",
	"TONGUE": "Tongue: it sticks to the first hider ahead and reels them in",
	"PURSUIT DIG": "Pursuit dig: you tear through rock, but you are rooted and very loud",
}
const NOTE_S := 2.6
var _note := ""
var _note_left := 0.0
const USED_S := 0.45
const READY_S := 0.7

func _process(delta: float) -> void:
	var any := false
	for k in _used.keys():
		_used[k] = float(_used[k]) - delta
		any = true
		if float(_used[k]) <= 0.0:
			_used.erase(k)
	for k in _ready_flash.keys():
		_ready_flash[k] = float(_ready_flash[k]) - delta
		any = true
		if float(_ready_flash[k]) <= 0.0:
			_ready_flash.erase(k)
	if _note_left > 0.0:
		_note_left -= delta
		any = true
	if any:
		queue_redraw()

func set_slots(s: Array, p_dim: bool = false) -> void:
	slots = s
	dim = p_dim
	for sl in s:
		var key := String(sl["key"])
		var cd_now: float = float(sl["cd"])
		if _prev.has(key):
			var before: float = float(_prev[key])
			if before <= 0.0 and cd_now > 0.0 and float(sl["max"]) > 1.5:
				_used[key] = USED_S                       # activation: it has just gone on cooldown
				_note = String(CONSEQUENCE.get(String(sl["name"]), ""))
				_note_left = NOTE_S
			elif before > 0.0 and cd_now <= 0.0 and float(sl["max"]) > 1.5:
				_ready_flash[key] = READY_S               # ready again
		_prev[key] = cd_now
	custom_minimum_size = Vector2(maxf(float(s.size()) * (CARD.x + GAP) - GAP, 0.0), CARD.y)
	size = custom_minimum_size
	var vp := get_viewport_rect().size
	position = Vector2(vp.x - size.x - 16.0, vp.y - size.y - 46.0)      # bottom right, whatever the window size
	queue_redraw()

func _draw() -> void:
	var font := ThemeDB.fallback_font
	if _note_left > 0.0 and _note != "":
		var a := clampf(_note_left / 0.6, 0.0, 1.0)
		draw_string(font, Vector2(size.x - 560.0, -10.0), _note, HORIZONTAL_ALIGNMENT_RIGHT, 560.0, 14, Color(UiTheme.TEXT.r, UiTheme.TEXT.g, UiTheme.TEXT.b, a))
	for i in slots.size():
		var s: Dictionary = slots[i]
		var o := Vector2(float(i) * (CARD.x + GAP), 0.0)
		var cd: float = float(s["cd"])
		var mx: float = maxf(float(s["max"]), 0.001)
		var ready := cd <= 0.0 and not dim
		var edge := UiTheme.ACCENT if ready else UiTheme.EARTH * 0.55
		draw_rect(Rect2(o, CARD), Color(0.06, 0.05, 0.05, 0.82))
		if cd > 0.0:
			var h := CARD.y * clampf(cd / mx, 0.0, 1.0)
			draw_rect(Rect2(o + Vector2(0, CARD.y - h), Vector2(CARD.x, h)), Color(0.0, 0.0, 0.0, 0.55))
		draw_rect(Rect2(o, CARD), edge, false, 1.5)
		var key_s := String(s["key"])
		if _ready_flash.has(key_s):
			var k := float(_ready_flash[key_s]) / READY_S
			draw_rect(Rect2(o, CARD), Color(UiTheme.ACCENT.r, UiTheme.ACCENT.g, UiTheme.ACCENT.b, 0.35 * k))
			draw_rect(Rect2(o - Vector2.ONE * 2.0, CARD + Vector2.ONE * 4.0), Color(UiTheme.ACCENT.r, UiTheme.ACCENT.g, UiTheme.ACCENT.b, k), false, 3.0)
		if _used.has(key_s):
			var u := 1.0 - float(_used[key_s]) / USED_S
			var grow := 4.0 + 18.0 * u
			draw_rect(Rect2(o - Vector2.ONE * grow, CARD + Vector2.ONE * grow * 2.0), Color(1, 1, 1, 0.8 * (1.0 - u)), false, 2.0)
		draw_string(font, o + Vector2(6, 15), str(s["key"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiTheme.ACCENT)
		_icon(String(s["icon"]), o + Vector2(CARD.x * 0.5, 38), 17.0, edge if ready else Color(0.55, 0.5, 0.45))
		draw_string(font, o + Vector2(0, 72), String(s["name"]), HORIZONTAL_ALIGNMENT_CENTER, CARD.x, 11, UiTheme.TEXT if ready else Color(0.6, 0.6, 0.62))
		if cd > 0.0:
			draw_string(font, o + Vector2(0, 52), "%d" % int(ceil(cd)), HORIZONTAL_ALIGNMENT_CENTER, CARD.x, 20, Color(1, 1, 1, 0.9))

func _icon(kind: String, c: Vector2, r: float, col: Color) -> void:
	match kind:
		"dig":       # three claw strokes
			for k in 3:
				var x := (k - 1) * r * 0.55
				draw_line(c + Vector2(x - 3, -r), c + Vector2(x + 3, r), col, 2.5)
		"hush":      # a closed ring with a crossed-out arc: silence
			draw_arc(c, r * 0.8, 0.0, TAU, 20, col, 2.0)
			draw_line(c + Vector2(-r * 0.6, -r * 0.6), c + Vector2(r * 0.6, r * 0.6), col, 2.5)
		"charge":    # wide claws with motion lines behind: breaking through
			for k in 3:
				var x := (k - 1) * r * 0.7
				draw_line(c + Vector2(x + 2, -r * 0.8), c + Vector2(x + 8, r), col, 3.0)
			draw_line(c + Vector2(-r, -r * 0.2), c + Vector2(-r * 0.45, -r * 0.2), col, 1.5)
			draw_line(c + Vector2(-r, r * 0.3), c + Vector2(-r * 0.45, r * 0.3), col, 1.5)
		"loud":      # big sound arcs
			draw_circle(c + Vector2(-r * 0.8, 0), 3.0, col)
			for k in 4:
				draw_arc(c + Vector2(-r * 0.8, 0), r * (0.5 + 0.45 * k), -1.0, 1.0, 12, col, 2.5)
		"quiet":     # one small arc
			draw_circle(c + Vector2(-r * 0.4, 0), 3.0, col)
			draw_arc(c + Vector2(-r * 0.4, 0), r * 0.6, -0.9, 0.9, 10, col, 1.5)
		"strike":    # a slash
			draw_line(c + Vector2(-r, -r), c + Vector2(r, r), col, 3.0)
			draw_line(c + Vector2(-r * 0.2, -r), c + Vector2(r, r * 0.55), col, 2.0)
		"screech":   # sound arcs
			for k in 3:
				draw_arc(c + Vector2(-r * 0.6, 0), r * (0.5 + 0.45 * k), -0.9, 0.9, 12, col, 2.0)
			draw_circle(c + Vector2(-r * 0.6, 0), 3.0, col)
		"decoy":     # a call arc with a dotted trail ahead
			draw_arc(c + Vector2(-r * 0.7, 0), r * 0.6, -0.9, 0.9, 10, col, 2.0)
			for k in 3:
				draw_circle(c + Vector2(r * (0.0 + 0.45 * k), 0), 2.0, col)
		"burst":     # an arrow down into the ground
			draw_line(c + Vector2(0, -r), c + Vector2(0, r * 0.6), col, 3.0)
			draw_line(c + Vector2(-r * 0.5, r * 0.1), c + Vector2(0, r * 0.7), col, 3.0)
			draw_line(c + Vector2(r * 0.5, r * 0.1), c + Vector2(0, r * 0.7), col, 3.0)
			draw_line(c + Vector2(-r, r), c + Vector2(r, r), col, 2.0)
		"stomp":     # an impact with cracks
			draw_circle(c, 4.0, col)
			for k in 6:
				var a := TAU * float(k) / 6.0 + 0.3
				draw_line(c + Vector2(cos(a), sin(a)) * 7.0, c + Vector2(cos(a), sin(a)) * r, col, 2.0)
		"roar":      # a widening cone
			draw_line(c + Vector2(-r, 0), c + Vector2(r, -r * 0.8), col, 2.5)
			draw_line(c + Vector2(-r, 0), c + Vector2(r, r * 0.8), col, 2.5)
			draw_arc(c + Vector2(r * 0.2, 0), r * 0.7, -0.7, 0.7, 8, col, 2.0)
		"listen":    # an ear: concentric arcs
			for k in 3:
				draw_arc(c, r * (0.35 + 0.3 * k), -1.2, 2.0, 14, col, 2.0)
		"tongue":    # a tongue lashing out to a hook
			draw_line(c + Vector2(-r, r * 0.4), c + Vector2(r * 0.4, -r * 0.2), col, 3.0)
			draw_arc(c + Vector2(r * 0.55, -r * 0.1), r * 0.35, -2.2, 1.6, 10, col, 3.0)
		"trail":     # footprints along a bending path
			var pts := [Vector2(-r, r * 0.7), Vector2(-r * 0.3, r * 0.2), Vector2(r * 0.3, -r * 0.1), Vector2(r, -r * 0.7)]
			for p in pts:
				draw_circle(c + p, 3.2, col)
