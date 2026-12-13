extends Node
## godot --headless --path . res://tests/tur18/pulse.tscn
var failures := 0
var checks := 0
var game
var run


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_test")


func _check(ok: bool, message: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ") + message)
	if not ok:
		failures += 1


func _prepare(wave: int) -> void:
	run.wave = wave
	run._prepare_wave()
	run.wave_delay = 0.0
	run.wave_clock = 60.0
	run.wave_spawned = run.wave_quota
	run.packs_spawned = run.Survival.animal_packs(wave)


func _fallen(index: int, crawl := false):
	var enemy = run._create_fighter(false)
	enemy.position = run.player.position + Vector3(3.0 + index, 0.0, -2.0)
	if crawl:
		enemy.missing_leg = -1
		enemy.crawling = true
		enemy.crawl_applied = true
		enemy.zombie_rig.set_limb_lost(&"left_leg")
		enemy.zombie_rig.locomote(&"crawl", 0.12, 0.5)
	run.enemies.append(enemy)
	run._kill(enemy, Vector3.BACK)
	# Advance the manually sampled clip to the ground for deterministic tests.
	var anim: AnimationPlayer = enemy.zombie_rig.animation
	if anim.is_playing():
		anim.seek(anim.current_animation_length, true)
	return enemy


func _test() -> void:
	game = preload("res://game/main.gd").new()
	add_child(game)
	game.mode = "survival"
	game.map_id = "harbor"
	await get_tree().process_frame
	game._start()
	run = game.run
	run.set_physics_process(false)
	run.power_ups.auto_spawn = false
	var pulse = run.second_pulse
	pulse.enabled = true
	run.mode = "story"
	run.wave = 10
	_check(not pulse.expected(run), "Story remains unaffected")
	run.mode = "survival"
	run.wave = 9
	_check(not pulse.expected(run), "Ordinary survival wave")
	run.wave = 10
	pulse.enabled = false
	_check(not pulse.expected(run), "Opt out")
	pulse.enabled = true
	_prepare(10)
	var fallen := []
	for i in 6:
		fallen.append(_fallen(i, i == 5))
	var markers := {}
	for unit in fallen:
		markers[unit] = unit.global_position
	var score_before: int = run.score
	run._process_wave(1.0 / 60.0)
	_check(pulse.active and pulse.remaining == 3 and run.enemies.is_empty(), "Wave 10 reserves three, with no instant attackers")
	_check(run.hud_fx.banner_title.text == "İKİNCİ NABIZ", "HUD announces the warning")
	_check(pulse._sound.playing and pulse._sound.stream.get_length() > 0.45, "First heartbeat")
	var reserved = pulse._bodies[-2]
	var player: AnimationPlayer = reserved.body._native_motion.animation
	var last_frame: float = player.current_animation_position
	for tick in 60:
		run._process_wave(1.0 / 60.0)
	_check(run.enemies.is_empty() and pulse.active and run.score == score_before, "No wave reward during first beat")
	for tick in 48:
		run._process_wave(1.0 / 60.0)
	_check(pulse._sound.pitch_scale < 0.99 and player.current_animation_position < last_frame, "Second beat reverses the actual pose")
	for tick in 105:
		run._process_wave(1.0 / 60.0)
	_check(run.enemies.size() == 3 and not pulse.active and pulse.remaining == 0, "Three actual actors resumed")
	_check(not pulse.expected(run) and run.wave_spawned == run.wave_quota and run.score == score_before, "Single trigger, spawn quota and rewards unchanged")
	for enemy in run.enemies:
		_check(markers.has(enemy) and enemy.global_position.is_equal_approx(markers[enemy]), "Same body and location")
		_check(enemy.get_parent() == run and enemy.hp > 0 and enemy.attack_cooldown > 0.0 and not enemy.zombie_rig.dead, "Actor alive with warning grace")
	_check(run.enemies.has(fallen[-1]) and fallen[-1].crawling and fallen[-1].missing_leg == -1, "Crawling pose and limb loss preserved")
	await get_tree().process_frame
	_check(run.corpses.size() == 3, "No duplicate remains under revived actors")
	run._move_enemies(1.0 / 60.0)
	for enemy in run.enemies.duplicate():
		run._kill(enemy, Vector3.BACK)
	run._process_wave(1.0 / 60.0)
	_check(run.wave == 11 and not pulse.active, "Re-killing the group advances exactly once")
	_prepare(20)
	run._process_wave(1.0 / 60.0)
	_check(run.wave == 21 and not pulse.active, "No retained corpses cannot block wave clear")
	_prepare(30)
	for i in 6:
		_fallen(i)
	run._process_wave(1.0 / 60.0)
	_check(pulse.remaining == 5 and not run.ended, "Final wave waits for at most five")
	for slot in pulse._bodies:
		slot.body.queue_free()
	run._process_wave(0.20)
	_check(not pulse.active and pulse.remaining == 0, "Lost rigs release the event")
	game._remove_run()
	game.queue_free()
	await get_tree().process_frame
	# Let the dummy audio driver release playbacks from the final test.
	await get_tree().create_timer(0.4).timeout
	print("PULSE_DONE checks=%d failures=%d" % [checks, failures])
	get_tree().quit(1 if failures else 0)
