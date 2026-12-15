extends SceneTree
## Godot 4.7.2 --headless --audio-driver Dummy --path . --script res://tests/tur19/dragon23.gd
## Optional: use a graphical run with --fixed-fps 60 and DRAGON_FRAMES set to an existing output directory.
const Run := preload("res://game/run.gd")
const Menu := preload("res://game/main.gd")
const FX := preload("res://game/rocket_fx.gd")
const Power := preload("res://game/power_ups.gd")
var checks := 0
var failures := 0
var output := ""

func _initialize() -> void:
	_verify.call_deferred()


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		printerr("FAIL dragon ", label)


func _verify() -> void:
	var menu := Menu.new()
	menu._bind_inputs()
	menu.add_child(menu.interface)
	menu.add_child(menu.curtain)
	menu.free()
	if DisplayServer.get_name() != "headless":
		output = OS.get_environment("DRAGON_FRAMES")
	for id in ["grove", "frost"]:
		var r := Run.new()
		r.map_id = id
		r.mode = "survival"
		root.add_child(r)
		r.set_physics_process(false)
		r.set_process(false)
		r.random.seed = 45231
		r.rocket_fx.breath_rng.seed = 221
		check(await _scenario(r), id + " scenario")
		r.queue_free()
		await process_frame
	await create_timer(0.4).timeout
	print("DRAGON23_DONE checks=%d fails=%d" % [checks, failures])
	quit(1 if failures else 0)


