extends Node
## godot --headless --fixed-fps 60 --path . res://tests/tur18/flanking.tscn
const Main = preload("res://game/main.gd")
const DT := 1.0 / 60.0
var failed := 0
var checks := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")

func _check(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failed += 1
	print(("PASS " if ok else "FAIL ") + title)

func _run() -> void:
	var complete = await _sample()
	_check(complete == true, "All checks ran to completion")
	print("FLANKING_DONE checks=%d failed=%d" % [checks, failed])
	get_tree().quit(1 if failed else 0)

func _sample() -> bool:
	var menu := Main.new()
	add_child(menu)
	menu.map_id = "harbor"
	menu.mode = "survival"
	menu._start()
	var run = menu.run
	run.set_physics_process(false)
	run.wave = 2
	run._prepare_wave()
	run.random.seed = 19119
	seed(19119)
	var world = run.world
	run.world = null
	run._spawn_enemy()
	var walker = run.enemies[0]
	var here: Vector3 = run.player.position
	var start := here + Vector3.BACK * 8.0
	walker.position = start
	walker.rotation.y = 0.0
	walker.pose_phase = 2
	run.crowd_tactics = false
	run._move_enemies(DT)
	_check(walker.separation_heading.is_equal_approx(Vector3.FORWARD), "Disabled tactics keep the direct approach")
	run.crowd_tactics = true
	run.mode = "story"
	run._move_enemies(DT)
	_check(walker.separation_heading.is_equal_approx(Vector3.FORWARD), "Story routing stays unchanged")
	run.mode = "survival"
	var left := 0
	var right := 0
	for i in 12:
		walker.position = start
		walker.pose_phase = i
		run._move_enemies(DT)
		if walker.separation_heading.x > 0.1:
			right += 1
		if walker.separation_heading.x < -0.1:
			left += 1
	_check(left == 1 and right == 1, "Only two of twelve slots flank, on opposite sides")
	walker.pose_phase = 2
	walker.position = start
	walker.rotation.y = 0.0
	for i in 180:
		run._move_enemies(DT)
	_check(walker.position.distance_to(here) < 7.5 and absf(walker.position.x - here.x) > 0.25, "Flanking advances laterally and closes on the player")
	walker.position = here + Vector3.BACK * 2.8
	run._move_enemies(DT)
	_check(walker.separation_heading.is_equal_approx(Vector3.FORWARD), "Close approach remains direct")
	walker.position = start
	walker.leaper = true
	run._move_enemies(DT)
	_check(walker.separation_heading.is_equal_approx(Vector3.FORWARD), "Leapers retain their approach")
	walker.leaper = false
	walker.pose_phase = 4
	walker.pace = 0.0
	run._spawn_enemy()
	var giant = run.enemies[1]
	run._make_giant(giant)
	var ahead := start + Vector3.FORWARD * 0.46
	giant.position = start
	giant.rotation.y = 0.0
	walker.position = ahead
	run.crowd_tactics = false
	run._move_enemies(DT)
	var normal: float = start.distance_to(giant.position)
	_check(walker.position.is_equal_approx(ahead), "No push with tactics disabled")
	giant.position = start
	run.crowd_tactics = true
	run._move_enemies(DT)
	var push: Vector3 = walker.position - ahead
	_check(giant.position.distance_to(start) > normal and absf(push.x) > 0.001 and push.length() <= 0.091 and absf(push.z) < 0.001, "Moving giant opens a bounded lateral gap")
	walker.position = ahead
	giant.position = start
	run.paralysed[walker] = 2.0
	run._move_enemies(DT)
	_check(walker.position.is_equal_approx(ahead), "Paralysed neighbours stay put")
	run.paralysed.clear()
	walker.position = start + Vector3.BACK * 0.46
	giant.position = start
	run._move_enemies(DT)
	_check(walker.position.is_equal_approx(start + Vector3.BACK * 0.46), "No push behind the giant")
	run.world = world
	await preload("res://tests/tur18/teardown.gd").silence(menu)
	menu.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	return true
