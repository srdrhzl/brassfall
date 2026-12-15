extends Node
## Run with isolated APPDATA and --headless --audio-driver Dummy res://tests/tur19/grove.tscn.
const Menu := preload("res://game/main.gd")
const Run := preload("res://game/run.gd")
const START := Vector3(6, 0, 1)
var checks := 0
var failures := 0


func _ready() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)


func _run() -> void:
	var menu := Menu.new()
	menu.map_id = "grove"
	add_child(menu)
	await get_tree().process_frame
	check(await _scenario(menu), "grove scenario completed")
	menu._remove_run()
	menu.queue_free()
	await get_tree().process_frame
	await get_tree().create_timer(0.35).timeout
	print("GROVE_DONE checks=%d fails=%d" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _scenario(menu: Menu) -> bool:
	check(menu.map_cards.has("grove") and menu.map_cards.has("frost"), "both arenas selectable")
	if not menu.map_cards.has("grove"):
		return false
	menu.map_id = "grove"
	menu._show_backdrop("grove")
	check(menu.backdrop_id == "grove" and menu.backdrop.has_node("LostGuardian"), "bounded preview")
	check(menu.backdrop_camera.is_current(), "preview camera active")
	check(not menu.backdrop.find_children("*", "MeshInstance3D", true, false).is_empty(), "preview contains 3D geometry")
	var aspect := get_window().content_scale_aspect
	menu.settings.quality = 1
	menu.settings.weather = true
	menu.start_wave = 1
	menu._start()
	var r := menu.run as Run
	r.set_physics_process(false)
	r.set_process(false)
	check(r.map_info.id == "grove" and r.map_info.name == "Yitik Muhafız", "grove selected by ID")
	check(r.world == null and r.wagon == null and not r.frost, "independent bounded arena")
	check(r.has_node("LostGuardian/Sentinel/SlumberingWarden"), "modeled guardian present")
	check(r.has_node("LostGuardian/SunkenAbbey"), "modeled abbey present")
	check(r.player.position.is_equal_approx(START), "player starts on the trail")
	check(r.camera.is_current() and r.camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "run camera owns the view")
	check(_framed(r), "player visible immediately")
	var screen := get_viewport().get_visible_rect()
	check(screen.has_point(r.camera.unproject_position(Vector3(0, 4, -13))), "opening view includes the guardian")
	check(screen.has_point(r.camera.unproject_position(Vector3(11, 3, -5.5))), "opening view includes the arch")
	check(_bounds(r), "movement scenario completed")
	check(_approaches(r), "entry scenario completed")
	menu._remove_run()
	await get_tree().process_frame
	check(get_window().content_scale_aspect == aspect, "leaving the arena restores viewport aspect")
	menu.settings.quality = 0
	menu.settings.weather = false
	menu.evacuation = true
	menu._start()
	check(menu.run.map_info.id == "grove" and menu.run.player.position.is_equal_approx(START), "low quality restart preserves spawn")
	check(menu.run.field_events.gust == null, "weather opt-out keeps particle gusts disabled")
	check(menu.run.evacuation and menu.run.can_reach_pickup(menu.run.evac.target), "first rescue objective reachable")
	check(menu.run.evac._landing_clear(menu.run, Vector3(0, 0, 6)), "helicopter fits in the meadow")
	check(not menu.run.evac._landing_clear(menu.run, Vector3(0, 0, -1)), "tail cannot extend behind the ruins")
	menu._remove_run()
	await get_tree().process_frame
	menu.mode = "story"
	menu._start()
	check(menu.run.map_info.id == "classic" and not menu.run.evacuation, "survival selection leaves campaign intact")
	return true


func _bounds(r: Run) -> bool:
	for x in [-36.0, 36.0]:
		for z in [-3.0, 15.0]:
			var corner := Vector3(x, 0, z)
			r._move_in_arena(r.player, corner * 10.0, 0.5)
			check(r.player.position.is_equal_approx(corner), "player stops at %s" % corner)
			check(r._creature_step(START, corner * 3.0).is_equal_approx(corner), "creature stops at %s" % corner)
			check(r.can_reach_pickup(corner.lerp(START, 0.02)), "pickup inside %s" % corner)
			check(not r.can_reach_pickup(corner + Vector3.RIGHT * signf(x) * 0.1), "no pickup behind the lateral boundary")
			check(not r.can_reach_pickup(corner + Vector3.BACK * signf(z) * 0.1), "no pickup past the depth boundary")
			r._move_in_arena(r.player, START - corner, 0.5)
			check(r.has_node("LostGuardian/Sentinel/SlumberingWarden"), "modeled guardian present")
	check(r.has_node("LostGuardian/SunkenAbbey"), "modeled abbey present")
	check(r.player.position.is_equal_approx(START), "player can leave the corner")
	return true


func _framed(r: Run) -> bool:
	var rect := get_viewport().get_visible_rect()
	for p: Vector3 in [r.player.position, r.player.position + Vector3.UP * 1.8]:
		if r.camera.is_position_behind(p) or not rect.has_point(r.camera.unproject_position(p)):
			return false
	return true


func _entries(r: Run) -> bool:
	var rect := get_viewport().get_visible_rect()
	var left := false
	var right := false
	for i in 32:
		var p := r._offscreen_point()
		if not p.is_finite() or p.y != 0.0 or absf(p.x) > 90.0 or p.z < -3.0 or p.z > 15.0:
			return false
		if rect.has_point(r.camera.unproject_position(p)) or rect.has_point(r.camera.unproject_position(p + Vector3.UP * 1.8)):
			return false
		left = left or p.x < r.player.position.x
		right = right or p.x > r.player.position.x
	# Wide displays may have only one usable approach when standing at the edge.
	return absf(r.player.position.x) >= 36.0 or (left and right)


func _approaches(r: Run) -> bool:
	r.random.seed = 3827
	for notches in [0.0, -100.0, 200.0]:
		r._zoom_by(notches)
		for p: Vector3 in [START, Vector3(-36, 0, -3), Vector3(36, 0, 15)]:
			r.player.position = p
			r.player.reset_physics_interpolation()
			r._follow_camera(2.0)
			check(_framed(r), "player framed at %s size %.2f" % [p, r.camera.size])
			check(_entries(r), "offscreen approaches at %s size %.2f" % [p, r.camera.size])
	r.player.position = START
	r.player.reset_physics_interpolation()
	r.zoom_level = 1.0
	r._follow_camera(2.0)
	r._spawn_enemy()
	check(r.enemies.size() == 1 and r.wave_spawned == 1, "first walker counted")
	r._follow_camera(3.0)
	check(is_zero_approx(r.grove_opening) and _framed(r), "camera centers on play as the wave starts")
	var walker := r.enemies[0]
	var entry := walker.position
	for i in 30:
		r._move_enemies(1.0 / 60.0)
	check(walker.position.distance_to(START) < entry.distance_to(START), "walker closes the distance")
	walker.position = Vector3(-50, 0, 7)
	r._move_in_arena(walker, Vector3(1, 0, 0), 0.4)
	check(walker.position.is_equal_approx(Vector3(-49, 0, 7)), "offscreen arrivals walk in without teleporting")
	if not r.pack_kinds.is_empty():
		check(r._spawn_pack(), "animal pack spawns")
		for creature in r.creatures.living:
			var at: Vector3 = creature.position
			check(absf(at.x) <= 90.0 and at.z >= -3.0 and at.z <= 15.0, "animal pack inside approach corridor")
	return true
