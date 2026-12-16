class_name LoadoutPanel
extends VBoxContainer
## Choose the two abilities you bring (Witch It style): one row of toggles for the hider, one for the hunter. Turning a third one on
## turns the oldest off, so there are always exactly two. The pick is kept in profile.cfg and the host enforces it.

const INFO := {
	"screech": "Screech: deafens the hunter for a while, but everyone hears you",
	"decoy": "False call: a decoy scuttles off ahead of you, making noise for 9 s",
	"burst": "Burrow: dig much faster for 5 s, very loud",
	"hush": "Hush: stand still and you are nearly silent",
	"stomp": "Stomp: fresh hider tunnels nearby collapse, and whoever clings is shaken off",
	"roar": "Roar: hiders nearby are scared into crying out",
	"listen": "Listen: you hear the ground, but your own senses are dulled",
	"trail": "Trail: old digging nearby glows for a moment",
	"charge": "Pursuit dig: tear through rock for 5 s, loud and rooted",
	"tongue": "Tongue: fire it ahead, stick to the first hider in line and reel them in",
}
var _buttons := {}        # role -> {ability: Button}
var _order := {}          # role -> picks, oldest first

func _init() -> void:
	add_theme_constant_override("separation", 4)

func _ready() -> void:
	for role in ["hider", "hunter"]:
		var head := Label.new()
		head.text = "As a %s, bring 2 of:" % role
		head.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
		add_child(head)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 4)
		add_child(flow)
		_buttons[role] = {}
		_order[role] = (NetSession.my_loadout[role] as Array).duplicate()
		for a in SensoryBus.ROLE_ABILITIES[role]:
			var b := Button.new()
			b.toggle_mode = true
			b.text = String(SensoryBus.ABILITY_LABELS[a])
			b.tooltip_text = String(INFO[a])
			b.button_pressed = a in _order[role]
			b.toggled.connect(_on_toggled.bind(role, String(a)))
			flow.add_child(b)
			_buttons[role][a] = b
		var info := Label.new()
		info.name = "Info_" + role
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_theme_font_size_override("font_size", 13)
		info.add_theme_color_override("font_color", Color(0.62, 0.66, 0.74))
		add_child(info)
	_describe()

func _on_toggled(on: bool, role: String, ability: String) -> void:
	var picks: Array = _order[role]
	if on:
		if not (ability in picks):
			picks.append(ability)
		while picks.size() > SensoryBus.LOADOUT_SIZE:
			picks.pop_front()
	else:
		picks.erase(ability)
	for a in _buttons[role]:
		(_buttons[role][a] as Button).set_pressed_no_signal(a in picks)
	if picks.size() == SensoryBus.LOADOUT_SIZE:
		NetSession.set_my_loadout(role, picks)
	_describe()

func _describe() -> void:
	for role in _order:
		var l: Label = get_node("Info_" + role)
		var lines: Array[String] = []
		for a in _order[role]:
			lines.append(String(INFO[a]))
		l.text = "\n".join(lines) if lines.size() == SensoryBus.LOADOUT_SIZE else "Pick %d." % SensoryBus.LOADOUT_SIZE
