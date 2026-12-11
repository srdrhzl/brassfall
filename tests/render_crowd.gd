extends Node
func _ready():call_deferred("bench")
func bench():
	var main=Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	main.map_id = "classic"  # regression checks run on the bounded arena
	main._start()
	var r=main.run
	r.set_physics_process(false)
	r.random.seed=9151
	r.wave=30
	r._prepare_wave()
	var spawn_start := Time.get_ticks_usec()
	for k in r.LIVE_LIMIT:
		r._spawn_enemy()
		var e=r.enemies.back()
		e.position=r.player.position+Vector3(sin(k*2.4),0,cos(k*2.4))*(6.0+k%20)
	print("Spawn batch ms: ", (Time.get_ticks_usec()-spawn_start)/1000.0)
	var cpu_samples=[]
	var samples=[]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	var last=Time.get_ticks_usec()
	for tick in 180:
		await RenderingServer.frame_post_draw
		var now=Time.get_ticks_usec()
		var frame_us=now-last
		last=now
		var cpu_start := Time.get_ticks_usec()
		r.casings.eject(Transform3D(Basis.IDENTITY,r.player.position+Vector3.UP),true,Vector3.ZERO)
		r._move_enemies(1.0/60)
		r._cursor_aim_point(Vector2(660,240),1.4,true)
		if tick>=60:
			samples.append(frame_us)
			cpu_samples.append(Time.get_ticks_usec()-cpu_start)
	samples.sort()
	cpu_samples.sort()
	print("CPU sample median us: ",cpu_samples[60],"; static memory MiB: ",Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0,"; texture memory MiB: ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)/1048576.0,"; draws: ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	print("Wave %d, %d live, median %.1f ms, p95 %.1f ms" % [r.wave,r.enemies.size(),samples[60]/1000.0,samples[113]/1000.0])
	get_tree().quit()
