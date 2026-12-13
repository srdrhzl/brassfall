extends Node
# Shotgun and AK: rounds must leave from the middle of the muzzle flame, along its axis.
# Prints screen positions of the shot origin, the barrel tip, the flame's centre line and the pellet heads.
var main
var r
var out := ""
var clock := 0.0
var started := false
var fired_at := -1
var frame := 0
var fails := 0
var worst_offset := 0.0
var worst_angle := 0.0
var aim_offsets := [Vector3(-10, 0, 0), Vector3(-7, 0, 6), Vector3(0, 0, 10), Vector3(8, 0, -5), Vector3(-10, 0, 0), Vector3(-7, 0, 6), Vector3(0, 0, 10), Vector3(8, 0, -5)]
var shot_index := 0
var traces: Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	call_deferred("go")

func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func go() -> void:
	out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	main = Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	preload("res://tests/opus/focus_guard.gd").attach(main)
	main.mode = "survival"
	main.map_id = "harbor"
	Engine.time_scale = 1.0
	main._start()
	r = main.run
	r.wave_delay = 999.0
	r.power_ups.auto_spawn = false
	r._set_weapon(0)
	started = true

# Distance in pixels from point p to the screen line through a along d.
func _off_line(p: Vector2, a: Vector2, d: Vector2) -> float:
	var n := d.normalized()
	var v := p - a
	return absf(v.x * n.y - v.y * n.x)

func _process(delta: float) -> void:
	if not started:
		return
	clock += delta
	r.player.hp = 100
	r.ammo[r.loadout] = maxi(r.ammo[r.loadout], 8)
	var aim_at: Vector3 = r.player.position + aim_offsets[shot_index % aim_offsets.size()] + Vector3.UP * 1.2
	get_viewport().warp_mouse(r.camera.unproject_position(aim_at))
	var due := 1.5 + shot_index * 1.6
	if fired_at < 0 and clock >= due and shot_index < aim_offsets.size():
		if shot_index == 4:
			r._set_weapon(1)
			r.ammo[r.loadout] = 30
		Input.action_press("fire")
		fired_at = Engine.get_process_frames()
		frame = 0
	elif fired_at >= 0:
		if r.shots_fired > shot_index:
			Input.action_release("fire")
		frame += 1
		var cam: Camera3D = r.camera
		var flash = r.gun_vfx.spas_flash
		if traces.is_empty():
			for p in r.projectiles:
				if p.tracer != null:
					traces.append([p.tracer, p.pellet, p])
		if flash != null and not flash.shots.is_empty() and not traces.is_empty() and r.shots_fired > shot_index:
			var shot = flash.shots[-1]
			var sprite: Sprite3D = shot.sprite
			var flame_axis: Vector3 = sprite.global_basis.x.normalized()
			var flame_mid: Vector2 = cam.unproject_position(sprite.global_position)
			var flame_dir: Vector2 = cam.unproject_position(sprite.global_position + flame_axis) - flame_mid
			var tip: Vector2 = cam.unproject_position(r.muzzle_marker.global_position)
			var offset := 0.0
			var angle := 0.0
			var origin := Vector2.ZERO
			for entry in traces:
				var tracer = entry[0]
				if not is_instance_valid(tracer) or not tracer.streak.visible:
					continue
				var t: Transform3D = tracer.streak.global_transform
				var tail3: Vector3 = t.origin - t.basis.y * 0.5
				var head3: Vector3 = t.origin + t.basis.y * 0.5
				var tail: Vector2 = cam.unproject_position(tail3)
				# A trace still tied to the gun must start at the barrel tip, where the flame starts.
				if tracer.anchor_left > 0.0 and tail3.distance_to(head3) < tracer.max_tail - 0.01:
					offset = maxf(offset, tail.distance_to(tip))
				offset = maxf(offset, _off_line(tip, flame_mid, flame_dir))
				# The centre pellet's direction, while it is still in flight (a hit stops its head).
				if int(entry[1]) == 0 and r.projectiles.has(entry[2]):
					origin = tail
					var d: Vector2 = cam.unproject_position(head3) - tail
					if d.length() > 20.0:
						angle = rad_to_deg(absf(flame_dir.angle_to(d)))
						if angle > 90.0:
							angle = 180.0 - angle
			print("PA shot %d frame %d trace_start %s tip %s flame_mid %s off_axis %.1f px angle %.2f deg" % [shot_index, frame, origin, tip, flame_mid, offset, angle])
			if frame <= 5:
				worst_offset = maxf(worst_offset, offset)
				worst_angle = maxf(worst_angle, angle)
		if r.shots_fired > shot_index and not traces.is_empty() and (frame == 3 or frame == 4):
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out + "/pa_shot%d_f%d.png" % [shot_index, frame])
		if frame >= 6 and r.shots_fired > shot_index:
			fired_at = -1
			traces.clear()
			shot_index += 1
	if shot_index >= aim_offsets.size() and fired_at < 0:
		check(worst_offset < 1.5, "rounds leave from the barrel tip on the flame's centre line (worst %.1f px)" % worst_offset)
		check(worst_angle < 2.5, "the centre pellet flies along the flame's axis (worst %.2f deg)" % worst_angle)
		print("PA done fails=", fails)
		get_tree().quit()
