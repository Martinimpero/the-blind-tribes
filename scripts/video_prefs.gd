class_name VideoPrefs
extends RefCounted
## Video and interface settings, kept in user://video.cfg: window mode, vsync, interface scale.

static var path := "user://video.cfg"
const SCALES := [0.8, 0.9, 1.0, 1.15, 1.3, 1.5]

static func load_cfg() -> Dictionary:
	var d := {"fullscreen": false, "vsync": true, "ui_scale": 1.0}
	var cf := ConfigFile.new()
	if cf.load(path) == OK:
		d["fullscreen"] = bool(cf.get_value("video", "fullscreen", false))
		d["vsync"] = bool(cf.get_value("video", "vsync", true))
		d["ui_scale"] = clampf(float(cf.get_value("video", "ui_scale", 1.0)), 0.6, 2.0)
	return d

static func save_cfg(d: Dictionary) -> void:
	var cf := ConfigFile.new()
	for k in d:
		cf.set_value("video", k, d[k])
	cf.save(path)

## Apply to the running window. Headless runs have no window, so the window calls are skipped there.
static func apply(d: Dictionary, root: Window = null) -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if d["fullscreen"] else DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if d["vsync"] else DisplayServer.VSYNC_DISABLED)
	if root != null:
		root.content_scale_factor = float(d["ui_scale"])
