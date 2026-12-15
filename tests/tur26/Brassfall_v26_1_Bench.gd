extends SceneTree
var first_tick:=0
var tick_cost:=0
var tick_count:=0
func sample():
	if first_tick==0: first_tick=Time.get_ticks_usec()
	tick_count+=1
func cpu():
	if first_tick!=0: tick_cost=Time.get_ticks_usec()-first_tick
	first_tick=0
func _initialize():
	root.unfocusable=true
	root.gui_disable_input=true
	physics_frame.connect(sample)
	process_frame.connect(cpu)
	run_test.call_deferred()
func run_test():
	var main=load("res://game/main.gd").new()
	root.add_child(main)
	var arena:=OS.get_environment("MAP")
	main.map_id=arena
	main._show_backdrop(arena)
	OS.low_processor_usage_mode=false
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for i in 22: await RenderingServer.frame_post_draw
	var click:=Time.get_ticks_usec()
	await main._launch()
	var r=main.run
	if main.game_paused:main._resume()
	r.random.seed=867245
	r.using_pad=true
	r.rocket_fx.breath_rng.seed=2434
	var loaded:=Time.get_ticks_usec()
	print("START ",r.map_id," ",ProjectSettings.get_setting("application/config/version")," ",(loaded-click)/1000,"ms ",DisplayServer.window_get_size()," ",RenderingServer.get_video_adapter_name()," ultra ",r.cinema.quality," msaa ",root.msaa_3d)
	var results:=[]
	var before:=loaded
	Input.action_press("aim_right")
	for stage in ["start","crowd"]:
		if stage=="crowd":
			Input.action_release("fire")
			r.wave_delay=99.
			for e in r.enemies: e.queue_free()
			r.enemies.clear()
			if r.frost: Input.action_press("aim_down",.58)
			r.power_ups.auto_spawn=false
			r.immunity=90.
			r.shots_fired=0
			r.hits_landed=0
			r._set_weapon(1)
			r.ammo[r.loadout]=r._capacity(r.loadout)
			r.reload_delay=0.
			r.fire_delay=0.
			r.power_ups.timers[r.PowerUps.Kind.DRAGON]=15.
			r.power_ups.auto_spawn=false
			for i in 48:
				var actor=r._create_fighter(false,false,i%3)
				var x:float=(1. if i%2==0 else -1.)*(5.5+(i/8)*1.52)
				actor.position=r.player.position+Vector3(x,0.,(float((i%8)/2)-1.0)*(1.05 if r.frost else 1.9))
				actor.hp=5000
				actor.giant=true
				actor.rotation.y=sign(x)*PI*.5
				actor.pose_phase=i
				r.enemies.append(actor)
			for i in 5:await RenderingServer.frame_post_draw
			before=Time.get_ticks_usec()
		var start:=before
		var sim:float=r.age
		var activated:=false
		var change:=false
		var data:=[]
		var firstshots:int=r.shots_fired
		var last:int=firstshots
		var duration:=10.0 if stage=="start" else 5.0
		var t:=0.
		while t<duration:
			if not activated and t>=(.55 if stage=="start" else .08):
				Input.action_press("fire")
				activated=true
			if stage=="start" and t>=6.85 and not change:
				change=true
				Input.action_release("fire")
				r._set_weapon(1)
				Input.action_press("fire")
			tick_count=0
			tick_cost=0
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			t=r.age-sim
			data.append([now-start,now-before,r.shots_fired-firstshots,r.enemies.size(),tick_cost,tick_count,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),int(r.age*1000.),r.projectiles.size(),r.hits_landed])
			before=now
			if main.game_paused:
				main._resume()
			if Input.get_action_strength("aim_right")==0.:
				Input.action_press("aim_right")
				if stage=="crowd" and r.frost:Input.action_press("aim_down",.58)
			if activated and not Input.is_action_pressed("fire"): Input.action_press("fire")
			r.using_pad=true
			if r.ended or now-start>80000000:break
		print("STAGE ",stage," ",data.size()," frames ",r.shots_fired-firstshots," shots ",r.enemies.size()," live ",r.hits_landed," hits ",r.age)
		results.append(data)
	Input.action_release("fire")
	Input.action_release("aim_right")
	var f:=FileAccess.open(OS.get_environment("REPORT"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"start":results[0],"crowd":results[1],"load":loaded-click,"map":arena,"version":ProjectSettings.get_setting("application/config/version")}))
	f.close()
	main._remove_run()
	main.queue_free()
	for i in 20:await process_frame
	print("BENCH_DONE")
	quit()
