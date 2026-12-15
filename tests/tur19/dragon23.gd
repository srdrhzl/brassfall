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
	check(fx.breath.limit == FX.MAX_BREATH, "dedicated flame capacity")
	check(r.fire_fx.flame.texture != null, "flame texture")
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
	r._advance_projectile(dragon, 0.1)
	check(r.random.state == state, "independent visual random stream")
	check(not fx.breath.puffs.is_empty() and fx.breath.puffs.size() < FX.BREATH_BUDGET, "bounded emission")
	var clipped := true
	for puff in fx.breath.puffs:
		if puff.position.x > dragon.position.x + 0.001:
			clipped = false
	check(clipped, "no samples through impact")
	check(fx.breath.puffs.any(func(p): return p.ember), "embers present")
	check(fx.breath.puffs.any(func(p): return not p.ember and p.frames == 64 and p.fps > 0), "animated flame")
	for frame in 35:
		await process_frame
		if not output.is_empty() and frame in [1, 3, 6, 11, 16, 24]:
			await RenderingServer.frame_post_draw
			var path := output.path_join("%s_%02d.png" % [r.map_id, frame])
			check(root.get_texture().get_image().save_png(path) == OK, "capture " + path)
	fx._process(0.75)
	check(fx.breath.puffs.is_empty() and fx.breath.multimesh.visible_instance_count == 0, "finished trail retired")
	for tick in 5:
		for j in 64:
			fx.dragon_segment(start, Vector3.RIGHT, 70.0, 0.0, j % 8, 0.0, cam)
		check(fx.breath_left == 0 and fx.breath.puffs.size() <= FX.MAX_BREATH, "burst budget")
		fx._process(1.0 / 60.0)
	check(fx.fire.puffs.is_empty() and fx.smoke.puffs.is_empty(), "other batches remain available")
	fx.clear()
	check(fx.breath.puffs.is_empty() and fx.breath.multimesh.visible_instance_count == 0, "restart clears flames")
	return true
