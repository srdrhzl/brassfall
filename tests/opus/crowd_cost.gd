extends Node
# Splits the per-tick crowd cost into its parts with 72 zombies on screen.
var r
var main

func _ready():
	call_deferred("go")

func go():
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	main = Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	preload("res://tests/opus/focus_guard.gd").attach(main)
	main.mode = "survival"
	main._start()
	r = main.run
	r.wave_quota = 100000
	var n := int(OS.get_cmdline_user_args()[2]) if OS.get_cmdline_user_args().size() > 2 else 72
	while r.enemies.size() < n:
		r._spawn_enemy()
		var e = r.enemies.back()
		var a := randf() * TAU
		e.position = r.player.position + Vector3(cos(a), 0, sin(a)) * randf_range(4.0, 10.0)
	for k in 60: await get_tree().physics_frame
	r.set_physics_process(false)
	var delta := 1.0 / 60.0
	var ticks := 120
	var sums := {"move_enemies": 0.0, "locomote": 0.0, "anim_advance": 0.0, "shape_gait": 0.0, "step_contacts": 0.0, "separate": 0.0, "frame_total": 0.0, "process_total": 0.0}
	for k in ticks:
		var f0 := Time.get_ticks_usec()
		await get_tree().process_frame
		sums["frame_total"] += Time.get_ticks_usec() - f0
		var t := Time.get_ticks_usec()
		r._move_enemies(delta)
		sums["move_enemies"] += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		for e in r.enemies:
			if e.zombie_rig != null: e.zombie_rig.locomote(&"walk", 0.5, delta)
		sums["locomote"] += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		for e in r.enemies:
			if e.zombie_rig != null: e.zombie_rig.animation.advance(delta)
		sums["anim_advance"] += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		for e in r.enemies:
			if e.zombie_rig != null:
				e.zombie_rig._shape_gait(&"walk", 0.5, delta)
				e.zombie_rig.gait_rest.clear()
		sums["shape_gait"] += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		for e in r.enemies:
			if e.zombie_rig != null: e.zombie_rig._step_contacts(true)
		sums["step_contacts"] += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		for e in r.enemies:
			r.CrowdSteering.separate(e, r.player.position - e.position, r.enemy_cells)
		sums["separate"] += Time.get_ticks_usec() - t
		sums["process_total"] += Performance.get_monitor(Performance.TIME_PROCESS) * 1e6
	var line := "MICRO enemies=%d per_tick_ms:" % r.enemies.size()
	for k in sums: line += " %s=%.2f" % [k, sums[k] / 1000.0 / ticks]
	print(line)
	var rig0 = r.enemies[0].zombie_rig
	var ap: AnimationPlayer = rig0.animation
	var info := "ANIM deterministic=%s bones=%d" % [ap.deterministic, rig0.skeleton.get_bone_count()]
	for an in ap.get_animation_list():
		info += " %s:%d" % [an, ap.get_animation(an).get_track_count()]
	print(info)
	for variant in ["base", "nondeterministic", "base_again"]:
		for e in r.enemies:
			if e.zombie_rig != null: e.zombie_rig.animation.deterministic = variant != "nondeterministic"
		var total := 0.0
		for k in ticks:
			await get_tree().process_frame
			var t := Time.get_ticks_usec()
			for e in r.enemies:
				if e.zombie_rig != null: e.zombie_rig.animation.advance(delta)
			total += Time.get_ticks_usec() - t
		print("ANIM_VARIANT %s advance_per_tick_ms=%.2f" % [variant, total / 1000.0 / ticks])
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var sun: DirectionalLight3D = r.find_children("*", "DirectionalLight3D", true, false)[0]
	for variant in [["2 splits 140m", DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, 140.0, true], ["2 splits 60m", DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, 60.0, true], ["orthogonal 60m", DirectionalLight3D.SHADOW_ORTHOGONAL, 60.0, true], ["no shadow", DirectionalLight3D.SHADOW_ORTHOGONAL, 60.0, false], ["2 splits 140m again", DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, 140.0, true]]:
		sun.directional_shadow_mode = variant[1]
		sun.directional_shadow_max_distance = variant[2]
		sun.shadow_enabled = variant[3]
		for k in 10: await get_tree().process_frame
		var gpu := []
		var cpu := []
		var frame := 0.0
		for k in 120:
			var f0 := Time.get_ticks_usec()
			await get_tree().process_frame
			frame += Time.get_ticks_usec() - f0
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
		gpu.sort(); cpu.sort()
		print("SHADOW %-22s gpu_p50=%.2fms render_cpu_p50=%.2fms frame=%.2fms draws=%d" % [variant[0], gpu[60], cpu[60], frame / 1000.0 / 120, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 140.0
	sun.shadow_enabled = true
	# Idle frame cost with the crowd alive and nothing scripted.
	r.set_physics_process(true)
	var idle := 0.0
	for k in 120:
		var f0 := Time.get_ticks_usec()
		await get_tree().process_frame
		idle += Time.get_ticks_usec() - f0
	print("IDLE_FRAME_MS %.2f" % (idle / 1000.0 / 120))
	for e in r.enemies: e.zombie_rig.set_physics_process(false)
	# Hide all zombies to see how much of a frame is drawing them.
	for e in r.enemies: e.visible = false
	var hidden := 0.0
	for k in 120:
		var f0 := Time.get_ticks_usec()
		await get_tree().process_frame
		hidden += Time.get_ticks_usec() - f0
	print("HIDDEN_ZOMBIES_FRAME_MS %.2f" % (hidden / 1000.0 / 120))
	for e in r.enemies: e.visible = true
	var lights: Array = r.find_children("*", "DirectionalLight3D", true, false)
	for l in lights: l.shadow_enabled = false
	var noshadow := 0.0
	for k in 120:
		var f0 := Time.get_ticks_usec()
		await get_tree().process_frame
		noshadow += Time.get_ticks_usec() - f0
	print("NO_SUN_SHADOW_FRAME_MS %.2f lights=%d" % [noshadow / 1000.0 / 120, lights.size()])
	get_tree().quit()
