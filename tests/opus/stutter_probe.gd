extends Node
# Where does a late-wave frame go? Harbour, wave 17 (or STUTTER_WAVE / STUTTER_MAP), the
# real spawn schedule, the player immune and firing at the nearest walker. Every rendered
# frame is logged with the engine's own timers, and every physics tick of the run is
# timed step by step (the run's _physics_process is replayed here in the same order), so a
# slow frame can be pinned to the step that made it slow.
const STEPS := ["move_player", "world", "effects", "projectiles", "weapon", "wave", "move_enemies",
	"burning", "creatures", "props", "music", "projectile_fx", "hud"]

var out := ""
var main
var r
var vp: RID
var started := 0
var last := 0
var frames: Array = []
var tick_sums := {}
var tick_count := 0
var tick_worst := 0.0
var tick_worst_steps := {}
var proc_ms := 0.0
var last_physics := 0
var duration := 45.0
var done := false
# Frame structure, from a node that runs first and one that runs last in each loop:
# physics script span per tick, the gap after it (Jolt step, sync), and the process span.
var tail: Node
var tick_start := 0
var phys_script_ms := 0.0
var gap_ms := 0.0
var last_tick_end := 0
var proc_start := 0


class Tail extends Node:
	var probe
	func _physics_process(_d: float) -> void:
		probe.tick_ended()
	func _process(_d: float) -> void:
		probe.process_ended()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -1000
	process_physics_priority = -1000
	call_deferred("go")


func go() -> void:
	out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	if OS.get_environment("STUTTER_SECONDS") != "":
		duration = float(OS.get_environment("STUTTER_SECONDS"))
	tail = Tail.new()
	tail.probe = self
	tail.process_mode = Node.PROCESS_MODE_ALWAYS
	tail.process_priority = 100000
	tail.process_physics_priority = 100000
	get_parent().add_child.call_deferred(tail)
	vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	main = Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	preload("res://tests/opus/focus_guard.gd").attach(main)
	main.mode = "survival"
	main.map_id = OS.get_environment("STUTTER_MAP") if OS.get_environment("STUTTER_MAP") != "" else "harbor"
	main._start()
	r = main.run
	# The run's own loop is replayed below with timers around each step.
	r.set_physics_process(false)
	r.set_process(false)
	var wave := int(OS.get_environment("STUTTER_WAVE")) if OS.get_environment("STUTTER_WAVE") != "" else 17
	r.wave = wave
	r._prepare_wave()
	r.wave_delay = 0.0
	if OS.get_environment("STUTTER_WEAPON") != "":
		r._set_weapon(int(OS.get_environment("STUTTER_WEAPON")))
	for step in STEPS:
		tick_sums[step] = 0.0
	print("STUTTER map %s wave %d quota %d physics_hz %d max_steps %d vsync %d window %s" % [main.map_id, r.wave, r.wave_quota, Engine.physics_ticks_per_second, Engine.max_physics_steps_per_frame, DisplayServer.window_get_vsync_mode(), str(get_window().size)])
	started = Time.get_ticks_usec()
	last = started
	last_physics = Engine.get_physics_frames()


var count_ticks := 0
var count_posed := 0
var count_rigs := 0
var count_casings := 0
var count_casings_max := 0
var count_bodies := 0
var count_body_samples := 0


func tick_ended() -> void:
	var now := Time.get_ticks_usec()
	if tick_start > 0:
		phys_script_ms += (now - tick_start) / 1000.0
	last_tick_end = now


var frame_proc_ms := 0.0
func process_ended() -> void:
	if proc_start > 0:
		frame_proc_ms = (Time.get_ticks_usec() - proc_start) / 1000.0


