extends Node
# Times the first occurrence of each event against its second occurrence,
# including the frame drawn right after it (shader compilation shows up there).
var r
var main

func _ready():
	call_deferred("go")

func frame_ms() -> float:
	var t := Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	return (Time.get_ticks_usec() - t) / 1000.0

func measure(label: String, action: Callable) -> void:
	for k in 3: await get_tree().process_frame
	var t := Time.get_ticks_usec()
	await action.call()
	var cpu := (Time.get_ticks_usec() - t) / 1000.0
	var f1: float = await frame_ms()
	var f2: float = await frame_ms()
	print("FIRST %-28s call=%.1fms next_frame=%.1fms frame2=%.1fms" % [label, cpu, f1, f2])

func spawn_near(style_wave: int):
	r.wave = style_wave
	r._spawn_enemy()
	var e = r.enemies.back()
	e.position = r.player.position + Vector3(3.0, 0, -1.0)
	return e

func shoot_at(e, loadout: int, salvo: int):
	var q = r.Projectile.new()
	q.loadout = loadout
	q.salvo = salvo
	q.pellet_count = 8 if loadout == r.Loadout.HEAVY_SHOTGUN else 1
	q.direction = Vector3.RIGHT
	q.shot_position = e.position - Vector3.RIGHT * 20.0
	var torso = e.zombie_rig.torso_segment()
	var chest = torso[0].lerp(torso[1], 0.7)
	r._projectile_impact(q, e, chest, r.HitRegion.TORSO, chest + Vector3.RIGHT * 0.3)

func go():
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	main = Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	preload("res://tests/opus/focus_guard.gd").attach(main)
	main.mode = "survival"
	var t := Time.get_ticks_usec()
	main._start()
	r = main.run
	print("FIRST run_ready                  call=%.1fms" % ((Time.get_ticks_usec() - t) / 1000.0))
	var f0: float = await frame_ms()
	var f1: float = await frame_ms()
	print("FIRST first_frames               %.1fms %.1fms" % [f0, f1])
	r.wave_quota = 100000
	r.set_physics_process(false)
	r.player.position = Vector3(-1.2, 0, 4.2)
	for style in 3:
		await measure("spawn style %d (1st)" % style, func(): spawn_near(style + 3 - (r.wave_spawned % 3)))
		await measure("spawn style %d (2nd)" % style, func(): spawn_near(style + 3 - (r.wave_spawned % 3)))
	await measure("fire shotgun (1st)", func(): r.fire_delay = 0; r.reload_delay = 0; r._fire())
	for k in 30: await get_tree().process_frame
	await measure("fire shotgun (2nd)", func(): r.fire_delay = 0; r._fire())
	for k in 30: await get_tree().process_frame
	r._set_weapon(1)
	await measure("fire AK (1st)", func(): r.fire_delay = 0; r.reload_delay = 0; r._fire())
	await measure("fire AK (2nd)", func(): r.fire_delay = 0; r._fire())
	r._set_weapon(0)
	var a = spawn_near(3)
	var b = spawn_near(3)
	await measure("shot kill far (1st)", func(): shoot_at(a, r.Loadout.AR, 91))
	await measure("shot kill far (2nd)", func(): shoot_at(b, r.Loadout.AR, 92))
	var c = spawn_near(4)
	var d = spawn_near(4)
	await measure("shotgun split (1st)", func():
		var q = r.Projectile.new(); q.loadout = r.Loadout.HEAVY_SHOTGUN; q.salvo = 93; q.pellet_count = 8; q.direction = Vector3.RIGHT; q.shot_position = c.position - Vector3.RIGHT * 3.0
		var torso = c.zombie_rig.torso_segment(); var belly = torso[0].lerp(torso[1], 0.26)
		r._projectile_impact(q, c, belly - Vector3.RIGHT * 0.15, r.HitRegion.TORSO, belly + Vector3.RIGHT * 0.18))
	await measure("shotgun split (2nd)", func():
		var q = r.Projectile.new(); q.loadout = r.Loadout.HEAVY_SHOTGUN; q.salvo = 94; q.pellet_count = 8; q.direction = Vector3.RIGHT; q.shot_position = d.position - Vector3.RIGHT * 3.0
		var torso = d.zombie_rig.torso_segment(); var belly = torso[0].lerp(torso[1], 0.26)
		r._projectile_impact(q, d, belly - Vector3.RIGHT * 0.15, r.HitRegion.TORSO, belly + Vector3.RIGHT * 0.18))
	var WS = preload("res://game/waist_split.gd")
	var z = spawn_near(3)
	var rig = z.zombie_rig
	var data = WS.prepare(rig.outfit.mesh)
	var sk: Skeleton3D = rig.skeleton
	var skin_m: Array[Transform3D] = []
	for i in rig.outfit.skin.get_bind_count():
		skin_m.append(sk.get_bone_global_pose(rig.outfit.skin.get_bind_bone(i))*rig.outfit.skin.get_bind_pose(i))
	var tc := Time.get_ticks_usec()
	var pts = WS._cut_points(skin_m, Vector3.ZERO, data)
	var t1 := Time.get_ticks_usec()
	var m = WS._torn_surface(data, WS._cap_points(pts), true)
	m.free()
	var t2 := Time.get_ticks_usec()
	print("CUT edges=%d verts=%d cut_points=%.1fms torn_surface=%.1fms" % [pts.size(), data.rest.size(), (t1-tc)/1000.0, (t2-t1)/1000.0])
	get_tree().quit()
