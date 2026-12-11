extends Node
# Physics props: bullets shove crates and drums, red barrels burst after three hits and
# throw everything nearby; walkers shoulder props aside. Screenshots along the way.
var out := ""
var r
var main
var started := 0
var shots := {}
var last := 0
var worst := 0.0
var frames := 0
var barrel
var crate
var crate_start := Vector3.ZERO
var blasts := 0
var log_clock := 0.0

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
	r.wave_delay = 999.0
	print("PROPS scattered ", r.props.props.size(), " cam ", r.camera.global_position, " size ", r.camera.size, " near ", r.camera.near)
	for b in r.props.props: print("PROPS prop ", b.name, " ", b.global_position, " scale ", b.scale, " top ", b.top_level, " parent ", b.get_parent().name)
	print("PROPS props node ", r.props.global_transform, " run ", r.global_transform)
	var p: Vector3 = r.player.global_position
	crate = r.props.spawn(2, p + Vector3(-3.0, 0, -3.0))
	crate_start = crate.global_position
	barrel = r.props.spawn(0, p + Vector3(3.5, 0, -3.5))
	r.props.spawn(1, p + Vector3(4.3, 0, -3.3))
	r.props.spawn(2, p + Vector3(3.2, 0, -4.4))
	# Walkers around the barrel to be caught in the blast.
	r.wave = 1
	r.wave_spawned = 1
	for i in 3:
		r._spawn_enemy()
		var e = r.enemies[-1]
		e.position = p + Vector3(5.0 + i * 0.8, 0, -6.0)
		e.reset_physics_interpolation()
	var old_exploded: Callable = r.props.exploded
	r.props.exploded = func(c, rad):
		blasts += 1
		print("PROPS blast at %s enemies before %d" % [str(c), r.enemies.size()])
		old_exploded.call(c, rad)
		print("PROPS enemies after %d" % r.enemies.size())
	started = Time.get_ticks_usec()
	last = started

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
		if ms > 40.0: print("PROPS hitch t=%.2f %.1f ms" % [t, ms])
	r.immunity = 0.0
	r.player.hp = 100
	r.ammo[r.loadout] = 99
	log_clock -= delta
	if log_clock <= 0.0:
		log_clock = 0.5
		print("PROPS t=%.1f crate moved %.2f m (y %.2f) barrel %s props %d enemies %d" % [t, crate.global_position.distance_to(crate_start) if is_instance_valid(crate) else -1.0, crate.global_position.y if is_instance_valid(crate) else -1.0, str(barrel.global_position) if is_instance_valid(barrel) else "gone", r.props.props.size(), r.enemies.size()])
	if OS.get_environment("NOSNAP") == "":
		for mark in [2.5, 3.0, 3.6, 3.75, 3.9, 5.5]:
			if t > mark and not shots.has(mark):
				shots[mark] = true
				snap("props_%.2f" % mark)
	# Shoot the crate for 1 s, then the barrel until it goes off.
	var aim_at := Vector3.INF
	if t > 1.0 and t < 2.4 and is_instance_valid(crate):
		aim_at = crate.global_position
	elif t > 2.5 and is_instance_valid(barrel) and barrel in r.props.props:
		aim_at = barrel.global_position
	if aim_at.is_finite():
		get_viewport().warp_mouse(r.camera.unproject_position(aim_at))
		Input.action_press("fire")
	else:
		Input.action_release("fire")
	if t > 8.0:
		print("PROPS_DONE blasts %d crate_moved %.2f enemies %d frames %d worst_ms %.1f" % [blasts, crate.global_position.distance_to(crate_start) if is_instance_valid(crate) else -1.0, r.enemies.size(), frames, worst])
		get_tree().quit()
