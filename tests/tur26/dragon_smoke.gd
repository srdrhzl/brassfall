extends SceneTree
## Run with --headless --fixed-fps 60 --script res://tests/tur26/dragon_smoke.gd
const Run := preload("res://game/run.gd")
const Menu := preload("res://game/main.gd")
const FX := preload("res://game/rocket_fx.gd")
const Power := preload("res://game/power_ups.gd")
var checks := 0
var failures := 0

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
	for id in preload("res://game/world_maps.gd").ids():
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
	print("DRAGON26_SMOKE checks=%d fails=%d" % [checks, failures])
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
	check(dragon.dragon and dragon.tracer != null, "dragon tracer attached")
	check((dragon.tracer.streak.material_override as ShaderMaterial).shader.resource_path == "res://game/dragon_trail.gdshader", "dragon trail shader")
	check(plain.speed == dragon.speed and plain.direction == dragon.direction, "flight unchanged")
	r._advance_projectile(dragon, 0.25 / dragon.speed)
	var count := fx.breath.puffs.size()
	check(count > 1 and count <= FX.BREATH_BUDGET and dragon.burst_distance < 0.0, "bounded muzzle burst")
	check(fx.breath.puffs.any(func(p): return p.ember and p.velocity.x > 0), "sparks advance")
	r._advance_projectile(dragon, 0.1 / dragon.speed)
	check(fx.breath.puffs.size() == count, "burst happens once")
	fx._process(1.0)
	check(fx.breath.puffs.is_empty() and fx.breath.multimesh.visible_instance_count == 0, "burst expires")
	r._finish_tracer(dragon)
	return true