func _physics_process(delta: float) -> void:
	var begun := Time.get_ticks_usec()
	if last_tick_end > 0 and tick_start > 0 and last_tick_end > tick_start:
		gap_ms += (begun - last_tick_end) / 1000.0
	tick_start = begun
	if r == null or done or not is_instance_valid(r) or r.ended or get_tree().paused:
		return
	var steps := {}
	var t := Time.get_ticks_usec()
	var t0 := t
	r.age += delta
	r.immunity = 999.0
	r.player.hp = 100
	r.adrenaline = maxf(0.0, r.adrenaline - delta)
	r.recoil = move_toward(r.recoil, 0.0, delta * 5.8)
	r.feedback_time = maxf(0.0, r.feedback_time - delta)
	r._move_player(delta)
	t = _lap(steps, "move_player", t)
	if r.world != null:
		r.world.follow(r.player.position, r._view_reach())
		r._tend_endless(delta)
	r.projectile_fx.follow_view(r.player.position)
	r.combat_glow.advance(delta)
	t = _lap(steps, "world", t)
	r._process_effects(delta)
	t = _lap(steps, "effects", t)
	r._process_projectiles(delta)
	t = _lap(steps, "projectiles", t)
	r._process_weapon(delta)
	t = _lap(steps, "weapon", t)
	r._process_wave(delta)
	t = _lap(steps, "wave", t)
	r._move_enemies(delta)
	t = _lap(steps, "move_enemies", t)
	if (Time.get_ticks_usec() - started) / 1000000.0 > 15.0:
		var posed := 0
		var rigs := 0
		for enemy in r.enemies:
			if enemy.zombie_rig != null:
				rigs += 1
				if enemy.pose_elapsed == 0.0:
					posed += 1
		count_ticks += 1
		count_posed += posed
		count_rigs += rigs
		count_casings += r.casings.active.size()
		count_casings_max = maxi(count_casings_max, r.casings.active.size())
		if count_ticks % 30 == 0:
			var moving := 0
			for node in r.find_children("*", "RigidBody3D", true, false):
				if not node.sleeping and not node.freeze:
					moving += 1
			count_bodies += moving
			count_body_samples += 1
	r._process_burning(delta)
	t = _lap(steps, "burning", t)
	r.creatures.advance(delta, r.player.global_position)
	t = _lap(steps, "creatures", t)
	r._bump_props()
	t = _lap(steps, "props", t)
	r.music.advance(delta, r.wave, r.player.position, r.enemies)
	t = _lap(steps, "music", t)
	r.projectile_fx.advance(delta)
	t = _lap(steps, "projectile_fx", t)
	r._update_hud()
	t = _lap(steps, "hud", t)
	var total := (t - t0) / 1000.0
	tick_count += 1
	for step in steps:
		tick_sums[step] += steps[step]
	if total > tick_worst:
		tick_worst = total
		tick_worst_steps = steps
	# Attach this tick's steps to the frame being built.
	pending_ticks.append(steps)


var pending_ticks: Array = []


func _lap(steps: Dictionary, name: String, since: int) -> int:
	var now := Time.get_ticks_usec()
	steps[name] = (now - since) / 1000.0
	return now


func _process(_delta: float) -> void:
	var proc_begun := Time.get_ticks_usec()
	# Gap after the last physics tick of this frame (its Jolt step) up to the process loop.
	if last_tick_end > 0 and last_tick_end > tick_start - 1 and tick_start > 0:
		gap_ms += (proc_begun - last_tick_end) / 1000.0
		last_tick_end = 0
	var last_proc := frame_proc_ms
	proc_start = proc_begun
	if r == null or done or not is_instance_valid(r):
		return
	var t := Time.get_ticks_usec()
	if not r.pending_bodies.is_empty():
		r._finish_corpse_bakes()
	var bake := (Time.get_ticks_usec() - t) / 1000.0
	if not get_tree().paused:
		r._follow_camera(_delta)
	var now := Time.get_ticks_usec()
	var seconds := (now - started) / 1e6
	var frame_ms := (now - last) / 1000.0
	last = now
	# Aim at the nearest walker and keep the trigger down, as in a real late wave.
	var target = null
	var best := INF
	for enemy in r.enemies:
		var d: float = enemy.position.distance_squared_to(r.player.position)
		if d < best:
			best = d
			target = enemy
	if target != null:
		get_viewport().warp_mouse(r.camera.unproject_position(target.position + Vector3.UP * 1.1))
	if r.fire_lock or target == null:
		Input.action_release("fire")
	else:
		Input.action_press("fire")
	r.ammo[r.loadout] = maxi(r.ammo[r.loadout], 2)
	# A wave cleared early: start the next at the same pressure.
	if r.wave_delay > 0.0:
		r.wave_delay = 0.0
	var physics_now := Engine.get_physics_frames()
	var script_ms := 0.0
	var worst_step := ""
	var worst_step_ms := 0.0
	for steps: Dictionary in pending_ticks:
		for step in steps:
			script_ms += steps[step]
			if steps[step] > worst_step_ms:
				worst_step_ms = steps[step]
				worst_step = step
	frames.append({
		"t": seconds, "ms": frame_ms, "ticks": physics_now - last_physics,
		"script": script_ms, "pscript": phys_script_ms, "gap": gap_ms, "nproc": last_proc, "worst_step": worst_step, "worst_step_ms": worst_step_ms, "bake": bake,
		"proc": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"phys": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"rcpu": RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu(),
		"gpu": RenderingServer.viewport_get_measured_render_time_gpu(vp),
		"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"objs": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"bodies": Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
		"enemies": r.enemies.size(), "corpses": r.corpses.size(), "pending": r.pending_bodies.size(),
		"kills": r.kill_count,
	})
	pending_ticks.clear()
	phys_script_ms = 0.0
	gap_ms = 0.0
	last_physics = physics_now
	if seconds >= duration:
		done = true
		Input.action_release("fire")
		finish()


