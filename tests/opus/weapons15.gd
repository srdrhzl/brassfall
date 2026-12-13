extends Node
# Round 15: the rifle-slot bonus weapons.
#  - M4A1 + T40: AK-47 stats; right click fires a T40 round that bursts like a hand grenade, and
#    does not also throw a hand grenade.
#  - Çift Uzi: each pistol half the AK-47's damage at twice its rate; the two take turns and the
#    left one sits in the left hand.
#  - Ağır makineli: 100 rounds, 1.5x the AK-47's damage at its rate, and a slower carrier.
# Also writes close-up pictures of the hero with each gun to the output folder.
var main
var r
var out := ""
var fails := 0
var checks := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("go")

func check(ok: bool, what: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _walker(at: Vector3):
	var enemy = r._create_fighter(false)
	enemy.position = at
	enemy.pace = 0.0
	var offset: Vector3 = r.player.position - enemy.position
	enemy.rotation.y = atan2(-offset.x, -offset.z)
	r.enemies.append(enemy)
	r.wave_spawned += 1
	return enemy

func aim(at: Vector3) -> void:
	get_viewport().warp_mouse(r.camera.unproject_position(at))

func _process(_delta: float) -> void:
	if r != null and is_instance_valid(r.player):
		r.player.hp = 100

func picture(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))

