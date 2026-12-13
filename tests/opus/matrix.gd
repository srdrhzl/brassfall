extends Node
# Round 14: Matrix bullet time (rounds crawl with a slug and rings of air), every power-up once
# per stage in order, perk offers that bring every perk round, and smaller perk cards.
const PowerUps := preload("res://game/power_ups.gd")
const Perks := preload("res://game/perks.gd")
var main
var r
var out := ""
var clock := 0.0
var started := false
var walk_to := Vector3.INF
var fails := 0
var events := {}
var stills := {1.7: "ar_1", 2.1: "ar_2", 2.5: "ar_3", 2.9: "ar_4", 5.3: "shotgun_1", 5.7: "shotgun_2", 6.2: "shotgun_3", 13.6: "cards"}
var traveled_at := {}
var seen_order: Array[int] = []
var second_order: Array[int] = []
var ordering := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -1000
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
	main.map_id = "dust"
	main._start()
	r = main.run
	r.wave_delay = 999.0
	r.zoom_level = 0.75
	check(r.power_ups.queue == [0, 1, 2, 3, 4], "a new stage queues all five power-ups in order (%s)" % str(r.power_ups.queue))
	r.power_ups.auto_spawn = false
	_crowd(9, 9.0, 13.0)
	started = true

func _crowd(count: int, near: float, far: float) -> void:
	for i in count:
		var angle := -PI * 0.5 + (i - count * 0.5) * 0.22
		_walker(r.player.position + Vector3(cos(angle), 0, sin(angle)) * randf_range(near, far))

func _walker(at: Vector3):
	var enemy = r._create_fighter(false)
	enemy.position = at
	enemy.gait = randf() * TAU
	enemy.pace = 0.5
	var offset: Vector3 = r.player.position - enemy.position
	enemy.rotation.y = atan2(-offset.x, -offset.z)
	r.enemies.append(enemy)
	r.wave_spawned += 1
	return enemy

func _once(name: String, when: float) -> bool:
	if clock >= when and not events.has(name):
		events[name] = true
		return true
	return false

func _nearest() -> Vector3:
	var best: Vector3 = Vector3(0, 0, -6) + r.player.position
	var reach := INF
	for e in r.enemies:
		var d: float = e.position.distance_to(r.player.position)
		if d < reach:
			reach = d
			best = e.position
	return best + Vector3.UP * 1.1

