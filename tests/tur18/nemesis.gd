extends Node
## godot --headless --path . res://tests/tur18/nemesis.tscn

const Run := preload("res://game/run.gd")
const Nemesis := preload("res://game/nemesis.gd")
const Main := preload("res://game/main.gd")

var path := "user://test_nemesis_%s.json" % Time.get_ticks_usec()
var fails := 0
var checks := 0
var main := Main.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(75.0, true, false, true).timeout.connect(func():
		push_error("NEMESIS_TIMEOUT")
		get_tree().quit(2))
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		fails += 1
	print(("PASS " if ok else "FAIL ") + label)


func _start(enabled: bool) -> Run:
	var r := Run.new()
	r.mode = "survival"
	r.map_id = "harbor"
	r.nemesis_enabled = enabled
	r.nemesis.path = path
	main.run = r
	main.add_child(r)
	r.set_physics_process(false)
	r.power_ups.auto_spawn = false
	return r


func _strike(r: Run, enemy: Run.Fighter) -> void:
	enemy.swing_duration = 1.0
	enemy.swing_time = 1.0
	var contact := r.player.global_position + Vector3.UP
	enemy.swing_hands = PackedVector3Array([contact, contact])
	r._check_enemy_contact(enemy, 0.0, enemy.swing_hands)


func _run() -> void:
	add_child(main)
	main._clear_page()
	main._free_backdrop()
	main.screen = "run"
	var r := _start(true)
	r.wave = 4
	r._prepare_wave()
	r._spawn_enemy()
	r._spawn_enemy()
	_check(r.nemesis.target == null and r.wave_spawned == 2, "empty history preserves ordinary wave")
	var killer: Run.Fighter = r.enemies[1]
	var skin: int = killer.zombie_rig.body_type
	killer.zombie_rig.gait_style = 4
	r.enemies[0].position = r.player.position + Vector3.RIGHT * 0.5
	r.player.hp = 1
	r.perks.pending = 1
	r._perk_chosen("runner")
	r.immunity = 1.0
	_strike(r, killer)
	_check(not r.ended and not FileAccess.file_exists(path), "blocked contact leaves no record")
	r.immunity = 0.0
	_strike(r, killer)
	_check(r.ended and FileAccess.file_exists(path), "lethal melee stores actual attacker")
	main._remove_run()
	await get_tree().process_frame
	r = _start(false)
	r._spawn_enemy()
	r._spawn_enemy()
	_check(r.nemesis.target == null and FileAccess.file_exists(path), "disabled run leaves history alone")
	r._damage_player(200, true, r.enemies[0])
	main._remove_run()
	await get_tree().process_frame
	r = _start(true)
	r._spawn_enemy()
	_check(r.enemies[0].officer and r.nemesis.target == null, "guaranteed officer preserved")
	r._spawn_enemy()
	var marked: Run.Fighter = r.enemies[1]
	_check(marked == r.nemesis.target and marked.has_node("NemesisTag"), "returning attacker visibly marked")
	_check(marked.zombie_rig.body_type == skin and marked.zombie_rig.gait_style == 4,
			"matches killer instead of nearest threat")
	r._spawn_enemy()
	_check(r.enemies.size() == 3 and r.wave_spawned == 3 and not FileAccess.file_exists(path),
			"consumes one slot and one record")
	r.perks.pending = 1
	r._kill(marked, Vector3.RIGHT)
	_check(r.perks.rank("runner") == 1 and r.perks.pending == 1, "perk recovered without spending choice")
	r.nemesis.recover(r)
	_check(r.perks.taken.size() == 1 and r.nemesis.target == null, "cannot reclaim twice")
	_extra_rewards(r)
	r.immunity = 0.0
	r._damage_player(200)
	_check(r.ended and not FileAccess.file_exists(path), "indirect death does not invent an attacker")
	await preload("res://tests/tur18/teardown.gd").silence(main)
	main._remove_run()
	main.queue_free()
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string('{"version":1,"wave":999}')
	file.close()
	var invalid := Nemesis.new()
	invalid.path = path
	invalid.prepare()
	_check(not invalid.spawn_if_due(null), "invalid record ignored")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await get_tree().create_timer(0.2, true, false, true).timeout
	print("NEMESIS_DONE checks=%d fails=%d" % [checks, fails])
	get_tree().quit(1 if fails > 0 else 0)


func _extra_rewards(r: Run) -> void:
	var officer: Run.Fighter = r.enemies[0]
	r.nemesis.remember(r, officer)
	r.nemesis.prepare()
	r._spawn_enemy()
	var returning := r.nemesis.target as Run.Fighter
	_check(returning != null and returning.officer and returning.hp > officer.hp,
			"officer identity and elite health")
	var before := r.score
	r.nemesis.recover(r)
	_check(r.perks.rank("runner") == 1 and r.score - before == Nemesis.BONUS,
			"max rank pays a bonus instead of stacking")
	var offer := r.perks.offer(r.random)
	r.perks.taken.append(offer[0])
	r.nemesis.remember(r, officer)
	r.perks.taken.pop_back()
	r.nemesis.prepare()
	r._spawn_enemy()
	before = r.score
	r.nemesis.recover(r)
	_check(r.perks.pending == 1 and r.perks.offer(r.random) == offer and r.score - before == Nemesis.BONUS,
			"pre-dealt cards remain available")
