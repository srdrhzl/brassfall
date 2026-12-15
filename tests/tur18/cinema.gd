extends Node
var checks := 0
var fails := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_test")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: fails += 1
	print(("PASS " if ok else "FAIL ") + label)


func _test() -> void:
	var main = preload("res://game/main.gd").new()
	check(main.settings.quality == 2, "new profile defaults to Ultra")
	var saved := ConfigFile.new()
	saved.set_value("settings", "quality", 1)
	check(main._profile_quality(saved) == 2, "old Balanced default upgraded")
	saved.set_value("settings", "quality", 0)
	check(main._profile_quality(saved) == 0, "existing Performance preserved")
	saved.set_value("settings", "quality_version", 1)
	saved.set_value("settings", "quality", 1)
	check(main._profile_quality(saved) == 1, "explicit Balanced choice retained")
	add_child(main)
	preload("res://tests/opus/focus_guard.gd").attach(main)
	main._settings()
	var controls = main.page.find_children("*","CheckButton",true,false)
	check(controls.size() >= 9 and not controls.any(func(c): return "Yağmurlu Banliyö" in c.text), "current controls exposed")
	var original_msaa := get_viewport().msaa_3d
	main.mode = "survival"
	main.map_id = "grove"
	main.settings.quality = 2
	main.settings.tactics = true
	main.settings.echo = true
	main.settings.nemesis = true
	main._start()
	var r = main.run
	r.set_physics_process(false)
	var c = r.cinema
	check(r.get_node("Film").layer < r.hit_vignette.get_canvas_layer_node().layer, "grade below HUD")
	check(get_viewport().msaa_3d == Viewport.MSAA_4X, "Ultra AA")
	check(is_equal_approx(get_viewport().mesh_lod_threshold, 0.55), "Ultra fine detail")
	var veil = r.camera.get_node("UltraLight")
	check(veil.mesh.material.get_shader_parameter("woodland") == true, "canopy scattering")
	check(veil.mesh.material.render_priority < 0 and veil.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "shading before particles")
	check(c.grade.get_shader_parameter("clarity") == true, "Grove detail pass")
	check(r.crowd_tactics and r.echo_trail.enabled and r.nemesis_enabled, "optional rules")
	r.wave = 3
	r._prepare_wave()
	r.wave_delay = 0.0
	r.wave_clock = r.Survival.SPAWN_SECONDS
	r.wave_spawned = r.wave_quota
	var at: Vector3 = r.player.position + Vector3.RIGHT * 4
	if not r.pack_kinds.is_empty():
		check(not c.try_closeup(r, at), "pack still pending")
	r.packs_spawned = r.Survival.animal_packs(r.wave)
	check(not c.try_closeup(r, at + Vector3.RIGHT * 20), "no offscreen closeup")
	r._creature_killed(&"wolf", at, 1.0)
	check(c.time > 0 and is_equal_approx(Engine.time_scale, 0.4), "last animal")
	c.advance(r, 0.21)
	r._follow_camera(0.1)
	check(c.weight > 0.9 and r.camera.size < 16.0, "view moves in")
	r._process_wave(1.0/60.0)
	r.player.hp = 5
	r._damage_player(6, false)
	check(not r.ended and r.wave == 3 and r.player.hp == 5, "transition protected")
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	r._input(key)
	check(c.time == 0.0 and Engine.time_scale == 1.0, "skip")
	check(not c.try_closeup(r, at), "one shot per wave")
	r._process_wave(1.0/60.0)
	check(r.wave == 4 and r.player.hp == 23, "one clear and heal")
	r.wave = 6
	r._prepare_wave()
	r.wave_clock = r.Survival.SPAWN_SECONDS
	r.wave_spawned = r.wave_quota - 1
	r.packs_spawned = r.Survival.animal_packs(r.wave)
	r._spawn_enemy()
	r.enemies[0].position = at
	r._kill(r.enemies[0], Vector3.BACK)
	check(c.time > 0.0, "last infected")
	c.advance(r, 0.7)
	check(c.time == 0.0 and Engine.time_scale == 1.0 and c.weight == 0, "natural exit")
	r.wave = 30
	check(not c.try_closeup(r, at), "second pulse has priority")
	main._remove_run()
	check(get_viewport().msaa_3d == original_msaa, "viewport restored")
	await get_tree().process_frame
	main.settings.quality = 1
	main._start()
	check(not main.run.camera.has_node("UltraLight") and main.run.cinema.grade != null, "Balanced keeps standard film")
	main._remove_run()
	await get_tree().process_frame
	main.settings.quality = 0
	main.settings.camera = false
	main._start()
	r = main.run
	var light := r.get_node("LostGuardian").find_children("*", "DirectionalLight3D", true, false)[0] as DirectionalLight3D
	check(not r.camera.has_node("UltraLight"), "no depth pass in Performance")
	check(not light.shadow_enabled and r.cinema.grade == null and r.field_events.rig == null, "performance preset")
	check(r.cinema.feet.visible_instance_count > 0 and not r.cinema.enabled, "contact shadows remain")
	r.set_physics_process(false)
	await preload("res://tests/tur18/teardown.gd").silence(main)
	main._remove_run()
	main.queue_free()
	await get_tree().create_timer(0.4, true, false, true).timeout
	print("CINEMA_DONE checks=%d fails=%d" % [checks,fails])
	get_tree().quit(1 if fails > 0 else 0)
