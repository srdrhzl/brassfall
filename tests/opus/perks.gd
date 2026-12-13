extends Node
# Levels and perks: experience from kills, the card screen, and each perk's effect.
var out := ""
var main
var r
var frames := 0
var fails := 0

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	main = Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	preload("res://tests/opus/focus_guard.gd").attach(main)
	main.map_id = "dust"
	main._start()
	r = main.run

func check(ok: bool, name: String):
	print(("PASS " if ok else "FAIL ") + name)
	if not ok: fails += 1

func snap(tag: String):
	if DisplayServer.get_name() == "headless":
		return
	get_viewport().get_texture().get_image().save_png(out + "/" + tag + ".png")
	print("SNAP ", tag)

func spawn_at(offset: Vector3):
	r.wave_spawned = 1
	r._spawn_enemy()
	var e = r.enemies[-1]
	e.position = r.player.position + offset
	e.reset_physics_interpolation()
	return e

func _process(_d):
	frames += 1
	if not is_instance_valid(r):
		if frames == 1100:
			snap("p7_result")
		if frames > 1110:
			set_process(false)
			await preload("res://tests/tur18/teardown.gd").silence(main)
			main.queue_free()
			await get_tree().process_frame
			print("PERKS_DONE fails=%d" % fails)
			get_tree().quit(1 if fails > 0 else 0)
		return
	r.immunity = 0.0 if frames > 30 else 9.0
	r.wave_delay = 999.0
	match frames:
		40:
			check(r.perks != null and r.perks.level == 1, "perks start at level 1")
			var before: int = r.perks.level
			for i in 8:
				var e = spawn_at(Vector3(3 + i * 0.5, 0, -3))
				r._kill(e, Vector3.RIGHT, e.position + Vector3.UP)
			check(r.perks.level == 2 and r.perks.pending == 1, "eight kills reach level 2 (level %d pending %d xp %.1f)" % [r.perks.level, r.perks.pending, r.perks.xp])
		52: snap("p1_levelup_flash")
		400: snap("p2_prompt")
		410:
			r._open_perks()
			check(r.choosing and get_tree().paused and r.perk_picker.visible, "Q opens the cards and pauses")
		470: snap("p3a_cards_in")
		560: snap("p3_cards")
		570:
			var first = r.perk_picker.cards[0]
			var id: String = first.id
			r.perk_picker._choose(first)
			print("CHOSE ", id)
		720:
			check(not r.choosing and not get_tree().paused and r.perks.pending == 0, "choice closes the cards and resumes")
			check(r.perks.taken.size() == 1, "one perk taken")
			# Grant several ranks directly and check their effects.
			r.perks.ranks = {"fastshot": 1, "fastloader": 1, "mag": 2, "caliber": 1, "leech": 2, "runner": 1, "skin": 2, "embers": 3, "shock": 2, "armor": 1, "secondwind": 1, "adrenaline": 1}
			check(r._capacity(r.Loadout.HEAVY_SHOTGUN) == 12 and r._capacity(r.Loadout.AR) == 36, "big magazines 12 / 36")
			check(absf(r._rate_scale() - 2.0) < 0.001, "fast shot doubles the fire rate")
			r.player.hp = 50
			var e = spawn_at(Vector3(4, 0, 0))
			r._kill(e, Vector3.RIGHT, e.position + Vector3.UP)
			check(r.player.hp == 52, "leech heals 2 per kill (hp %d)" % r.player.hp)
			r.player.hp = 60
			r._damage_player(20)
			check(r.player.hp == 46, "thick skin takes 14 of 20 (hp %d)" % r.player.hp)
			check(r.adrenaline > 3.9, "adrenaline starts on damage")
		740:
			# Shock wave on reload throws near walkers back.
			var near = spawn_at(Vector3(1.5, 0, 0))
			var start: Vector3 = near.position
			r.ammo[r.loadout] = 1
			r._start_reload()
			check(near.knock.length() > 3.0, "reload shock wave shoves a walker")
			set_meta("shoved", near)
			set_meta("shoved_from", start)
		754: snap("p4_shockwave")
		780:
			var near = get_meta("shoved")
			if is_instance_valid(near) and r.enemies.has(near):
				check(near.position.distance_to(get_meta("shoved_from")) > 1.5, "walker moved %.1f m" % near.position.distance_to(get_meta("shoved_from")))
			else:
				check(true, "shock wave wounded the walker to death")
			# Ember burst kills a tight group.
			for e in r.enemies.duplicate():
				r.enemies.erase(e); e.queue_free()
			var at: Vector3 = r.player.position + Vector3(6, 0, -2)
			for i in 4:
				spawn_at(Vector3(6 + (i % 2) * 0.8, 0, -2 + (i / 2) * 0.8))
			var count: int = r.enemies.size()
			r._ember_burst(at)
			check(r.enemies.size() <= count - 4, "ember burst kills the group (%d left)" % r.enemies.size())
		786: snap("p5_ember")
		810:
			# Piercing: one rifle round through a column of three walkers.
			for e in r.enemies.duplicate():
				r.enemies.erase(e); e.queue_free()
			r._set_weapon(1)
			var hit_before: int = r.hits_landed
			var line := []
			for i in 3:
				line.append(spawn_at(Vector3(0, 0, -4 - i * 1.4)))
			var proj = r.Projectile.new()
			proj.loadout = r.Loadout.AR
			proj.salvo = 90000
			proj.pellet_count = 1
			proj.shot_position = r.player.position
			proj.position = r.player.position + Vector3(0, 1.37, -1.0)
			proj.segment_origin = proj.position
			proj.direction = Vector3.FORWARD
			proj.reach = 60.0
			proj.speed = 900.0
			proj.spread_applied = true
			for step in 40:
				if not r._advance_projectile(proj, 1.0 / 60.0): break
			# Accuracy counts the round once; the walkers it went through carry its salvo.
			var pierced := 0
			for walker in line:
				if is_instance_valid(walker) and walker.last_hit_salvo == 90000:
					pierced += 1
			check(pierced == 3, "piercing round hits three walkers (%d)" % pierced)
			check(r.hits_landed - hit_before == 1, "and counts once for accuracy (%d)" % (r.hits_landed - hit_before))
		840:
			print("STATS ", r.stats())
			# Second wind: a lethal blow leaves the player standing once.
			r.immunity = 0.0
			r.player.hp = 10
			r.second_wind_used = false
			r._damage_player(50)
			check(r.player.hp == 35 and not r.ended, "second wind saves the player")
			r.immunity = 0.0
			r._damage_player(80, false)
			check(r.player.hp == 35 and not r.ended, "second wind protects against unpaced damage")
			# Simulate the end of the two-second protection before a second lethal hit.
			r.revival_left = 0.0
			r._damage_player(80)
			check(r.ended, "second time the blow is lethal")
			if not r.ended:
				get_tree().quit(1)
