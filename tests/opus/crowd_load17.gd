extends Node
# Round 17: late-wave stutter. A slow frame ran two or three physics ticks and every tick posed
# the crowd and re-aimed the cursor against every infected, so frames got slower still (12 fps
# at wave 30 with 60-70 infected); a carrier's weapon was built in code as it spawned (up to
# 115 ms). Checked here without wall-clock fps, which a busy machine makes meaningless:
# - 70 infected 7-16 m away, every frame made slow on purpose (~3 ticks per frame): poses per
#   rendered frame (round 16: ~100), and the cursor aim worked out once per frame;
# - carriers of every kind spawn without building their gear (templates from the run's load).
var main
var r
var fails := 0
var checks := 0
var frames := 0
var ticks := 0
var posed := 0
var aims := 0
var counting := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = 100000
	call_deferred("go")

func check(ok: bool, what: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func go() -> void:
	main = Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	preload("res://tests/opus/focus_guard.gd").attach(main)
	main.mode = "survival"
	main.map_id = "harbor"
	main._start()
	r = main.run
	r.wave = 30
	r._prepare_wave()
	r.wave_delay = 999.0
	await get_tree().create_timer(1.0).timeout
	# Carriers: every kind, timed as it spawns.
	var Gear = preload("res://game/carrier_gear.gd")
	var worst := 0.0
	for kind in Gear.ORDER:
		r._spawn_enemy()
		var e = r.enemies[-1]
		var t := Time.get_ticks_usec()
		r._arm_carrier(e, kind)
		worst = maxf(worst, (Time.get_ticks_usec() - t) / 1000.0)
		check(e.bonus == kind and is_instance_valid(e.bonus_model), "carrier %d armed" % kind)
	check(worst < 30.0, "arming a carrier takes no weapon build (worst %.1f ms; round 16 up to 115 ms)" % worst)
	for e in r.enemies.duplicate():
		r.enemies.erase(e)
		e.queue_free()
	seed(7)
	for i in 70:
		r._spawn_enemy()
	for e in r.enemies:
		var a := randf() * TAU
		e.position = r.player.position + Vector3(cos(a), 0, sin(a)) * randf_range(7.0, 16.0)
		e.pace = 0.05
		e.sprinter = false
	await get_tree().create_timer(0.5).timeout
	counting = true
	while frames < 120:
		await get_tree().process_frame
	counting = false
	var per_frame := float(posed) / frames
	var steps := float(ticks) / frames
	print("CROWD frames %d ticks %d (%.2f per frame) posed per frame %.1f aims %d" % [frames, ticks, steps, per_frame, aims])
	check(Engine.max_physics_steps_per_frame == 3 and steps > 2.5 and steps <= 3.03, "slow-frame physics bound (%.2f, engine cap %d)" % [steps, Engine.max_physics_steps_per_frame])
	check(per_frame < 60.0, "70 infected are posed ~40 times per slow frame, not ~100 (%.1f)" % per_frame)
	check(aims <= frames + 1, "the cursor aim is worked out once per rendered frame (%d for %d frames)" % [aims, frames])
	print("CROWD_LOAD_DONE checks %d fails=%d" % [checks, fails])
	r.set_physics_process(false)
	await preload("res://tests/tur18/teardown.gd").silence(main)
	main._remove_run()
	main.queue_free()
	for i in 5:
		await get_tree().process_frame
	get_tree().quit(1 if fails > 0 else 0)

var last_aim := -1
func _physics_process(_d: float) -> void:
	if not counting:
		return
	r.player.hp = 100
	r.immunity = 999.0
	ticks += 1
	for e in r.enemies:
		if e.zombie_rig != null and e.pose_elapsed == 0.0:
			posed += 1
	if r.aim_frame != last_aim:
		last_aim = r.aim_frame
		aims += 1

func _process(_d: float) -> void:
	if not counting:
		return
	frames += 1
	OS.delay_msec(45)
