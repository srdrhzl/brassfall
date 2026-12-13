extends Node
# godot --headless --path . res://tests/tur18/controls.tscn
# Drive the actual simulation at 60 Hz, independent of rendering and wall time.

const STEP := 1.0 / 60.0
var checks := 0
var fails := 0

class ObservedRun extends "res://game/run.gd":
	var scans := 0
	var landing := Vector3.INF

	func _shot_interval(origin: Vector3, direction: Vector3, enemy: Fighter) -> Vector3:
		scans += 1
		return super._shot_interval(origin, direction, enemy)

	func _detonate_grenade(at: Vector3, node: Node3D) -> void:
		landing = at
		node.queue_free()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	fails += int(not ok)
	print(("PASS " if ok else "FAIL ") + label)


func _run() -> void:
	var main = preload("res://game/main.gd").new()
	add_child(main)
	await get_tree().process_frame
	main._clear_page()
	main._free_backdrop()
	main.screen = "run"
	var r := ObservedRun.new()
	r.mode = "survival"
	r.map_id = "harbor"
	add_child(r)
	r.set_physics_process(false)
	r.power_ups.auto_spawn = false
	r.random.seed = 15
	# A script error inside one case must also fail the suite.
	for test: String in ["_preview", "_accuracy", "_range", "_rate"]:
		if call(test, r) != true:
			_check(false, test + " aborted")
	Input.action_release("fire")
	await preload("res://tests/tur18/teardown.gd").silence(self)
	r.queue_free()
	main.queue_free()
	await get_tree().process_frame
	# Give the dummy audio thread time to retire the burst voices on shutdown.
	await get_tree().create_timer(0.2, true, false, true).timeout
	print("CONTROLS_DONE checks=%d fails=%d" % [checks, fails])
	get_tree().quit(1 if fails > 0 else 0)


func _preview(r: ObservedRun) -> bool:
	r.wave = 30
	r._prepare_wave()
	for i in 70:
		r._spawn_enemy()
	r.aiming_at_cursor = true
	r.scans = 0
	for i in 3:
		r._process_weapon(STEP)
	_check(r.enemies.size() == 70 and r.scans == 0 and not r.rocket_fx.preview.visible,
		"hidden preview / 70 enemies / three ticks: %d extra intersections" % r.scans)
	r.has_launcher = true
	r.ammo[r.Loadout.ROCKET] = 1
	r._set_weapon(2)
	r._process_weapon(STEP)
	_check(r.rocket_fx.preview.visible and r.scans > 0, "active preview still checks targets")
	r.scans = 0
	r.reload_delay = 0.5
	r._process_weapon(STEP)
	_check(not r.rocket_fx.preview.visible and r.scans == 0, "reload hides preview and skips target scan")
	r.reload_delay = 0.0
	for enemy in r.enemies:
		enemy.queue_free()
	r.enemies.clear()
	r.aiming_at_cursor = false
	return true


func _splash(r: ObservedRun, center: Vector3) -> void:
	r.weapon_target = center
	r.ammo[r.loadout] = 1
	r._fire()
	var shot = r.projectiles.pop_back()
	shot.position = center
	r._detonate_rocket(shot)


func _accuracy(r: ObservedRun) -> bool:
	var center := r.player.position + Vector3.FORWARD * 10.0
	for i in 2:
		var enemy := r._create_fighter(false)
		enemy.position = center + Vector3.RIGHT * (0.5 + i)
		r.enemies.append(enemy)
	_splash(r, center)
	_check(r.shots_fired == 1 and r.hits_landed == 1 and r.kill_count == 2, "two victims count as one successful action")
	var before := r.hits_landed
	_splash(r, center)
	_check(r.shots_fired == 2 and r.hits_landed == before, "empty area adds no hit")
	var dog = r.creatures.spawn(&"dog", center + Vector3.LEFT, Vector3.RIGHT)
	before = r.hits_landed
	_splash(r, center)
	_check(dog != null and r.shots_fired == 3 and r.hits_landed == before + 1 and r.kill_count == 3, "animal-only splash adds one hit")
	return true


func _range(r: ObservedRun) -> bool:
	r._take_rifle(r.CarrierGear.Kind.M4A1)
	r.weapon_target = r.player.position + Vector3.FORWARD * 22.0
	var short_target := r._grenade_aim_point()
	_check(absf((short_target - r.player.position).slide(Vector3.UP).length() - r.GRENADE_RANGE) < 0.01,
		"short mode retains its original limit")
	r._fire_t40()
	for i in 90:
		r._process_t40(STEP)
	var miss := (r.landing - r.weapon_target).slide(Vector3.UP).length()
	_check(r.landing.is_finite() and miss < 0.8, "long mode reaches the 22-unit target (error %.2f)" % miss)
	return true


func _rate(r: ObservedRun) -> bool:
	r._take_rifle(r.CarrierGear.Kind.UZI)
	for fast in [false, true]:
		r.perks.ranks["fastshot"] = int(fast)
		r.fire_delay = 0.0
		var before := r.shots_fired
		Input.action_press("fire")
		for tick in 60:
			# Measure cadence without reload time.
			r.ammo[r.loadout] = r._capacity(r.loadout)
			r._process_weapon(STEP)
		Input.action_release("fire")
		var count := r.shots_fired - before
		var expected := float(r.RATE_FACTOR[r.loadout]) * (2.0 if fast else 1.0) / float(r.SHOT_INTERVALS[1])
		_check(absf(count - expected) < 1.0, "fastshot=%s actual=%d expected=%.2f" % [fast, count, expected])
	var at_release := r.shots_fired
	for i in 60:
		r._process_weapon(STEP)
	_check(r.shots_fired == at_release, "release stops all actions")
	Input.action_press("fire")
	r._process_weapon(STEP)
	_check(r.shots_fired == at_release + 1, "first tick after idle has no accumulated burst")
	r.ammo[r.loadout] = 1
	r.fire_delay = 0.0001
	r._process_weapon(STEP)
	_check(r.ammo[r.loadout] == 0 and r.shots_fired == at_release + 2, "catch-up respects the last available action")
	Input.action_release("fire")
	return true
