extends Node
## Run with local game assets and an isolated APPDATA profile:
## godot --headless --path . res://tests/tur18/waves.tscn

const Main := preload("res://game/main.gd")
const Run := preload("res://game/run.gd")
const Power := preload("res://game/power_ups.gd")
const Survival := preload("res://game/survival.gd")

class ErrorLog extends Logger:
	var failed := false

	func _log_error(_function: String, _file: String, _line: int, _code: String,
			_rationale: String, _editor: bool, kind: int, _trace: Array[ScriptBacktrace]) -> void:
		if kind != Logger.ERROR_TYPE_WARNING:
			failed = true

var checks := 0
var fails := 0
var error_log := ErrorLog.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.add_logger(error_log)
	get_tree().create_timer(75.0, true, false, true).timeout.connect(func():
		push_error("WAVES_TIMEOUT")
		get_tree().quit(2))
	call_deferred("_run")


func _check(ok: bool, name_of_check: String) -> void:
	checks += 1
	if not ok:
		fails += 1
	print(("PASS " if ok else "FAIL ") + name_of_check)


func _run() -> void:
	var main := Main.new()
	add_child(main)
	main.mode = "survival"
	main.map_id = "classic"
	main._start()
	var r := main.run as Run
	r.set_physics_process(false)
	r.power_ups.auto_spawn = false
	r.random.seed = 33
	_check(r.props.props.size() >= 1, "Liman Kampi places props after the player")
	await _schedules(r)
	_pickups(r)
	_revival(r)
	var stale := r._create_fighter(false)
	r.burning[stale] = [2.0, 0.0, 5.0]
	r.poisoned[stale] = [1.0, 0.0, 0.1]
	r.plagued[stale] = [0.0, 0.1]
	stale.free()
	r.perks.ranks.plague = 1
	r._process_burning(0.016)
	r._tend_poison(0.016)
	r._tend_plague(0.016)
	r.perks.ranks.erase("plague")
	_check(r.burning.is_empty() and r.poisoned.is_empty() and r.plagued.is_empty(),
		"despawned actors leave all timed damage lists without invalid casts")
	await _cards(r)
	r.power_ups._activate(Power.Kind.BULLET_TIME)
	r.power_ups.advance(0.4)
	_check(is_equal_approx(AudioServer.playback_speed_scale, Power.SLOW_PITCH), "bullet time active")
	main._pause()
	main._remove_run()
	main._home()
	await get_tree().process_frame
	_check(is_equal_approx(AudioServer.playback_speed_scale, 1.0), "pitch restored on pause-to-home")

	# Use a failed story run to exercise the same result screen without writing a score.
	main.mode = "story"
	main._start()
	await get_tree().process_frame
	main._finish(false, 100, 1)
	await get_tree().create_timer(0.10).timeout
	var result: WeakRef = weakref(main.page)
	main._home()
	for i in 6:
		await get_tree().process_frame
	_check(result.get_ref() == null and main.screen == "home", "left results during score count-up")
	main.queue_free()
	# Let queued deletes and the dummy audio driver's final mixes drain.
	await get_tree().create_timer(0.20, true, false, true).timeout
	OS.remove_logger(error_log)
	_check(not error_log.failed, "no runtime errors including deleted UI/tween targets")
	print("WAVES_DONE checks=%d fails=%d" % [checks, fails])
	get_tree().quit(1 if fails > 0 else 0)


