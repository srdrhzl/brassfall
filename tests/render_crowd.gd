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
	r.wave=30
	r._prepare_wave()
	for k in r.LIVE_LIMIT:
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
		r.casings.eject(Transform3D(Basis.IDENTITY,r.player.position+Vector3.UP),true,Vector3.ZERO)
		r._move_enemies(1.0/60)
		r._cursor_aim_point(Vector2(660,240),1.4,true)
		if tick>=60:samples.append(frame_us)
	samples.sort()
	print("Wave %d, %d live, median %.1f ms, p95 %.1f ms" % [r.wave,r.enemies.size(),samples[60]/1000.0,samples[113]/1000.0])
	get_tree().quit()