func pct(values: Array, p: float) -> float:
	if values.is_empty():
		return 0.0
	var v := values.duplicate()
	v.sort()
	return v[clampi(int(p * (v.size() - 1)), 0, v.size() - 1)]


func finish() -> void:
	var file := FileAccess.open(out.path_join("stutter.csv"), FileAccess.WRITE)
	file.store_line("t,ms,ticks,script,worst_step,worst_step_ms,bake,proc,phys,rcpu,gpu,draws,objs,nodes,bodies,enemies,corpses,pending,kills")
	for f in frames:
		file.store_line("%.3f,%.2f,%d,%.2f,%s,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%d,%d,%d,%d,%d,%d,%d,%d" % [f.t, f.ms, f.ticks, f.script, f.worst_step, f.worst_step_ms, f.bake, f.proc, f.phys, f.rcpu, f.gpu, f.draws, f.objs, f.nodes, f.bodies, f.enemies, f.corpses, f.pending, f.kills])
	file.close()
	for window in [[2.0, 15.0], [15.0, 30.0], [30.0, duration]]:
		var ms := []
		var keys := ["script", "pscript", "gap", "nproc", "ticks", "proc", "phys", "rcpu", "gpu", "draws", "enemies", "corpses", "bodies", "nodes"]
		var cols := {}
		for k in keys:
			cols[k] = []
		var many_ticks := 0
		for f in frames:
			if f.t >= window[0] and f.t < window[1]:
				ms.append(f.ms)
				for k in keys:
					cols[k].append(f[k])
				if f.ticks >= 2:
					many_ticks += 1
		if ms.is_empty():
			continue
		var total := 0.0
		for m in ms:
			total += m
		var per_tick := func(key: String) -> float:
			var a := 0.0
			var n := 0
			for f in frames:
				if f.t >= window[0] and f.t < window[1]:
					a += f[key]
					n += f.ticks
			return a / maxf(1, n)
		print("STUTTER %2d-%2ds per physics tick: run %.2f ms, all physics scripts %.2f ms, Jolt+sync %.2f ms | per frame: process %.2f ms, render cpu %.2f, gpu %.2f" % [window[0], window[1], per_tick.call("script"), per_tick.call("pscript"), per_tick.call("gap"), pct(cols.nproc, 0.5), pct(cols.rcpu, 0.5), pct(cols.gpu, 0.5)])
		print("STUTTER %2d-%2ds fps %.0f p50 %.1f p95 %.1f p99 %.1f max %.1f | >16.7ms %d, frames with 2+ physics ticks %d | script p50 %.1f p95 %.1f | engine proc p50 %.1f phys p50 %.1f p95 %.1f | render cpu p50 %.1f p95 %.1f gpu p50 %.1f p95 %.1f | draws %d enemies %d corpses %d bodies %d nodes %d" % [
			window[0], window[1], 1000.0 * ms.size() / total, pct(ms, 0.5), pct(ms, 0.95), pct(ms, 0.99), pct(ms, 1.0),
			ms.filter(func(m): return m > 16.7).size(), many_ticks,
			pct(cols.script, 0.5), pct(cols.script, 0.95), pct(cols.proc, 0.5), pct(cols.phys, 0.5), pct(cols.phys, 0.95),
			pct(cols.rcpu, 0.5), pct(cols.rcpu, 0.95), pct(cols.gpu, 0.5), pct(cols.gpu, 0.95),
			int(pct(cols.draws, 0.5)), int(pct(cols.enemies, 0.5)), int(pct(cols.corpses, 0.5)), int(pct(cols.bodies, 0.5)), int(pct(cols.nodes, 0.5))])
	var line := "STUTTER per tick avg ms (%d ticks):" % tick_count
	for step in STEPS:
		line += " %s %.2f" % [step, tick_sums[step] / maxf(1, tick_count)]
	print(line)
	var worst := "STUTTER worst tick %.1f ms:" % tick_worst
	for step in tick_worst_steps:
		if tick_worst_steps[step] > 0.3:
			worst += " %s %.1f" % [step, tick_worst_steps[step]]
	print(worst)
	var spikes := frames.filter(func(f): return f.ms > 20.0 and f.t > 2.0)
	spikes.sort_custom(func(a, b): return a.ms > b.ms)
	for f in spikes.slice(0, 15):
		print("SPIKE t=%.2f ms=%.1f ticks=%d run=%.1f (worst %s %.1f) all physics scripts=%.1f after-tick gaps (Jolt)=%.1f process=%.1f bake=%.1f render cpu=%.1f gpu=%.1f enemies=%d corpses=%d pending=%d" % [f.t, f.ms, f.ticks, f.script, f.worst_step, f.worst_step_ms, f.pscript, f.gap, f.nproc, f.bake, f.rcpu, f.gpu, f.enemies, f.corpses, f.pending])
	print("COUNTS after 15 s, per tick: posed infected %.1f of %.1f | simulated casings %.1f (max %d) | moving rigid bodies %.1f" % [count_posed / maxf(1, count_ticks), count_rigs / maxf(1, count_ticks), count_casings / maxf(1, count_ticks), count_casings_max, count_bodies / maxf(1, count_body_samples)])
	microbench()
	print("STUTTER_DONE kills %d" % r.kill_count)
	get_tree().quit()


