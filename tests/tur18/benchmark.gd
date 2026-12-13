extends SceneTree
# Fixed camera test for the real renderer. No mouse warps or writes to game saves.
var main
var r
var args
var target
var tag
var flags := ""
func _initialize():
	args = OS.get_cmdline_user_args()
	if args.size() < 3:
		push_error("Expected output directory, run label, comma-separated maps and optional perf or perf_low.")
		quit(2)
		return
	target = args[0]
	tag = args[1]
	if args.size() > 3: flags = args[3]
	call_deferred("run")

func run():
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for id in args[2].split(","):
		main = load("res://game/main.gd").new()
		root.add_child(main)
		load("res://tests/opus/focus_guard.gd").attach(main)
		main.map_id = id
		main.mode = "survival"
		if main.settings.has("quality"):
			main.settings.quality = 0 if "low" in flags else (2 if "ultra" in flags else 1)
		main._start()
		r = main.run
		r.wave = 30 if "perf" in flags else 4
		r._prepare_wave()
		r.wave_delay = 999.0
		r.power_ups.auto_spawn = false
		r.random.seed = 74637
		seed(87465)
		var rand = RandomNumberGenerator.new()
		rand.seed = 171
		var count := 70 if "perf" in flags else 14
		r.using_pad = false
		for i in count:
			r._spawn_enemy()
			var e = r.enemies[-1]
			var ang = rand.randf() * TAU
			var pos: Vector3 = r.player.position + Vector3(cos(ang),0,sin(ang)) * rand.randf_range(4.0 if count<20 else 7.0, 12.0 if count<20 else 16.0)
			e.position = pos
			e.reset_physics_interpolation()
			e.pace = 0.04 if count>20 else 0.18
			e.sprinter = false
		r.immunity = 0.0
		Engine.max_fps = 0
		for i in (80 if "perf" in flags else 105): await process_frame
		if "perf" in flags:
			var elapsed: Array[float] = []
			var draws := 0
			var sim := Engine.get_physics_frames()
			var t0 := Time.get_ticks_usec()
			var prev := t0
			for i in 600:
				await process_frame
				var now := Time.get_ticks_usec()
				elapsed.append((now-prev)/1000.0)
				prev = now
				draws += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			elapsed.sort()
			print("MEASURE ",tag," ",id," fps %.1f mean %.2f p95 %.2f p99 %.2f max %.2f draws %d ticks %d live %d"%[600000000.0/(prev-t0),(prev-t0)/600000.0,elapsed[569],elapsed[593],elapsed[-1],draws/600,Engine.get_physics_frames()-sim,r.enemies.size()])
		else:
			for layer in r.get_children():
				if layer is CanvasLayer and layer.layer >= 2: layer.hide()
			r.set_physics_process(false)
			r.camera.size = 12.5
			r.camera.global_position = r.player.position + r.camera_offset*0.77
			if r.world != null:
				r.world.lightning_clock = 60.0
				r.world.flash = 0.0
			for i in 7: await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			print("SHOT ",id," ",image.get_size(), " err ",image.save_png(target+"/"+tag+"_"+id+".png"))
		main.queue_free()
		for i in 3: await process_frame
	print("RENDER_DONE")
	quit()
