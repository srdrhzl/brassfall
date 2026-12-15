extends SceneTree
var first_tick:=0
var tick_cost:=0
var tick_count:=0
func sample():
	if first_tick==0:first_tick=Time.get_ticks_usec()
	tick_count+=1
func cpu():
	if first_tick!=0:tick_cost=Time.get_ticks_usec()-first_tick
	first_tick=0
func _initialize():
	root.unfocusable=true
	root.borderless=true
	root.size=Vector2i(2560,1440)
	root.gui_disable_input=true
	physics_frame.connect(sample)
	process_frame.connect(cpu)
	run_test.call_deferred()

func run_test():
	var main=load("res://game/main.gd").new()
	root.add_child(main)
	var arena:=OS.get_environment("MAP")
	main.map_id=arena
	main.settings.quality=2
	main.settings.tactics=false
	main.settings.nemesis=false
	main.settings.echo=false
	main.start_wave=24
	main._show_backdrop(arena)
	OS.low_processor_usage_mode=false
	Engine.max_fps=240
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for i in 12:await RenderingServer.frame_post_draw
	await main._launch()
	var r=main.run
	if main.game_paused:main._resume()
	print("START ",ProjectSettings.get_setting("application/config/version")," ",arena," ",DisplayServer.window_get_size()," ",RenderingServer.get_video_adapter_name()," ultra ",r.cinema.quality," msaa ",root.msaa_3d)
	var results:={}
	for stage in [24,30]:
		Input.action_release("fire")
		Input.action_release("move_left")
		Input.action_release("move_right")
		if stage==30:
			for e in r.enemies:e.queue_free()
			r.enemies.clear()
			for e in r.creatures.living:e.queue_free()
			r.creatures.living.clear()
			r.wave=30
			r._prepare_wave()
		r.using_pad=false
		r.immunity=300.
		r.wave_delay=0.
		r.wave_clock=0.
		r.random.seed=8990+stage
		r.rocket_fx.breath_rng.seed=883
		r.power_ups.auto_spawn=false
		r.player.position=r.Grove.START if r.grove else r.player.position
		r.grove_opening=0.
		var amount:=48 if stage==24 else 72
		for i in amount:
			r._spawn_enemy()
			var e=r.enemies[-1]
			var side:float=1. if (i%2==0) else -1.
			var off:=Vector3(side*(4.+floori(i/12.)*1.42),0.,float((i%12)/2)*1.25-1.6)
			e.position=r.player.position+off
			e.rotation.y=atan2(off.x,off.z)
			e.reset_physics_interpolation()
		for i in (4 if stage==24 else 8):
			if r._spawn_pack():r.packs_spawned+=1
		r.wave_clock=amount*60./r.wave_quota
		r._set_weapon(1)
		r.ammo[r.loadout]=r._capacity(r.loadout)
		r.reload_delay=0.
		r.fire_delay=0.
		for i in 8:await RenderingServer.frame_post_draw
		var then:=Time.get_ticks_usec()
		var start:=then
		var sim:float=r.age
		var t:=0.
		var data:=[]
		var initial:int=r.shots_fired
		var mark:int=r.hits_landed
		var last_dir:=""
		var motion:=InputEventMouseMotion.new()
		while t<7.:
			if t>=1. and not Input.is_action_pressed("fire"):Input.action_press("fire")
			var dir:="move_left" if t<1.4 or (t>4.2 and t<5.6) else "move_right"
			if dir!=last_dir:
				if last_dir!="":Input.action_release(last_dir)
				Input.action_press(dir)
				last_dir=dir
			motion.position=r.camera.unproject_position(r.player.position+Vector3(6.,1.35,sin(t*2.)*1.5))
			motion.global_position=motion.position
			root.push_input(motion,true)
			r.using_pad=false
			tick_count=0
			tick_cost=0
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			t=r.age-sim
			data.append([now-start,now-then,r.shots_fired-initial,r.enemies.size(),tick_cost,tick_count,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),int(t*1000),r.creatures.alive_count(),r.hits_landed-mark,r.wave_kills])
			then=now
			if main.game_paused:main._resume()
			if r.ended or now-start>45000000:break
		print("STAGE ",stage," ",data.size()," frames ",data[0]," last ",data[-1]," cursor ",root.get_mouse_position())
		results[str(stage)]=data
	Input.action_release("fire")
	Input.action_release("move_right")
	Input.action_release("move_left")
	var f:=FileAccess.open(OS.get_environment("REPORT"),FileAccess.WRITE)
	f.store_string(JSON.stringify(results))
	f.close()
	main._remove_run()
	main.queue_free()
	for i in 16:await process_frame
	print("BENCH_DONE")
	quit()