func go() -> void:
	out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	main = Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	preload("res://tests/opus/focus_guard.gd").attach(main)
	main.mode = "survival"
	main.map_id = "harbor"
	Engine.time_scale = 1.0
	main._start()
	r = main.run
	r.wave_delay = 999.0
	r.power_ups.auto_spawn = false
	var L = r.Loadout
	var Gear = r.CarrierGear
	await wait(1.0)

	# Stats against the AK-47.
	var ak_damage := float(r.DAMAGE_POINTS[L.AR])
	var ak_rate := float(r.RATE_FACTOR[L.AR])
	check(is_equal_approx(float(r.DAMAGE_POINTS[L.M4A1]), ak_damage) and is_equal_approx(float(r.RATE_FACTOR[L.M4A1]), ak_rate) and r.CAPACITY[L.M4A1] == r.CAPACITY[L.AR], "M4A1 has the AK-47's damage, rate and magazine")
	check(is_equal_approx(float(r.DAMAGE_POINTS[L.DUAL_UZI]), ak_damage / 2.0), "each Uzi round does half the AK-47's damage")
	check(is_equal_approx(float(r.RATE_FACTOR[L.DUAL_UZI]) / 2.0, ak_rate * 2.0), "each Uzi fires at twice the AK-47's rate (the pair at four times)")
	# Round 17: the heavy MG fires at its recording's pace (0.108 s a round), each round harder.
	var hmg_dps := float(r.DAMAGE_POINTS[L.HEAVY_MG]) * float(r.RATE_FACTOR[L.HEAVY_MG])
	check(absf(hmg_dps / (ak_damage * ak_rate) - 1.5) < 0.01, "heavy MG: 1.5x the AK-47's damage per second (%.3f)" % (hmg_dps / (ak_damage * ak_rate)))
	check(absf(float(r.SHOT_INTERVALS[1]) / float(r.RATE_FACTOR[L.HEAVY_MG]) - 0.108) < 0.001, "heavy MG fires a round every 0.108 s, as in its recording")
	check(r.CAPACITY[L.HEAVY_MG] == 100, "heavy MG holds 100 rounds")
	check(Gear.ORDER.has(Gear.Kind.M4A1) and Gear.ORDER.has(Gear.Kind.UZI) and Gear.ORDER.has(Gear.Kind.HMG), "carriers bring the three new weapons")

	# Measure the AK-47's walking pace for the heavy MG comparison.
	r._set_weapon(1)
	var ak_speed: float = await _pace()

	# M4A1 from a drop: walk over it.
	var spot: Vector3 = r.player.position + Vector3(1.0, 0, 0)
	r._spawn_bonus(Gear.Kind.M4A1, spot, null)
	r.player.position = spot
	await wait(0.4)
	check(r.rifle_loadout == L.M4A1 and r.selected_weapon == 1 and r.loadout == L.M4A1, "walking over the M4A1 puts it in hand")
	check(r.t40_rounds == r.T40_PICKUP, "the M4A1 comes with %d T40 rounds (has %d)" % [r.T40_PICKUP, r.t40_rounds])
	var m4 = r.rifle_models.get(L.M4A1)
	check(m4 != null and m4.is_visible_in_tree() and m4.has_node(^"Launcher"), "M4A1 with its T40 is shown")
	var ak = r.player.mocap.rifle_muzzle.get_node_or_null(^"AK47")
	check(ak == null or not ak.visible, "the AK-47 is put away")
	await _closeup("m4a1")

	# Fire the M4A1 for a second: AK tempo.
	r.ammo[L.M4A1] = 24
	var fired: int = await _burst(1.0)
	check(fired >= 9 and fired <= 12, "M4A1 fires at the AK-47 tempo (%d rounds in 1 s)" % fired)
	r._start_reload()
	await wait(1.6)

	# T40: a walker 10 m ahead, right click.
	var front: Vector3 = r.player.position + Vector3(0, 0, -10)
	var target = _walker(front)
	var grenades_before: int = r.grenades
	var kills_before: int = r.kill_count
	aim(front + Vector3.UP * 0.2)
	await wait(0.2)
	Input.action_press("underbarrel")
	Input.action_press("throw_grenade")
	await wait(0.1)
	check(r.t40_rounds == r.T40_PICKUP - 1, "right click fires one T40 round")
	check(r.t40_flying.size() == 1, "the round is in flight")
	await wait(0.4)
	Input.action_release("underbarrel")
	Input.action_release("throw_grenade")
	await wait(1.0)
	check(r.grenades == grenades_before and r.thrown.is_empty(), "right click did not also throw a hand grenade")
	check(r.t40_flying.is_empty(), "the round has burst")
	check(r.kill_count > kills_before and not r.enemies.has(target), "the T40 burst killed the walker")
	await wait(0.3)

	# Çift Uzi.
	r._collect_bonus(Gear.Kind.UZI, r.player.position)
	await wait(0.4)
	check(r.loadout == L.DUAL_UZI and r.ammo[L.DUAL_UZI] == r._capacity(L.DUAL_UZI), "Çift Uzi in hand, loaded")
	check(is_instance_valid(r.left_uzi) and r.left_uzi.is_visible_in_tree(), "the left Uzi is shown")
	var hero = r.player.mocap
	check(hero.dual_guns.size() == 2 and hero.dual_guns[1] == r.left_uzi, "one Uzi in each hand")
	var sk: Skeleton3D = hero.skeleton
	for side in 2:
		var shoulder: Vector3 = sk.get_bone_global_pose(hero.arm_bones[side * 3]).origin
		var elbow: Vector3 = sk.get_bone_global_pose(hero.arm_bones[side * 3 + 1]).origin
		var hand: Vector3 = sk.get_bone_global_pose(hero.arm_bones[side * 3 + 2]).origin
		var arm := shoulder.distance_to(elbow) + elbow.distance_to(hand)
		var frame: Node3D = hero.dual_guns[side]
		check(hand.distance_to(frame.transform.origin) < 0.02 * arm, "%s wrist on its Uzi" % ["right", "left"][side])
		check(shoulder.distance_to(hand) > 0.85 * arm, "%s arm held out (%.0f%% of its length)" % [["right", "left"][side], 100.0 * shoulder.distance_to(hand) / arm])
	await _closeup("uzi")
	var before: int = r.shots_fired
	r.ammo[L.DUAL_UZI] = 64
	aim(r.player.position + Vector3(0, 1.2, -9))
	await wait(0.2)
	var left_node: Node3D = r.left_uzi.get_node(^"Muzzle")
	var right_node: Node3D = r.rifle_models[L.DUAL_UZI].get_node(^"Muzzle")
	Input.action_press("fire")
	var t := 0.0
	var near_left := 0
	var near_right := 0
	var seen := {}
	while t < 0.5:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		for p in r.projectiles:
			if seen.has(p.get_instance_id()):
				continue
			seen[p.get_instance_id()] = true
			# Each round remembers the muzzle it left from (its tracer and flash follow it).
			if p.anchor == left_node:
				near_left += 1
			elif p.anchor == right_node:
				near_right += 1
	Input.action_release("fire")
	var uzi_shots: int = r.shots_fired - before
	check(uzi_shots >= 17 and uzi_shots <= 25, "the pair fires about four AK rounds' worth (%d rounds in 0.5 s)" % uzi_shots)
	check(near_left > 0 and near_right > 0 and absi(near_left - near_right) <= 2, "the Uzis take turns (left %d, right %d)" % [near_left, near_right])
	await wait(0.3)

	# Ağır makineli.
	r._collect_bonus(Gear.Kind.HMG, r.player.position)
	await wait(0.4)
	check(r.loadout == L.HEAVY_MG and r.ammo[L.HEAVY_MG] == 100, "heavy MG in hand with 100 rounds")
	check(not r.left_uzi.is_visible_in_tree() and r.player.mocap.dual_guns.is_empty(), "the Uzis are put away")
	check(is_equal_approx(r._carry_pace(), r.HEAVY_MG_PACE), "heavy MG pace factor %.2f" % r._carry_pace())
	await _closeup("hmg")
	var mg_speed: float = await _pace()
	check(mg_speed < ak_speed * 0.8 and mg_speed > ak_speed * 0.6, "heavy MG slows the run (%.2f vs %.2f m/s with the AK-47)" % [mg_speed, ak_speed])
	r.ammo[L.HEAVY_MG] = 100
	fired = await _burst(1.0)
	check(fired >= 9 and fired <= 12, "heavy MG fires at the AK-47 tempo (%d rounds in 1 s)" % fired)
	r.ammo[L.HEAVY_MG] = 0
	r._start_reload()
	check(r.reload_delay > 1.38 * 1.5, "the belt takes longer to reload (%.2f s)" % r.reload_delay)
	await wait(3.0)
	check(r.ammo[L.HEAVY_MG] == 100, "belt reloaded to 100")

	# Back to the AK-47 in story fashion; T40 right click does nothing without the M4A1.
	r.rifle_loadout = L.AR
	r._set_weapon(1)
	await wait(0.3)
	var t40_left: int = r.t40_rounds
	Input.action_press("underbarrel")
	await wait(0.1)
	Input.action_release("underbarrel")
	check(r.t40_rounds == t40_left and r.t40_flying.is_empty(), "no T40 without the M4A1")

	# Carriers: a soldier with the M4A1, a guard with the Uzis and a soldier with the heavy MG.
	var base: Vector3 = r.player.position
	var carriers := []
	for i in 3:
		var kind: int = [Gear.Kind.M4A1, Gear.Kind.UZI, Gear.Kind.HMG][i]
		var walker = _walker(base + Vector3(-2.4 + 2.4 * i, 0, -4.5))
		r._arm_carrier(walker, kind)
		carriers.append(walker)
	check(carriers.all(func(c): return c.bonus != 0 and is_instance_valid(c.bonus_model)), "carriers hold their weapons")
	aim(base + Vector3(0, 1.2, -9))
	await wait(0.8)
	var keep: Camera3D = r.camera
	var cam := Camera3D.new()
	r.add_child(cam)
	cam.fov = 42.0
	cam.look_at_from_position(base + Vector3(0, 3.4, 1.0), base + Vector3(0, 1.4, -4.5), Vector3.UP)
	cam.make_current()
	await wait(0.15)
	await picture("carriers")
	var drops_before: int = r.bonus_drops.size()
	for c in carriers:
		r._kill(c, Vector3(0, 0, -1), c.global_position + Vector3.UP * 2.0)
	await wait(1.4)
	check(r.bonus_drops.size() == drops_before + 3, "each carrier drops its weapon")
	cam.look_at_from_position(base + Vector3(0, 4.2, -1.0), base + Vector3(0, 0, -4.8), Vector3.UP)
	await wait(0.15)
	await picture("drops")
	keep.make_current()
	cam.queue_free()

	print("WEAPONS15_DONE checks=%d fails=%d" % [checks, fails])
	get_tree().quit()

