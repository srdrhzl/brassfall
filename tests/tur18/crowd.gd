extends Node
## Run at a fixed 60 Hz in a separate profile, with the game's own assets:
## godot --headless --fixed-fps 60 --path . res://tests/tur18/crowd.tscn
## The timings are CPU section times. Keep them out of pass/fail decisions.
const Motion = preload("res://game/mocap_zombie.gd")
const Main = preload("res://game/main.gd")
const COUNT := 70
const DT := 1.0 / 60.0
var failed := 0
var checks := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")

func _check(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failed += 1
	print(("PASS " if ok else "FAIL ") + title)

func _run() -> void:
	var complete = await _sample()
	_check(complete == true, "All checks ran to completion")
	print("CROWD_DONE checks=%d failed=%d" % [checks, failed])
	get_tree().quit(1 if failed else 0)

func _sample() -> bool:
	var menu := Main.new()
	add_child(menu)
	menu.map_id = "harbor"
	menu.mode = "survival"
	menu._start()
	var run = menu.run
	run.set_physics_process(false)
	run.wave = 30
	run._prepare_wave()
	run.wave_delay = 999.0
	run.immunity = 999.0
	run.random.seed = 19119
	seed(19119) # Spawn edges use Array.shuffle(), which has a separate RNG.
	# Exclude randomly seeded map obstacles from movement and the CPU measurements.
	var saved_world = run.world
	run.world = null
	var leapers := 0
	var meshes := 0
	var leaper_contacts := true
	var first_rig: Motion
	for i in COUNT:
		run._spawn_enemy()
		var actor = run.enemies.back()
		var rig: Motion = actor.zombie_rig
		if rig == null:
			return false
		if i == 0:
			first_rig = rig
		if actor.leaper:
			leapers += 1
			var clusters := 0
			for part: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
				if part.mesh == Motion.hand_claws or part.mesh == Motion.back_claws:
					clusters += 1
					leaper_contacts = leaper_contacts and part.get_parent() is BoneAttachment3D and part.mesh.get_surface_count() == 1
			leaper_contacts = leaper_contacts and clusters == 3
		for part: MeshInstance3D in actor.find_children("*", "MeshInstance3D", true, false):
			if part.is_visible_in_tree() and part.layers != 0:
				meshes += 1
		actor.pace = 0.5
		actor.sprinter = false
		actor.leaper = false
		var angle := float(i) * 2.4
		actor.position = run.player.position + Vector3(cos(angle), 0, sin(angle)) * (8.0 + float(i % 13) * 0.35)
	_check(run.enemies.size() == COUNT, "All 70 actors active")
	_check(leapers > 0 and leaper_contacts, "One intact cluster on each hand and the spine")
	var raw := (load(Motion.WALKER_PATH) as PackedScene).instantiate()
	var source := raw.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var clip := first_rig.animation.get_animation(&"walk")
	var shared := run.enemies[COUNT - 1].zombie_rig.animation.get_animation(&"walk") as Animation
	var original := source.get_animation(&"walk")
	_check(clip == shared and clip != original, "One shared derivative, no source mutation")
	_check(clip.get_track_count() < original.get_track_count(), "Unused constant rotations removed")
	var complete := true
	for name in source.get_animation_list():
		var before := source.get_animation(name)
		var after := first_rig.animation.get_animation(name)
		for track in before.get_track_count():
			var path := before.track_get_path(track)
			if after.find_track(path, before.track_get_type(track)) != -1:
				continue
			var bone := String(path.get_subname(0))
			complete = complete and before.track_get_key_count(track) == 1 and not bone.contains("Middle") and not Motion.Wardrobe.BindPose.NAMES.has(bone)
	_check(complete, "All animated, skin and hand contact tracks retained")
	print("CROWD_ACTORS %d meshes=%d leapers=%d tracks=%d/%d" % [COUNT, meshes, leapers, clip.get_track_count(), original.get_track_count()])
	raw.free()
	var timing: Array[int] = []
	var initial := first_rig.hand_positions()
	for i in 180:
		await get_tree().process_frame
		var screen: Vector2 = run.camera.unproject_position(run.player.position + Vector3(10.0 * sin(i * 0.13), 1, 10.0 * cos(i * 0.13)))
		var start := Time.get_ticks_usec()
		run._move_enemies(DT)
		run._cursor_aim_point(screen, 1.2, true)
		if i >= 30:
			timing.append(Time.get_ticks_usec() - start)
	timing.sort()
	print("CROWD_CPU samples=%d p50=%.3f ms p95=%.3f ms max=%.3f ms" % [timing.size(), timing[75] / 1000.0, timing[142] / 1000.0, timing[-1] / 1000.0])
	var final := first_rig.hand_positions()
	_check(final[0].is_finite() and final[1].is_finite() and final != initial, "Wrist positions advance")
	var same := true
	for part: StringName in Motion.SEGMENT_BONES:
		var endpoints := first_rig.limb_segment(part)
		var pair: Array = Motion.SEGMENT_BONES[part]
		same = same and endpoints.size() == 2
		for j in endpoints.size():
			var bone := first_rig.skeleton.find_bone(pair[j])
			var p := first_rig.skeleton.to_global(first_rig.skeleton.get_bone_global_pose(bone).origin)
			same = same and endpoints[j].is_equal_approx(p)
	_check(same, "Current articulated endpoints match the rig")
	var capacity: int = run._separation_buckets.size()
	for actor in run.enemies:
		actor.position = Vector3(20.1, 0, 20.1)
	run._move_enemies(DT)
	_check(run.enemy_cells.size() == 1 and run.enemy_cells.values()[0].size() == COUNT, "A compact crowd has no stale bucket members")
	_check(run._separation_buckets.size() == capacity, "Reuse previously allocated buckets")
	run.world = saved_world
	await preload("res://tests/tur18/teardown.gd").silence(menu)
	menu.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	return true
