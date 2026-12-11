extends Node
# Infected animals and a mutated giant in a real survival run:
# they chase, lunge, bite, get shot and die; screenshots along the way.
var out := ""
var r
var main
var started := 0
var shots := {}
var bites := 0
var last_hp := 100
var giant
var gl_hp := 455
var walker
var log_clock := 0.0
var frames := 0
var worst := 0.0
var last := 0

func _ready():
	process_priority = 1000
	call_deferred("go")

func go():
	out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	main = Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	preload("res://tests/opus/focus_guard.gd").attach(main)
	main.mode = "survival"
	main._start()
	r = main.run
	r.wave = 6
	r.wave_delay = 999.0
	r.wave_spawned = 1
	var p: Vector3 = r.player.global_position
	for i in 3:
		r.creatures.spawn(&"dog", p + Vector3(-7.0 + i * 1.2, 0, -6.0), Vector3(0.6, 0, 1).normalized())
	for i in 2:
		r.creatures.spawn(&"wolf", p + Vector3(7.0 + i * 1.4, 0, -5.0), Vector3(-0.7, 0, 1).normalized())
	r.wave = 1
	r._spawn_enemy()
	giant = r.enemies[-1]
	if not giant.giant:
		r._make_giant(giant)
	giant.position = p + Vector3(0, 0, -9)
	giant.reset_physics_interpolation()
	r._spawn_enemy()
	r.wave = 6
	walker = r.enemies[-1]
	if walker.giant:
		walker.giant = false
	walker.position = p + Vector3(-4, 0, -9)
	walker.reset_physics_interpolation()
	print("BEASTS living ", r.creatures.alive_count(), " giant hp ", giant.hp, " walker hp ", r._walker_health(), " scale ", giant.scale.x)
	started = Time.get_ticks_usec()
	last = started

func nearest_creature():
	var best = null
	var d := INF
	for c in r.creatures.living:
		var k: float = c.position.distance_squared_to(r.player.position)
		if k < d:
			d = k
			best = c
	return best

func snap(name: String):
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")

func _process(delta):
	if r == null or not is_instance_valid(r): return
	var now := Time.get_ticks_usec()
	var t := (now - started) / 1e6
	var ms := (now - last) / 1000.0
	last = now
	if t > 1.0:
		frames += 1
		worst = maxf(worst, ms)
		if ms > 40.0:
			print("BEASTS hitch t=%.2f %.1f ms" % [t, ms])
	if r.player.hp < last_hp:
		bites += 1
		print("BEASTS t=%.2f player hit %d -> %d" % [t, last_hp, r.player.hp])
	if is_instance_valid(giant) and giant.hp != gl_hp:
		print("BEASTS t=%.2f giant hp %d -> %d in_enemies %s" % [t, gl_hp, giant.hp, str(giant in r.enemies)])
		gl_hp = giant.hp
	if r.player.hp < 40:
		r.player.hp = 100
	last_hp = r.player.hp
	log_clock -= delta
	if log_clock <= 0.0:
		log_clock = 0.5
		var states := []
		for c in r.creatures.living:
			states.append("%s:%d@%.1f" % [c.kind, c.state, c.position.distance_to(r.player.position)])
		print("BEASTS t=%.1f living %d bodies %d kills %d giant_hp %d giant_d %.1f %s" % [t, r.creatures.alive_count(), r.creatures.bodies.size(), r.kill_count, giant.hp if is_instance_valid(giant) else -1, giant.position.distance_to(r.player.position) if is_instance_valid(giant) else -1.0, " ".join(states)])
		if is_instance_valid(walker): print("BEASTS walker_d %.1f" % walker.position.distance_to(r.player.position))
	for mark in ([] if OS.get_environment("NOSNAP") != "" else [1.0, 2.4, 3.4, 8.0, 12.0]):
		if t > mark and not shots.has(mark):
			shots[mark] = true
			snap("beasts_%.1f" % mark)
	# Let them close in and bite for 3 s, then fight back: animals first, then the giant.
	var target = nearest_creature()
	var aim_at := Vector3.INF
	if target != null:
		aim_at = target.position + Vector3.UP * 0.4
	elif is_instance_valid(giant) and giant in r.enemies:
		aim_at = giant.position + Vector3.UP * 2.0
	if t > 3.0 and aim_at.is_finite():
		get_viewport().warp_mouse(r.camera.unproject_position(aim_at))
		Input.action_press("fire")
	else:
		Input.action_release("fire")
	if t > 3.0:
		r.ammo[r.loadout] = 99
	if t > 22.0:
		print("BEASTS_DONE bites %d kills %d living %d bodies %d giant_alive %s frames %d worst_ms %.1f" % [bites, r.kill_count, r.creatures.alive_count(), r.creatures.bodies.size(), str(is_instance_valid(giant) and giant in r.enemies), frames, worst])
		get_tree().quit()