func _burst(seconds: float) -> int:
	aim(r.player.position + Vector3(6, 1.2, -6))
	await wait(0.15)
	var before: int = r.shots_fired
	Input.action_press("fire")
	await wait(seconds)
	Input.action_release("fire")
	return r.shots_fired - before

func _pace() -> float:
	Input.action_press("move_right")
	Input.action_press("sprint")
	await wait(1.2)
	var from: Vector3 = r.player.position
	await wait(1.0)
	var speed: float = (r.player.position - from).length()
	Input.action_release("move_right")
	Input.action_release("sprint")
	await wait(0.6)
	return speed

func _closeup(name: String) -> void:
	aim(r.player.position + Vector3(-5, 1.2, -6))
	await wait(0.3)
	var keep: Camera3D = r.camera
	var cam := Camera3D.new()
	r.add_child(cam)
	var hero: Vector3 = r.player.global_position
	for view in [["front", Vector3(2.2, 2.6, -3.0)], ["side", Vector3(3.4, 2.2, 0.6)], ["top", Vector3(0.6, 5.5, 1.4)]]:
		cam.fov = 38.0
		cam.look_at_from_position(hero + view[1], hero + Vector3(0, 1.45, -0.3), Vector3.UP)
		cam.make_current()
		await wait(0.12)
		await picture("%s_%s" % [name, view[0]])
	keep.make_current()
	cam.queue_free()