func _schedules(r: Run) -> void:
	for w in [2, 3, 4, 5]:
		r.wave = w
		r._prepare_wave()
		r.wave_delay = 0.0
		for i in 3600:
			r._process_wave(1.0 / 60.0)
		_check(r.wave_spawned == Survival.quota(w), "walker quota wave %d" % w)
		_check(r.packs_spawned == (1 if w < 4 else 2) and r.creatures.alive_count() > 0,
			"wave %d packs=%d at 60 s" % [w, r.packs_spawned])
		for enemy in r.enemies:
			enemy.queue_free()
		r.enemies.clear()
		r.creatures.clear_all()
		await get_tree().process_frame
	r.creatures.spawn(&"dog", r.player.position + Vector3.RIGHT * 40.0, Vector3.LEFT)
	r.hud_clock = 0.0
	r._process_wave(1.0 / 60.0)
	r._update_hud()
	_check(r.wave == 5 and r.counter_hud.text.begins_with("KALAN 1 ") and r.hunt_arrow.visible,
		"last offscreen animal counts, guides and keeps wave open")
	for i in 14:
		r.creatures.spawn(&"dog", r.player.position + Vector3.LEFT * 8.0, Vector3.RIGHT)
	r.wave = 2
	r._prepare_wave()
	r.wave_spawned = r.wave_quota
	r.wave_delay = 0.0
	r._process_wave(60.0)
	_check(r.creatures.alive_count() == 16 and r.packs_spawned == 1, "one animal slot cannot overflow")
	r.wave = 3
	r._prepare_wave()
	r.wave_spawned = r.wave_quota
	r.wave_delay = 0.0
	r._process_wave(60.0)
	_check(r.packs_spawned == 0 and r.creatures.alive_count() == 16, "full cap defers pack")
	r.creatures.clear_all()
	r._process_wave(1.0 / 60.0)
	_check(r.wave == 3 and r.packs_spawned == 1 and r.creatures.alive_count() > 0, "pending pack resumes")
	r.creatures.clear_all()
	r._process_wave(1.0 / 60.0)
	_check(r.wave == 4, "wave advances after both quotas are clear")
	r.wave_delay = 999.0


func _pickups(r: Run) -> void:
	var start := r.player.position
	var north := maxf(-r.ARENA.y, r.projectile_surfaces.shore_z) + 0.5
	r.random.seed = 151
	var invalid := 0
	for edge in [Vector3(51.5, 0, 0), Vector3(-51.5, 0, 0), Vector3(0, 0, north), Vector3(0, 0, 35.5)]:
		r.player.position = edge
		for i in 100:
			var point: Vector3 = r.power_ups._spawn_point()
			if absf(point.x) > 51.5 or point.z < north or point.z > 35.5:
				invalid += 1
	_check(invalid == 0, "400 boundary pickups in bounds, invalid=%d" % invalid)
	r.player.position = start
	_check(r.wagon == null or not r.can_reach_pickup(r.wagon.position), "pickup rejects wagon")


func _revival(r: Run) -> void:
	r.player.hp = 1
	r.perks.ranks["secondwind"] = 1
	r._damage_player(10)
	_check(r.player.hp == 35 and r.revival_left == 2.0, "second wind restores health")
	r.fire_fx._spill(r.player.global_position, 3.0, 5.0)
	r._process_burning(1.0 / 60.0)
	for i in 119:
		r._physics_process(1.0 / 60.0)
	r._damage_player(10)
	_check(r.player.hp == 35 and r.revival_left > 0.0, "no melee or fire damage within revival")
	for i in 2:
		r._physics_process(1.0 / 60.0)
	r.fire_sting = 0.0
	r._process_burning(1.0 / 60.0)
	_check(r.player.hp == 29 and r.immunity == 0.0, "fire returns without granting hit immunity")
	r._damage_player(6)
	_check(r.player.hp == 23, "contact damage immediately after fire")
	r.perks.ranks.clear()


func _cards(r: Run) -> void:
	r.perks.level = 2
	r.perks.pending = 1
	r.perk_picker.rng.seed = 121
	var first: Array[String] = []
	var distinct := false
	for i in 7:
		r._open_perks()
		if i == 0:
			first.assign(r.perk_picker.offer)
		elif first != r.perk_picker.offer:
			distinct = true
		r.perk_picker.close()
		await r.perk_picker.closed
	_check(not distinct and r.perks.pending == 1 and r.perks.shown.size() == 3,
		"seven open-close cycles preserve one offer")
	r.perks.take(first[0])
	r.perks.gain(r.perks.need(2))
	var fresh := r.perks.offer(r.random)
	_check(fresh != first and r.perks.pending == 1, "next choice gets a fresh offer")