# Cost of the pieces of _move_enemies, each called for the whole crowd as it stands.
func microbench() -> void:
	var rigs := []
	for enemy in r.enemies:
		if enemy.zombie_rig != null:
			rigs.append(enemy)
	var n := rigs.size()
	if n == 0:
		return
	var rounds := 20
	var t := Time.get_ticks_usec()
	for k in rounds:
		for enemy in rigs:
			enemy.zombie_rig.locomote(&"chase", 1.0, 1.0 / 60.0, false)
	var pose := (Time.get_ticks_usec() - t) / 1000.0 / rounds
	var parts := []
	for stage in 3:
		t = Time.get_ticks_usec()
		for k in rounds:
			for enemy in rigs:
				var rig = enemy.zombie_rig
				if stage == 0:
					rig.animation.advance(1.0 / 60.0)
				else:
					rig._advance_pose(1.0 / 60.0)
					rig._shape_gait(&"chase", 1.0, 1.0 / 60.0)
					if stage == 2:
						rig._step_contacts(true)
		parts.append((Time.get_ticks_usec() - t) / 1000.0 / rounds)
	var mixer: AnimationPlayer = rigs[0].zombie_rig.animation
	var sk0: Skeleton3D = rigs[0].zombie_rig.skeleton
	print("TRACKS deterministic %s bones %d blend_shapes? playback_default_blend %.2f" % [mixer.deterministic, sk0.get_bone_count(), mixer.playback_default_blend_time])
	for clip_name in mixer.get_animation_list():
		var anim := mixer.get_animation(clip_name)
		var kinds := {}
		var constant := 0
		var keys := 0
		for ti in anim.get_track_count():
			var kind := anim.track_get_type(ti)
			kinds[kind] = kinds.get(kind, 0) + 1
			var count := anim.track_get_key_count(ti)
			keys += count
			if count > 0:
				var first = anim.track_get_key_value(ti, 0)
				var same := true
				for ki in range(1, count):
					var value = anim.track_get_key_value(ti, ki)
					if kind == Animation.TYPE_ROTATION_3D:
						if not (value as Quaternion).is_equal_approx(first): same = false; break
					elif kind == Animation.TYPE_POSITION_3D or kind == Animation.TYPE_SCALE_3D:
						if not (value as Vector3).is_equal_approx(first): same = false; break
					else:
						same = false; break
				if same: constant += 1
		print("TRACKS %s len %.2f tracks %d kinds %s constant %d keys %d" % [clip_name, anim.length, anim.get_track_count(), str(kinds), constant, keys])
	print("POSEPARTS ms per crowd: advance %.2f | +gait %.2f | +contacts %.2f" % parts)
	t = Time.get_ticks_usec()
	for k in rounds:
		for enemy in rigs:
			r.world.detour(enemy.position, r.player.position, 0.4) if r.world != null else Vector3.ZERO
	var detour := (Time.get_ticks_usec() - t) / 1000.0 / rounds
	t = Time.get_ticks_usec()
	for k in rounds:
		for enemy in rigs:
			preload("res://game/crowd_steering.gd").separate(enemy, r.player.position - enemy.position, r.enemy_cells)
	var separate := (Time.get_ticks_usec() - t) / 1000.0 / rounds
	t = Time.get_ticks_usec()
	for k in rounds:
		for enemy in rigs:
			r._move_in_arena(enemy, Vector3.ZERO, 0.4)
	var resolve := (Time.get_ticks_usec() - t) / 1000.0 / rounds
	t = Time.get_ticks_usec()
	for k in rounds:
		r._move_player(1.0 / 60.0)
	var player := (Time.get_ticks_usec() - t) / 1000.0 / rounds
	t = Time.get_ticks_usec()
	for k in rounds:
		r.projectile_fx.advance(1.0 / 60.0)
	var fx := (Time.get_ticks_usec() - t) / 1000.0 / rounds
	# What is alive in the scene: physics bodies (awake or asleep), skeletons, lights.
	var census := {}
	var awake := 0
	for node in get_tree().root.find_children("*", "", true, false):
		var kind := node.get_class()
		if node is RigidBody3D and not (node as RigidBody3D).sleeping and not (node as RigidBody3D).freeze:
			awake += 1
		if kind in ["RigidBody3D", "StaticBody3D", "CollisionShape3D", "Skeleton3D", "MeshInstance3D", "MultiMeshInstance3D", "OmniLight3D", "SpotLight3D", "GPUParticles3D", "CPUParticles3D", "AnimationPlayer", "BoneAttachment3D", "Area3D", "Decal"]:
			census[kind] = census.get(kind, 0) + 1
	print("CENSUS awake rigid bodies %d, %s" % [awake, str(census)])
	# Cost of single kills of the kind a shotgun blast makes, timed one by one.
	var kill_ms := []
	for i in 6:
		if r.enemies.is_empty():
			break
		var victim = r.enemies[i * 7 % r.enemies.size()]
		var tk := Time.get_ticks_usec()
		r._kill(victim, (victim.position - r.player.position).normalized(), victim.position + Vector3.UP * 1.2, false, -1, i % 2 == 0)
		kill_ms.append(snappedf((Time.get_ticks_usec() - tk) / 1000.0, 0.01))
	print("KILL ms each (odd ones with waist split): %s" % str(kill_ms))
	var ws = preload("res://game/waist_split.gd")
	var meshes := {}
	for enemy in r.enemies:
		if enemy.zombie_rig != null:
			meshes[enemy.zombie_rig.outfit.mesh] = true
	var fresh = null
	for enemy in r.enemies:
		if enemy.zombie_rig != null and not ws._prepared.has(enemy.zombie_rig.outfit.mesh):
			fresh = enemy
			break
	var prep_ms := -1.0
	if fresh != null:
		var tp := Time.get_ticks_usec()
		ws.prepare(fresh.zombie_rig.outfit.mesh)
		prep_ms = (Time.get_ticks_usec() - tp) / 1000.0
	print("PREPARE cached %d, distinct outfit meshes in crowd %d, enemies %d, prepare on an uncached one %.2f ms" % [ws._prepared.size(), meshes.size(), r.enemies.size(), prep_ms])
	# The waist split's physics, rebuilt alone: 20 capsule bodies, then 19 cone-twist joints.
	for attempt in 3:
		var holder := Node3D.new()
		r.add_child(holder)
		var tb := Time.get_ticks_usec()
		var links: Array[RigidBody3D] = []
		for i in 20:
			var rigid := RigidBody3D.new()
			rigid.collision_layer = 0
			rigid.collision_mask = preload("res://game/casings.gd").FLOOR_LAYER
			rigid.contact_monitor = true
			rigid.max_contacts_reported = 2
			var capsule := CapsuleShape3D.new()
			capsule.radius = 0.08
			capsule.height = 0.3
			var collider := CollisionShape3D.new()
			collider.shape = capsule
			rigid.add_child(collider)
			holder.add_child(rigid)
			rigid.global_position = r.player.position + Vector3(30 + attempt * 3, 1.0 + i * 0.1, 0)
			links.append(rigid)
		var bodies_ms := (Time.get_ticks_usec() - tb) / 1000.0
		tb = Time.get_ticks_usec()
		for i in range(1, 20):
			var joint := ConeTwistJoint3D.new()
			holder.add_child(joint)
			joint.global_position = links[i].global_position
			joint.node_a = joint.get_path_to(links[i - 1])
			joint.node_b = joint.get_path_to(links[i])
		var joints_ms := (Time.get_ticks_usec() - tb) / 1000.0
		print("SPLITPHYS bodies %.2f ms, joints %.2f ms" % [bodies_ms, joints_ms])
		holder.queue_free()
	print("MICRO %d infected, ms per whole-crowd pass: pose (locomote, full) %.2f (%.3f each) | detour %.2f | separate %.2f | resolve %.2f || player tick %.2f | projectile_fx.advance %.2f" % [n, pose, pose / n, detour, separate, resolve, player, fx])
