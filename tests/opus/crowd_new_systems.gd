extends Node
# Cost of the new systems with a full crowd: 72 walkers, 16 animals, props.
var r
func _ready():
	call_deferred("go")
func go():
	var main := Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	preload("res://tests/opus/focus_guard.gd").attach(main)
	main.mode = "survival"
	main._start()
	r = main.run
	r.wave_delay = 999.0
	r.wave = 1
	r.wave_spawned = 1
	var p: Vector3 = r.player.position
	while r.enemies.size() < 72:
		r._spawn_enemy()
		var e = r.enemies.back()
		var a := randf() * TAU
		e.position = p + Vector3(cos(a), 0, sin(a)) * randf_range(8.0, 16.0)
	for i in 16:
		var a := randf() * TAU
		r.creatures.spawn(&"dog" if i % 2 else &"wolf", p + Vector3(cos(a), 0, sin(a)) * randf_range(8.0, 14.0), Vector3.FORWARD)
	for k in 60: await get_tree().physics_frame
	r.set_physics_process(false)
	var sums := [0.0, 0.0, 0.0]
	var delta := 1.0 / Engine.physics_ticks_per_second
	for k in 240:
		await get_tree().physics_frame
		r.immunity = 999.0
		var t := Time.get_ticks_usec()
		r.creatures.advance(delta, r.player.global_position); sums[0] += Time.get_ticks_usec() - t; t = Time.get_ticks_usec()
		r._bump_props(); sums[1] += Time.get_ticks_usec() - t; t = Time.get_ticks_usec()
		r._move_enemies(delta); sums[2] += Time.get_ticks_usec() - t
	var frames := 0
	var t0 := Time.get_ticks_usec()
	r.set_physics_process(true)
	print("CROWDBEASTS per_tick_us creatures(16)=%.0f bump_props(%d props)=%.0f move_enemies(72)=%.0f" % [sums[0]/240.0, r.props.props.size(), sums[1]/240.0, sums[2]/240.0])
	get_tree().quit()
