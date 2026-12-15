extends Node
# Power-ups and the new perks in a survival run: each token appears, spins, is picked up and
# shows its effect; one token is left alone to check it vanishes after eight seconds.
const PowerUps := preload("res://game/power_ups.gd")
var main
var r
var out := ""
var clock := 0.0
var started := false
var walk_to := Vector3.INF
var fails := 0
var events := {}
var stills := {1.3: "token_appear", 2.0: "token_spin", 4.6: "shield", 5.6: "shield2", 8.4: "freeze", 9.4: "freeze2", 12.0: "bullettime", 15.4: "dragon", 16.4: "dragon2", 19.2: "artillery_marks", 20.2: "artillery_hit", 21.6: "artillery_more", 24.4: "tokens", 25.5: "poison", 28.5: "plague", 31.0: "coldblood", 33.2: "expert_cards"}
var lone_token: Dictionary
var hp_before := 0
var frozen_at := {}
var slow_from := Vector3.ZERO
var slow_enemy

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
	main.map_id = "grove"
	main._start()
	r = main.run
	r.wave_delay = 999.0
	r.zoom_level = 0.75
	r.power_ups.auto_spawn = false
	_crowd(12, 7.0, 11.0)
	started = true

func _crowd(count: int, near: float, far: float) -> void:
	for i in count:
		var angle := TAU * i / count + randf_range(-0.2, 0.2)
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

func _token(kind: int, offset: Vector3) -> void:
	r.power_ups.spawn(kind, r.player.position + offset)
	walk_to = r.player.position + offset

func _nearest() -> Vector3:
	var best: Vector3 = Vector3(0, 0, -6) + r.player.position
	var reach := INF
	for e in r.enemies:
		var d: float = e.position.distance_to(r.player.position)
		if d < reach:
			reach = d
			best = e.position
	return best

