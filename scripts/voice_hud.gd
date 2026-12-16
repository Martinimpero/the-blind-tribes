class_name VoiceHud
extends Control
## While you are speaking (open mic; or holding V in push-to-talk): a small mouth with sound arcs that grow with how loudly you speak (amber for a hider, red for the
## hunter's growl), so you know you are transmitting without reading anything. A crossed-out mouth when no microphone could be opened.
var _t := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

func _draw() -> void:
	var talking := VoiceChat.speaking
	var ptt := AudioPrefs.get_flag("voice_ptt", false)
	var key := Input.is_physical_key_pressed(VoiceChat.PTT_KEY)
	var broken := VoiceChat.mic_failed and (key or not ptt) and VoiceChat.why_not() == ""
	if VoiceChat.notice != "" and VoiceChat.transmitting:
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(30.0, size.y - 80.0), VoiceChat.notice, HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.6, 16, Color(1.0, 0.55, 0.4))
	if ptt and key and not talking and not broken and VoiceChat.why_not() != "" and VoiceChat.why_not() != "Under water":
		draw_string(ThemeDB.fallback_font, Vector2(30.0, size.y - 100.0), VoiceChat.why_not(), HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.6, 16, Color(0.8, 0.82, 0.9))
	if not talking and not broken:
		return
	var me = SensoryBus.entities.get(NetSession.my_slot())
	var hunter: bool = me != null and is_instance_valid(me) and me.is_hunter()
	var col := Color(0.9, 0.25, 0.2) if hunter else Color(1.0, 0.75, 0.3)
	var c := Vector2(70.0, size.y - 120.0)
	if broken:
		col = Color(0.6, 0.62, 0.7)
	draw_circle(c, 7.0, Color(col.r, col.g, col.b, 0.9))
	if broken:
		draw_line(c + Vector2(-16, -16), c + Vector2(16, 16), Color(1, 0.3, 0.3, 0.9), 3.0)
		return
	var lv := clampf(VoiceChat.level * 5.0, 0.05, 1.0)
	for i in 3:
		var a := lv * (1.0 - i * 0.28)
		draw_arc(c + Vector2(6, 0), 16.0 + i * 11.0, -0.7, 0.7, 12, Color(col.r, col.g, col.b, clampf(a, 0.0, 1.0)), 3.0)
