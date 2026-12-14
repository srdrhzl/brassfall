extends Node
## Run with isolated APPDATA and --headless --audio-driver Dummy res://tests/tur19/frost.tscn.
const Menu := preload("res://game/main.gd")
const Run := preload("res://game/run.gd")
const Frost := preload("res://game/frost_wall.gd")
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
	menu.map_id = "frost"
	add_child(menu)
	menu.map_id = "frost"
	menu._show_backdrop("frost")
	check(menu.map_cards.has("frost"), "survival menu offers the wall")
	check(menu.backdrop.has_node("FrostRampart/AncientGuard"), "menu builds the 3D scene")
	check(menu.backdrop_camera.global_basis.z.is_equal_approx(Frost.OFFSET.normalized()), "menu camera angle")
	await get_tree().process_frame
	menu.settings.weather = true
	menu.settings.quality = 1
	menu._start()
	var r := menu.run as Run
	r.set_physics_process(false)
	r.set_process(false)
	check(_exercise(r), "fortress scenario completed")
	menu._remove_run()
	await get_tree().process_frame
	menu.settings.weather = false
	menu._start()
	check(menu.run.has_node("FrostRampart") and menu.run.field_events.gust == null, "weather opt-out preserves the arena")
	menu._remove_run()
	await get_tree().process_frame
	# A saved survival selection must not replace the campaign stage.
	menu.mode = "story"
	menu._start()
	check(not menu.run.has_node("FrostRampart") and menu.run.map_info.id == "classic", "campaign unchanged")
	menu._remove_run()
	menu.queue_free()
	# Let the last dummy audio buffers drain after the run leaves the tree.
	await get_tree().process_frame
	await get_tree().create_timer(0.35).timeout
	print("FROST_DONE checks=%d fails=%d" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _exercise(r: Run) -> bool:
	check(r.map_info.id == "frost" and r.map_info.name == "Ayaz Surları" and r.world == null, "named bounded arena")
	check(r.has_node("FrostRampart/AncientGuard") and r.wagon == null, "fortress replaces coastal scenery")
	check(is_instance_valid(r.field_events.gust), "weather enabled on frost")
	check(r.player.position.is_zero_approx(), "player starts on the central span")
	check(r.camera.projection == Camera3D.PROJECTION_ORTHOGONAL and is_equal_approx(r.camera.size, Frost.SIZE), "default orthographic size")
	check(r.camera.position.is_equal_approx(Frost.FOCUS + Frost.OFFSET), "initial framing")
	var origin := r.camera.unproject_position(Vector3.ZERO)
	var axis := r.camera.unproject_position(Vector3.RIGHT) - origin
	check(axis.x > 0.0 and axis.y < 0.0, "wall rises to the right")
	r.random.seed = 12441
	for side in [-1, 1]:
		var corner := Vector3(Run.FROST_X * side, 0.0, Run.FROST_Z * side)
		r._move_in_arena(r.player, corner * 10.0, 0.5)
		check(r.player.position.is_equal_approx(corner), "player stops at the parapet and end")
		check(r.can_reach_pickup(corner * 0.98), "reachable drop")
		check(not r.can_reach_pickup(Vector3.RIGHT * (Run.FROST_X + 0.1) * side), "reject a drop beyond the gate")
		check(not r.can_reach_pickup(Vector3.BACK * (Run.FROST_Z + 0.1) * side), "reject a drop beyond the parapet")
		check(r._creature_step(Vector3.ZERO, corner * 2.0).is_equal_approx(corner), "animal stays on the walkway")
		r._move_in_arena(r.player, -corner, 0.5)
		check(r.player.position.is_zero_approx(), "player leaves the corner")
	for notches in [0.0, -100.0, 200.0]:
		r._zoom_by(notches)
		for x in [0.0, -Run.FROST_X, Run.FROST_X]:
			r.player.position = Vector3(x, 0, 0)
			r.player.reset_physics_interpolation()
			r._follow_camera(2.0)
			check(_entries(r, x), "offscreen approaches at x=%s size=%.2f" % [x, r.camera.size])
	check(is_equal_approx(r.camera.size, 38.0), "zoom out capped")
	r._zoom_by(-1.0)
	r._follow_camera(2.0)
	check(r.camera.size < 38.0, "zoom responds immediately after cap")
	r.player.position = Vector3.ZERO
	r.player.reset_physics_interpolation()
	r.zoom_level = 1.0
	r.cinema.focus = Vector3.ZERO
	r.cinema.weight = 1.0
	r._follow_camera(2.0)
	check(r.camera.size < Frost.SIZE and r.camera.position.is_equal_approx(Frost.OFFSET), "close-up centres the action")
	r.cinema.weight = 0.0
	r._follow_camera(2.0)
	check(r.camera.position.is_equal_approx(Frost.FOCUS + Frost.OFFSET), "normal framing restored")
	r._spawn_enemy()
	check(r.enemies.size() == 1 and r.wave_spawned == 1, "first walker counted")
	var walker := r.enemies[0]
	var entry := walker.position
	for i in 30:
		r._move_enemies(1.0 / 60.0)
	check(absf(walker.position.x) < absf(entry.x) and absf(walker.position.z) <= Run.FROST_Z + 0.001, "walker advances along the wall")
	walker.position = Vector3(58, 0, 0)
	r._move_in_arena(walker, Vector3(-1, 0, 8), 0.4)
	check(walker.position.is_equal_approx(Vector3(57, 0, Run.FROST_Z)), "arrivals walk in without snapping to the gate")
	if not r.pack_kinds.is_empty():
		check(r._spawn_pack(), "animal pack spawns")
		for creature in r.creatures.living:
			check(absf(creature.position.z) <= Run.FROST_Z + 0.001 and absf(creature.position.x) <= Run.FROST_ENTRY, "pack fits between parapets")
	return true


func _entries(r: Run, x: float) -> bool:
	var rect := get_viewport().get_visible_rect()
	var hero := r.camera.unproject_position(r.player.position)
	if not rect.has_point(hero) or not rect.has_point(r.camera.unproject_position(r.player.position + Vector3.UP * 1.8)):
		return false
	var left := false
	var right := false
	for i in 32:
		var point := r._offscreen_point()
		if not point.is_finite() or point.y != 0.0 or absf(point.x) > Run.FROST_ENTRY or absf(point.z) > Run.FROST_Z:
			return false
		if rect.has_point(r.camera.unproject_position(point)) or absf(point.x - x) < 9.99:
			return false
		left = left or point.x < x
		right = right or point.x > x
	# At a gate, only the opposite approach may be outside the visible frame.
	return x != 0.0 or (left and right)
