extends Node
func _ready():call_deferred("bench")
func bench():
	var main=Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	main._start()
	var r=main.run
	r.set_physics_process(false)
	r.random.seed=9151
	r.wave=15
	r._prepare_wave()
	for k in 96:
		r._spawn_enemy()
		var e=r.enemies.back()
		e.position=r.player.position+Vector3(sin(k*2.4),0,cos(k*2.4))*(6.0+k%20)
	var samples=[]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	var last=Time.get_ticks_usec()
	for tick in 180:
		await RenderingServer.frame_post_draw
		var now=Time.get_ticks_usec()
		var frame_us=now-last
		last=now
		var start=Time.get_ticks_usec()
		r._move_enemies(1.0/60)
		r._cursor_aim_point(Vector2(660,240),1.4,true)
		if tick>=60:samples.append(frame_us)
	samples.sort()
	var f=FileAccess.open(OS.get_executable_path().get_base_dir()+"/"+OS.get_cmdline_user_args()[0]+".txt",FileAccess.WRITE)
	f.store_line(str(samples[60])+" "+str(samples[113]))
	f.close()
	get_tree().quit()