func _process(delta: float) -> void:
	if not started:
		return
	clock += delta
	if clock < 2.5 or clock > 6.5:
		r.player.hp = 100
	# Token far away: must vanish after eight seconds.
	if _once("lone", 0.2):
		r.power_ups.spawn(PowerUps.Kind.DRAGON, r.player.position + Vector3(-12, 0, 9))
		lone_token = r.power_ups.tokens[-1]
	if _once("lone_check", PowerUps.TOKEN_LIFE + 0.4):
		check(not r.power_ups.tokens.has(lone_token), "an untouched token vanishes after its lifetime")
	# Shield.
	if _once("shield_token", 1.0):
		_token(PowerUps.Kind.SHIELD, Vector3(2.5, 0, 1.0))
	if _once("shield_on", 3.2):
		check(r.power_ups.active(PowerUps.Kind.SHIELD), "walking over the shield token starts it")
		hp_before = r.player.hp
		_crowd(6, 1.8, 2.6)
	if _once("shield_check", 6.0):
		check(r.player.hp == hp_before, "no damage inside the shield (%d -> %d)" % [hp_before, r.player.hp])
		var inside := 0
		for e in r.enemies:
			if Vector2(e.position.x - r.player.position.x, e.position.z - r.player.position.z).length() < PowerUps.SHIELD_RADIUS:
				inside += 1
		check(inside == 0, "nothing stands inside the bubble (%d)" % inside)
	# Freeze.
	if _once("freeze_token", 6.6):
		_token(PowerUps.Kind.FREEZE, Vector3(-2.0, 0, 1.5))
	if _once("freeze_mark", 7.8):
		check(r.power_ups.active(PowerUps.Kind.FREEZE), "freeze is active")
		for e in r.enemies:
			frozen_at[e] = e.position
	if _once("freeze_check", 9.6):
		var moved := 0
		for e in frozen_at.keys():
			if is_instance_valid(e) and r.enemies.has(e) and e.position.distance_to(frozen_at[e]) > 0.05:
				moved += 1
		check(moved == 0, "frozen walkers stay put (%d moved)" % moved)
		check(r.power_ups.iced.size() > 0, "frozen walkers are cased in ice (%d)" % r.power_ups.iced.size())
	# Bullet time.
	if _once("slow_token", 10.4):
		_token(PowerUps.Kind.BULLET_TIME, Vector3(1.5, 0, -1.5))
	if _once("slow_mark", 11.6):
		check(absf(r.power_ups.enemy_time() - PowerUps.SLOW) < 0.001, "bullet time slows the infected")
		check(preload("res://game/mocap_zombie.gd").time_scale < 0.5, "zombie animation slows too")
	# Dragon's breath.
	if _once("dragon_token", 13.0):
		r.power_ups.timers[PowerUps.Kind.BULLET_TIME] = 0.0
		r.power_ups._ended(PowerUps.Kind.BULLET_TIME)
		_crowd(10, 6.0, 9.0)
		_token(PowerUps.Kind.DRAGON, Vector3(-1.5, 0, -1.5))
	if _once("dragon_fire", 14.2):
		check(r.power_ups.active(PowerUps.Kind.DRAGON), "dragon's breath is active")
		r._set_weapon(1)
		Input.action_press("fire")
	if _once("dragon_burn", 16.6):
		Input.action_release("fire")
		check(r.burning.size() > 0 or r.kill_count > 0, "dragon rounds set walkers alight (%d burning, %d kills)" % [r.burning.size(), r.kill_count])
	# Artillery.
	if _once("art_token", 17.0):
		_crowd(14, 7.0, 14.0)
		_token(PowerUps.Kind.ARTILLERY, Vector3(2.0, 0, 2.0))
	if _once("art_check", 23.0):
		print("ARTILLERY kills ", r.kill_count, " shells left ", r.power_ups.shells.size())
	# Perks.
	if _once("poison", 23.5):
		r.power_ups.clear()
		for e in r.enemies.duplicate():
			r.enemies.erase(e); e.queue_free()
		_crowd(8, 7.0, 9.0)
		r.perks.ranks = {"poison": 1}
		r._set_weapon(0)
		for e in r.enemies:
			e.giant = true
			e.hp = 400
		Input.action_press("fire")
	if _once("show_tokens", 23.6):
		r.power_ups.spawn(PowerUps.Kind.FREEZE, r.player.position + Vector3(-3.5, 0, 1.2))
		r.power_ups.spawn(PowerUps.Kind.ARTILLERY, r.player.position + Vector3(3.5, 0, 1.2))
	if _once("poison_stop", 24.3):
		Input.action_release("fire")
		check(r.poisoned.size() > 0 or r.kill_count > 0, "poisoned walkers (%d)" % r.poisoned.size())
	if _once("plague", 26.0):
		r.perks.ranks = {"plague": 1}
		r.poisoned.clear()
		for e in r.enemies.duplicate():
			r.enemies.erase(e); e.queue_free()
		_crowd(10, 2.0, 4.5)
	if _once("plague_check", 28.6):
		check(r.plagued.size() > 0, "plague spreads (%d sick)" % r.plagued.size())
	if _once("cold", 29.0):
		r.perks.ranks = {"coldblood": 1, "toughreload": 1}
		r.plagued.clear()
		for e in r.enemies.duplicate():
			r.enemies.erase(e); e.queue_free()
		r.player.position += Vector3(0, 0, 12)
		r.player.reset_physics_interpolation()
		_crowd(5, 0.85, 1.0)
		for e in r.enemies:
			e.pace = 1.2
		r.immunity = 0.0
	if _once("cold_check", 31.2):
		check(r.paralysed.size() > 0, "walkers that hit are paralysed (%d)" % r.paralysed.size())
		r.ammo[r.loadout] = 0
		r.immunity = 0.0
		r._start_reload()
		var hp: int = r.player.hp
		r._damage_player(20)
		check(r.player.hp == hp, "no damage while reloading")
	if _once("expert", 32.2):
		r.perks.ranks = {"expert": 1}
		r.perks.pending = 1
		r._open_perks()
	if _once("expert_check", 33.0):
		check(r.perk_picker.cards.size() == 5, "perk expert deals five cards (%d)" % r.perk_picker.cards.size())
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
			get_viewport().get_texture().get_image().save_png(out + "/pu_" + name + ".png")
			print("PU still ", name, " enemies ", r.enemies.size(), " kills ", r.kill_count, " hp ", r.player.hp)
	if clock > 34.0 and started:
		started = false
		var kills: int = r.kill_count
		r.set_physics_process(false)
		await preload("res://tests/tur18/teardown.gd").silence(main)
		main.queue_free()
		await get_tree().process_frame
		await get_tree().create_timer(0.4, true, false, true).timeout
		print("PU done fails=", fails, " kills ", kills)
		get_tree().quit(1 if fails > 0 else 0)