func _scenario(r: Run) -> bool:
	var fx := r.rocket_fx
	check(fx.breath.limit == FX.MAX_BREATH, "dedicated spark capacity")
	check(r.cinema.quality == 2 and r.get_viewport().msaa_3d == Viewport.MSAA_4X, "Ultra preset enabled")
	var cam := r.camera
	var start := r.player.position + Vector3.UP * 1.25
	var focus := r.player.position + Vector3.RIGHT * 5.25
	cam.position = focus + Vector3(0, 19, 24)
	cam.look_at(focus)
	cam.size = 14.0
	r.player.rotation.y = -PI * 0.5
	if r.player.mocap != null:
		r.player.mocap.move(Vector3.ZERO, false, 1.0 / 60.0)
	for layer in r.find_children("*", "CanvasLayer", true, false):
		if layer.name != "Film":
			layer.hide()
	for i in 6:
		await process_frame
	check(fx.breath.puffs.is_empty(), "empty after warmup")
	start = r._weapon_muzzle()
	r._launch_projectile(start, Vector3.RIGHT, true, 0, 1)
	var plain := r.projectiles.pop_back() as Run.Projectile
	check(plain.tracer != null and not plain.dragon, "ordinary tracer preserved")
	r._finish_tracer(plain)
	r.power_ups.timers[Power.Kind.DRAGON] = 1.0
	r._launch_projectile(start, Vector3.RIGHT, true, 0, 1)
	var dragon := r.projectiles.pop_back() as Run.Projectile
	check(dragon.tracer == null and dragon.dragon, "no colored line")
	check(plain.speed == dragon.speed and plain.direction == dragon.direction, "flight preserved")
	var state := r.random.state
	dragon.reach = 9.0
	r._advance_projectile(dragon, 0.25 / dragon.speed)
	check(fx.breath.puffs.is_empty(), "no continuous flame from launch")
	r._advance_projectile(dragon, 0.10)
	if dragon.burst_distance > 0.0:
		r._advance_projectile(dragon, 0.10)
	check(r.random.state == state, "independent visual random stream")
	check(not fx.breath.puffs.is_empty() and fx.breath.puffs.size() < FX.BREATH_BUDGET, "bounded emission")
	var clipped := true
	for puff in fx.breath.puffs:
		if puff.position.x > dragon.position.x + 0.001:
			clipped = false
	check(clipped, "no samples through impact")
	check(fx.breath.puffs.any(func(p): return p.ember), "embers present")
	var center: Vector3 = fx.breath.puffs[0].position
	check(center.distance_to(start) >= 3.89 and center.distance_to(start) <= 5.61, "separate burst point")
	check(fx.breath.puffs.all(func(p): return p.position == center), "one cluster, no trail along path")
	check(fx.breath.puffs.filter(func(p): return not p.ember).size() == 1, "one short flash")
	var count := fx.breath.puffs.size()
	r._launch_projectile(start, Vector3.RIGHT, false, 1, 8)
	var secondary := r.projectiles.pop_back() as Run.Projectile
	r._advance_projectile(secondary, 0.1)
	check(fx.breath.puffs.size() == count and dragon.burst_distance < 0.0, "one burst per volley")
	check(fx.breath.puffs.any(func(p): return p.velocity.y > 6.0) and fx.breath.puffs.any(func(p): return p.velocity.y < -2.0), "vertical fan")
	check(fx.breath.puffs.any(func(p): return p.velocity.z > 3.0) and fx.breath.puffs.any(func(p): return p.velocity.z < -3.0), "depth spread")
	for frame in 35:
		await process_frame
		if not output.is_empty() and frame in [1, 3, 6, 11, 16, 24]:
			await RenderingServer.frame_post_draw
			var path := output.path_join("%s_%02d.png" % [r.map_id, frame])
			check(root.get_texture().get_image().save_png(path) == OK, "capture " + path)
	fx._process(0.75)
	check(fx.breath.puffs.is_empty() and fx.breath.multimesh.visible_instance_count == 0, "finished trail retired")
	r._launch_projectile(start, Vector3.RIGHT, true, 0, 1)
	var short_flight := r.projectiles.pop_back() as Run.Projectile
	short_flight.reach = 0.8
	r._advance_projectile(short_flight, 0.1)
	check(fx.breath.puffs.all(func(p): return p.position.is_equal_approx(short_flight.position)), "close burst stops at impact")
	fx._process(0.15)
	check(not fx.breath.puffs.is_empty() and fx.breath.puffs.all(func(p): return p.ember), "only sparks remain by 150 ms")
	var forks := fx.breath.puffs.filter(func(p): return p is FX.Fork)
	check(forks.size() >= 3 and forks.size() <= 18 and forks.size() % 3 == 0, "limited sets of three tips")
	check(forks.all(func(p): return p.age < 0.0), "forks hidden until after the first flash")
	fx._process(0.10)
	check(forks.all(func(p): return p.age > 0.0 and p.position.distance_to(short_flight.position) > 0.05), "tips leave the center")
	check(forks.size() >= 2 and forks[0].position.distance_to(forks[1].position) > 0.02, "sibling sparks separate")
	check(fx.breath.puffs.all(func(p): return p.ember), "forks introduce no new flash")
	fx._process(0.22)
	check(fx.breath.puffs.any(func(p): return p.velocity.y < 0.0), "sparks fall")
	fx._process(0.40)
	# Jump past every split, then replay the same interval in 60 Hz steps.
	var replay := fx.breath_rng.state
	fx.dragon_burst(start, Vector3.RIGHT, cam)
	fx._process(0.25)
	var coarse := fx.breath.puffs.filter(func(p): return p is FX.Fork)
	fx.clear()
	fx.breath_rng.state = replay
	fx.dragon_burst(start, Vector3.RIGHT, cam)
	for i in 15:
		fx._process(1.0 / 60.0)
	var fine := fx.breath.puffs.filter(func(p): return p is FX.Fork)
	var consistent := not coarse.is_empty() and coarse.size() == fine.size()
	for i in mini(coarse.size(), fine.size()):
		if coarse[i].position.distance_to(fine[i].position) > 0.0001:
			consistent = false
	check(consistent, "tips keep the same trajectory across long frames")
	fx.clear()
	for tick in 5:
		for j in 64:
			fx.dragon_burst(start, Vector3.RIGHT, cam)
		check(fx.breath_left == 0 and fx.breath.puffs.size() <= FX.MAX_BREATH, "burst budget")
		fx._process(1.0 / 60.0)
	check(fx.fire.puffs.is_empty() and fx.smoke.puffs.is_empty(), "other batches remain available")
	fx.clear()
	check(fx.breath.puffs.is_empty() and fx.breath.multimesh.visible_instance_count == 0, "restart clears flames")
	return true
