extends Node
# godot --headless --path . res://tests/tur18/echo.tscn
const STEP := 1.0 / 60.0
const Run := preload("res://game/run.gd")
var checks := 0
var fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	fails += int(not ok)
	print(("PASS " if ok else "FAIL ") + label)


func _run() -> void:
	# Bind the normal inputs without booting the title screen or its music.
	var main = preload("res://game/main.gd").new()
	main._bind_inputs()
	main.add_child(main.interface)
	main.add_child(main.curtain)
	main.free()
	var r := Run.new()
	r.mode = "survival"
	r.map_id = "harbor"
	add_child(r)
	r.set_physics_process(false)
	r.power_ups.auto_spawn = false
	if call("_exercise", r) != true:
		_check(false, "suite aborted")
	get_tree().paused = false
	# Let the audio driver process queued starts and stops before teardown.
	await get_tree().create_timer(0.10, true, false, true).timeout
	for voice in r.find_children("*", "AudioStreamPlayer", true, false):
		voice.stop()
	await get_tree().create_timer(0.10, true, false, true).timeout
	r.queue_free()
	await get_tree().process_frame
	await get_tree().create_timer(0.2, true, false, true).timeout
	print("ECHO_DONE checks=%d fails=%d" % [checks, fails])
	get_tree().quit(1 if fails > 0 else 0)


func _exercise(r: Run) -> bool:
	var e := r.echo_trail
	var start := r.player.position
	var key := InputEventKey.new()
	key.keycode = KEY_H
	key.pressed = true
	e.enabled = false
	e.advance(r, 0.5)
	r._input(key)
	_check(e.path.is_empty() and not e.active and e.ghost == null, "disabled costs no history or visuals")
	e.enabled = true
	e.warm(r, start)
	var rig := e.ghost
	e.reset()
	_check(not rig.visible and not e.strip.visible and e.path.is_empty(), "loading warmup cleared")
	for tick in 540:
		r.player.position = start + Vector3.RIGHT * ((tick + 1) * STEP)
		e.advance(r, STEP)
	_check(e.path.size() == 81 and e.path[0].is_equal_approx(start + Vector3.RIGHT)
		and e.path[-1].is_equal_approx(r.player.position), "last eight seconds retained at 10 Hz")
	r._power_up_ended(r.PowerUps.Kind.BULLET_TIME)
	_check(e.offered == 0.0 and not e.strip.visible, "secondwind perk required")
	r.perks.ranks["secondwind"] = 1
	r.mode = "story"
	r._power_up_ended(r.PowerUps.Kind.BULLET_TIME)
	r.mode = "survival"
	r._power_up_ended(r.PowerUps.Kind.SHIELD)
	_check(e.offered == 0.0, "story and unrelated effects cannot offer")
	r.power_ups.timers[r.PowerUps.Kind.BULLET_TIME] = STEP
	r.power_ups.advance(STEP)
	_check(e.offered > 0.0 and e.strip.visible and "Hayalet" in r.feedback, "slow-motion expiry offers the marked route")
	get_tree().paused = true
	r._input(key)
	e.advance(r, 1.0)
	get_tree().paused = false
	key.echo = true
	r._input(key)
	key.echo = false
	r.choosing = true
	r._input(key)
	r.choosing = false
	_check(not e.active and not r.second_wind_used and e.offered == e.WINDOW, "pause, auto-repeat and perk menu ignored")
	r._input(key)
	_check(e.active and rig == e.ghost and rig.visible and r.second_wind_used and not e.activate(r), "H spends this wave once and reuses rig")
	_check(e.ghost.find_children("*", "CollisionObject3D", true, false).is_empty()
		and e.ghost.find_children("*", "MeshInstance3D", true, false).size() > 0, "visible decoy has no collisions")
	var real := r.player.position
	_check(e.goal(start + Vector3.RIGHT * 3, real) == e.ghost.position
		and e.goal(real + Vector3.RIGHT * 30, real) == real
		and e.goal(real + Vector3.RIGHT * 0.5, real) == real, "lure is local and never overrides player contact")
	var actor = r._create_fighter(false)
	actor.position = start + Vector3.RIGHT * 3.0
	r.enemies.append(actor)
	var previous = r.world
	r.world = null
	r._move_enemies(STEP)
	r.world = previous
	_check(actor.separation_heading.x < 0.0, "nearby walker steers toward decoy opposite player")
	for tick in 240:
		e.advance(r, STEP)
	_check(e.ghost.position.is_equal_approx(start + Vector3.RIGHT * 5.0) and r.player.position == real, "replayed midpoint leaves player untouched")
	for tick in 240:
		e.advance(r, STEP)
	_check(not e.active and not e.strip.visible and not e.ghost.visible and r.second_wind_used, "playback expires at eight seconds")
	r._prepare_wave()
	_check(not r.second_wind_used and e.path.is_empty(), "next wave restores the charge")
	for tick in 30:
		e.advance(r, STEP)
	e.offer(r)
	e.advance(r, 5.1)
	_check(not e.activate(r) and not e.strip.visible and not r.second_wind_used, "declined offer is free")
	for tick in 30:
		e.advance(r, STEP)
	e.offer(r)
	r.second_wind_used = true
	_check(not e.activate(r), "spent revive cannot be reused during offer")
	e.advance(r, STEP)
	_check(not e.strip.visible and not e.active, "spent charge cancels offer")
	return true