func _process(delta: float) -> void:
	if not started:
		return
	clock += delta
	r.player.hp = 100
	# Bullet time with the rifle.
	if _once("slow_token", 0.3):
		r._set_weapon(1)
		r.power_ups.spawn(PowerUps.Kind.BULLET_TIME, r.player.position + Vector3(1.4, 0, 0.6))
		walk_to = r.player.position + Vector3(1.4, 0, 0.6)
	if _once("fire_ar", 1.4):
		check(r.power_ups.active(PowerUps.Kind.BULLET_TIME), "bullet time starts on pickup")
		Input.action_press("fire")
	if _once("measure_a", 1.9):
		for p in r.projectiles:
			traveled_at[p] = p.traveled
	if _once("measure_b", 2.15):
		var fastest := 0.0
		for p in traveled_at.keys():
			if r.projectiles.has(p):
				fastest = maxf(fastest, (p.traveled - traveled_at[p]) / 0.25)
		check(traveled_at.size() > 0 and fastest > 1.0 and fastest < PowerUps.BULLET_SLOW_SPEED * 1.25, "rounds crawl in bullet time (%.1f m/s, %d tracked)" % [fastest, traveled_at.size()])
		check(r.power_ups.slugs.size() > 0, "each round shows a slug (%d)" % r.power_ups.slugs.size())
		check(r.power_ups.ripples.size() > 0, "slugs push rings of air (%d)" % r.power_ups.ripples.size())
		check(AudioServer.playback_speed_scale < 0.8, "sound drops in pitch (%.2f)" % AudioServer.playback_speed_scale)
		check(r.power_ups.grade.visible, "the world is graded green")
		check(absf(r.power_ups.enemy_time() - PowerUps.SLOW) < 0.001, "the infected slow down")
	if _once("stop_ar", 3.1):
		Input.action_release("fire")
	if _once("end_slow", 3.4):
		r.power_ups.timers[PowerUps.Kind.BULLET_TIME] = 0.0
		r.power_ups._ended(PowerUps.Kind.BULLET_TIME)
	if _once("after_slow", 4.1):
		check(r.power_ups.slow_blend == 0.0 and r.power_ups.slugs.is_empty(), "bullet time eases out and slugs clear")
		check(absf(AudioServer.playback_speed_scale - 1.0) < 0.001, "sound pitch is back")
		check(not r.power_ups.grade.visible, "grade is off")
		_crowd(6, 8.0, 11.0)
	# Bullet time with the shotgun: a fan of crawling pellets.
	if _once("shotgun", 4.3):
		r._set_weapon(0)
		r.power_ups._activate(PowerUps.Kind.BULLET_TIME)
	if _once("fire_sg", 4.9):
		Input.action_press("fire")
	if _once("stop_sg", 6.4):
		Input.action_release("fire")
	if _once("end_sg", 6.8):
		r.power_ups.timers[PowerUps.Kind.BULLET_TIME] = 0.0
		r.power_ups._ended(PowerUps.Kind.BULLET_TIME)
	# Stage order: tokens come one by one in the fixed order, five and no more.
	if _once("order", 7.6):
		r.power_ups.clear()
		_crowd(4, 12.0, 14.0)
		r.power_ups.begin_stage()
		r.power_ups.auto_spawn = true
		ordering = 1
	if ordering > 0 and not get_tree().paused:
		for entry in r.power_ups.tokens:
			(seen_order if ordering == 1 else second_order).append(int(entry.kind))
		if not r.power_ups.tokens.is_empty():
			r.power_ups.clear()
		r.power_ups.spawn_clock = r.power_ups.next_spawn
	if _once("order_check", 9.0):
		check(seen_order == [0, 1, 2, 3, 4], "one stage brings each power-up once, in order (%s)" % str(seen_order))
		check(r.power_ups.queue.is_empty(), "nothing more this stage")
		ordering = 2
		r.wave += 1
		r._prepare_wave()
		r.wave_delay = 999.0
	if _once("order_check2", 10.4):
		check(second_order == [0, 1, 2, 3, 4], "the next wave brings all five again (%s)" % str(second_order))
		ordering = 0
		r.power_ups.auto_spawn = false
	# Perk offers come round every perk before any repeats.
	if _once("perk_rotation", 10.6):
		var perks := Perks.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var seen := {}
		var repeats := 0
		var offers := floori(Perks.PERKS.size() / 3.0)
		for i in offers:
			for id in perks.offer(rng):
				if seen.has(id):
					repeats += 1
				seen[id] = true
		check(repeats == 0, "no perk repeats before all have come (%d repeats in %d offers)" % [repeats, offers])
		for id in perks.offer(rng):
			seen[id] = true
		check(seen.size() == Perks.PERKS.size(), "all %d perks shown within %d offers (%d)" % [Perks.PERKS.size(), offers + 1, seen.size()])
	# Smaller perk cards.
	if _once("cards", 12.6):
		r.perks.pending = 1
		r._open_perks()
	if _once("cards_check", 13.4):
		check(r.perk_picker.fit <= PerkPickerScale.value + 0.001, "perk cards show smaller (fit %.2f)" % r.perk_picker.fit)
		var card: Control = r.perk_picker.cards[0]
		print("MX card on screen ", card.size * card.scale)
	if walk_to.is_finite():
		var flat: Vector3 = walk_to - r.player.position
		flat.y = 0.0
		if flat.length() < 0.3:
			walk_to = Vector3.INF
		elif not get_tree().paused:
			r.player.position += flat.normalized() * minf(flat.length(), 3.5 * delta)
	if not get_tree().paused:
		get_viewport().warp_mouse(r.camera.unproject_position(_nearest()))
	for moment in stills.keys():
		if clock >= moment and not stills[moment].begins_with("#"):
			var name: String = stills[moment]
			stills[moment] = "#" + name
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out + "/mx_" + name + ".png")
			print("MX still ", name, " slugs ", r.power_ups.slugs.size(), " ripples ", r.power_ups.ripples.size(), " kills ", r.kill_count)
	if clock > 14.0:
		print("MX done fails=", fails, " kills ", r.kill_count)
		get_tree().quit()


class PerkPickerScale:
	const value := 0.78
