extends Node
# Splits N infected, lets every corpse retire, then measures frames with only the remains left.
var r
var main

func _ready():
	call_deferred("go")

func frames(count: int) -> Array:
	var vp := get_viewport().get_viewport_rid()
	var ms := []
	var gpu := []
	for k in count:
		var t := Time.get_ticks_usec()
		await get_tree().process_frame
		ms.append((Time.get_ticks_usec() - t) / 1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	ms.sort(); gpu.sort()
	return [ms[count / 2], gpu[count / 2]]

func go():
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	main = Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	preload("res://tests/opus/focus_guard.gd").attach(main)
	main.mode = "survival"
	main._start()
	r = main.run
	r.set_physics_process(false)
	r.wave_quota = 100000
	var n := int(OS.get_cmdline_user_args()[2]) if OS.get_cmdline_user_args().size() > 2 else 30
	var before = await frames(180)
	var spawn_ms := 0.0
	for k in n:
		r._spawn_enemy()
		var e = r.enemies.back()
		e.position = r.player.position + Vector3(-6.0 + (k % 6) * 2.2, 0, -5.0 + (k / 6) * 2.2)
		e.zombie_rig.locomote(&"walk", 0.4, 0.2)
		var q = r.Projectile.new()
		q.loadout = r.Loadout.HEAVY_SHOTGUN
		q.salvo = 7000 + k
		q.pellet_count = 8
		q.direction = Vector3.RIGHT
		q.shot_position = e.position - Vector3.RIGHT * 3.0
		var torso = e.zombie_rig.torso_segment()
		var belly = torso[0].lerp(torso[1], 0.26)
		var t := Time.get_ticks_usec()
		r._projectile_impact(q, e, belly - Vector3.RIGHT * 0.15, r.HitRegion.TORSO, belly + Vector3.RIGHT * 0.18)
		spawn_ms += (Time.get_ticks_usec() - t) / 1000.0
		await get_tree().physics_frame
	# Let the bodies land, settle and archive.
	var retire_worst := 0.0
	for k in 60 * 7:
		var t := Time.get_ticks_usec()
		await get_tree().physics_frame
		r.projectile_fx.advance(1.0 / 60.0)
		retire_worst = maxf(retire_worst, (Time.get_ticks_usec() - t) / 1000.0)
	for c in r.corpses.duplicate():
		if is_instance_valid(c): c.retire()
	for k in 30: await get_tree().physics_frame
	var after = await frames(180)
	print("RETAINED n=%d split_avg_ms=%.1f worst_tick_while_settling=%.1fms corpses_left=%d remains_nodes=%d | frame_ms before=%.2f after=%.2f | gpu before=%.2f after=%.2f" % [n, spawn_ms / n, retire_worst, r.corpses.size(), r.remains.get_child_count(), before[0], after[0], before[1], after[1]])
	get_tree().quit()
