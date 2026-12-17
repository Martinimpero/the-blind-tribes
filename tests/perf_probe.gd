extends Node
## Windowed frame-rate sample of a round (not part of the suite): average and worst FPS and the process time over 12 s.
## Run: SEED=1000 Godot --path . --screen 1 res://tests/perf_probe.tscn
func _ready() -> void:
	NetSession.round_flag = true
	NetSession.terrain_seed = int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 1000
	var world: Node = load("res://scenes/main.tscn").instantiate()
	add_child(world)
	for i in 240:
		await get_tree().process_frame
	var f: Array = []
	var p: Array = []
	var t := 0.0
	while t < 12.0:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
		f.append(Engine.get_frames_per_second())
		p.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	var sum := 0.0
	var worst := 9999.0
	for x in f:
		sum += x
		worst = minf(worst, x)
	var ps := 0.0
	var pmax := 0.0
	for x in p:
		ps += x
		pmax = maxf(pmax, x)
	print("PERF seed=%d avg_fps=%.1f worst_fps=%.1f avg_process_ms=%.2f max_process_ms=%.2f draw_calls=%d" % [NetSession.terrain_seed, sum / f.size(), worst, ps / p.size(), pmax, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
	get_tree().quit()
