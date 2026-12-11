extends Node
# Frame-time benchmark of the real survival loop.
# Phases: start + firing (0-12 s), crowd of N zombies with shotgun (12-26 s), crowd with AK (26-36 s).
# Afterwards, a per-subsystem breakdown of run._physics_process with the crowd alive.
var out := ""
var r
var main
var frames: Array = []
var started := 0
var last := 0
var phase := "start"
var crowd := 60
var firing := true
var done := false
var vp_rid: RID

func _ready():
	process_priority = 1000
	call_deferred("go")

func go():
	var args := OS.get_cmdline_user_args()
	out = args[0]
	if args.size() > 2: crowd = int(args[2])
	DirAccess.make_dir_recursive_absolute(out)
	if not (args.size() > 3 and args[3] == "vsync"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	vp_rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	main = Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	preload("res://tests/opus/focus_guard.gd").attach(main)
	main.mode = "survival"
	var t0 := Time.get_ticks_usec()
	main._start()
	r = main.run
	print("RUN_READY_MS %.1f" % ((Time.get_ticks_usec() - t0) / 1000.0))
	print("PHYSICS_ENGINE ", ProjectSettings.get_setting("physics/3d/physics_engine"), " ticks ", Engine.physics_ticks_per_second, " vsync ", DisplayServer.window_get_vsync_mode())
	started = Time.get_ticks_usec()
	last = started

func nearest_enemy():
	var best = null
	var d := INF
	for e in r.enemies:
		var k: float = e.position.distance_squared_to(r.player.position)
		if k < d:
			d = k
			best = e
	return best

func _process(_delta):
	if r == null or done or not is_instance_valid(r): return
	var now := Time.get_ticks_usec()
	var t := (now - started) / 1e6
	var dt := (now - last) / 1000.0
	last = now
	r.immunity = 999.0
	r.player.hp = 100
	var target = nearest_enemy()
	if target != null:
		var p: Vector2 = r.camera.unproject_position(target.position + Vector3.UP * 1.1)
		get_viewport().warp_mouse(p)
	if t > 0.5 and firing and target != null:
		Input.action_press("fire")
	else:
		Input.action_release("fire")
	frames.append({
		"t": t, "ms": dt, "phase": phase,
		"proc": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"phys": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"gpu": RenderingServer.viewport_get_measured_render_time_gpu(vp_rid),
		"rcpu": RenderingServer.viewport_get_measured_render_time_cpu(vp_rid) + RenderingServer.get_frame_setup_time_cpu(),
		"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"objs": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"enemies": r.enemies.size(),
		"proj": r.projectiles.size(),
	})
	if phase == "start" and t >= 12.0:
		phase = "crowd_shotgun"
		r.wave_quota = 100000
		while r.enemies.size() < crowd:
			r._spawn_enemy()
			var e = r.enemies.back()
			var a := randf() * TAU
			e.position = r.player.position + Vector3(cos(a), 0, sin(a)) * randf_range(9.0, 16.0)
	elif phase == "crowd_shotgun" and t >= 26.0:
		phase = "crowd_ak"
		r._set_weapon(1)
	elif phase == "crowd_ak" and t >= 36.0:
		phase = "idle_crowd"
		firing = false
	elif phase == "idle_crowd" and t >= 40.0:
		done = true
		Input.action_release("fire")
		finish()
	if phase.begins_with("crowd") or phase == "idle_crowd":
		while r.enemies.size() < crowd:
			r._spawn_enemy()
			var e = r.enemies.back()
			var a := randf() * TAU
			e.position = r.player.position + Vector3(cos(a), 0, sin(a)) * randf_range(11.0, 16.0)

func pct(values: Array, p: float) -> float:
	if values.is_empty(): return 0.0
	var v := values.duplicate()
	v.sort()
	return v[clampi(int(p * (v.size() - 1)), 0, v.size() - 1)]

func finish():
	var f := FileAccess.open(out + "/frames.csv", FileAccess.WRITE)
	f.store_line("t,ms,phase,proc,phys,gpu,rcpu,draws,objs,nodes,enemies,proj")
	for x in frames:
		f.store_line("%.4f,%.3f,%s,%.3f,%.3f,%.3f,%.3f,%d,%d,%d,%d,%d" % [x.t, x.ms, x.phase, x.proc, x.phys, x.gpu, x.rcpu, x.draws, x.objs, x.nodes, x.enemies, x.proj])
	f = null
	var windows := [["start_0_3s", 0.0, 3.0], ["start_3_6s", 3.0, 6.0], ["start_6_12s", 6.0, 12.0], ["crowd_shotgun", 13.0, 26.0], ["crowd_ak", 27.0, 36.0], ["idle_crowd", 37.0, 40.0]]
	for w in windows:
		var ms := []
		var proc := []
		var phys := []
		var gpu := []
		var rcpu := []
		var draws := []
		var en := []
		for x in frames:
			if x.t >= w[1] and x.t < w[2] and x.ms > 0.0:
				ms.append(x.ms); proc.append(x.proc); phys.append(x.phys); gpu.append(x.gpu); rcpu.append(x.rcpu); draws.append(x.draws); en.append(x.enemies)
		if ms.is_empty(): continue
		var total := 0.0
		for m in ms: total += m
		var over16 := ms.filter(func(m): return m > 16.7).size()
		var over8 := ms.filter(func(m): return m > 8.33).size()
		print("PHASE %-14s frames=%d avg_fps=%.0f p50=%.1fms p95=%.1fms p99=%.1fms max=%.1fms >8.3ms=%d >16.7ms=%d | proc p50=%.1f p95=%.1f phys p50=%.1f p95=%.1f render_cpu p50=%.1f gpu p50=%.1f p95=%.1f draws=%d enemies=%d" % [w[0], ms.size(), 1000.0 * ms.size() / total, pct(ms, 0.5), pct(ms, 0.95), pct(ms, 0.99), pct(ms, 1.0), over8, over16, pct(proc, 0.5), pct(proc, 0.95), pct(phys, 0.5), pct(phys, 0.95), pct(rcpu, 0.5), pct(gpu, 0.5), pct(gpu, 0.95), int(pct(draws, 0.5)), int(pct(en, 0.5))])
	var spikes := frames.filter(func(x): return x.ms > 25.0)
	spikes.sort_custom(func(a, b): return a.ms > b.ms)
	for x in spikes.slice(0, 12):
		print("SPIKE t=%.2f ms=%.1f phase=%s proc=%.1f phys=%.1f rcpu=%.1f gpu=%.1f proj=%d enemies=%d" % [x.t, x.ms, x.phase, x.proc, x.phys, x.rcpu, x.gpu, x.proj, x.enemies])
	await breakdown()
	get_tree().quit()

func breakdown():
	# Disable the live loop and time each step of run._physics_process by hand.
	r.set_physics_process(false)
	var names := ["_move_player", "combat_glow", "_process_effects", "_process_projectiles", "_process_weapon", "_process_wave", "_move_enemies", "music", "projectile_fx", "_update_hud"]
	var sums := {}
	for n in names: sums[n] = 0.0
	var ticks := 120
	var delta := 1.0 / Engine.physics_ticks_per_second
	Input.action_press("fire")
	for k in ticks:
		await get_tree().physics_frame
		r.immunity = 999.0
		r.age += delta
		var t := Time.get_ticks_usec()
		r._move_player(delta); sums["_move_player"] += Time.get_ticks_usec() - t; t = Time.get_ticks_usec()
		r.combat_glow.advance(delta); sums["combat_glow"] += Time.get_ticks_usec() - t; t = Time.get_ticks_usec()
		r._process_effects(delta); sums["_process_effects"] += Time.get_ticks_usec() - t; t = Time.get_ticks_usec()
		r._process_projectiles(delta); sums["_process_projectiles"] += Time.get_ticks_usec() - t; t = Time.get_ticks_usec()
		r._process_weapon(delta); sums["_process_weapon"] += Time.get_ticks_usec() - t; t = Time.get_ticks_usec()
		r._process_wave(delta); sums["_process_wave"] += Time.get_ticks_usec() - t; t = Time.get_ticks_usec()
		r._move_enemies(delta); sums["_move_enemies"] += Time.get_ticks_usec() - t; t = Time.get_ticks_usec()
		r.music.advance(delta, r.wave, r.player.position, r.enemies); sums["music"] += Time.get_ticks_usec() - t; t = Time.get_ticks_usec()
		r.projectile_fx.advance(delta); sums["projectile_fx"] += Time.get_ticks_usec() - t; t = Time.get_ticks_usec()
		r._update_hud(); sums["_update_hud"] += Time.get_ticks_usec() - t
		while r.enemies.size() < crowd:
			r._spawn_enemy()
			var e = r.enemies.back()
			var a := randf() * TAU
			e.position = r.player.position + Vector3(cos(a), 0, sin(a)) * randf_range(11.0, 16.0)
	Input.action_release("fire")
	var line := "BREAKDOWN enemies=%d per_tick_ms:" % r.enemies.size()
	var total := 0.0
	for n in names:
		line += " %s=%.2f" % [n, sums[n] / 1000.0 / ticks]
		total += sums[n]
	print(line, " | total=%.2f" % (total / 1000.0 / ticks))
