extends Node
# Round 17: every gun fires only its own rounds at its own rate, with or without Yedek Silah.
# Before, the perk also fired the other slot's gun from the same barrel: the shotgun turned
# automatic (rifle rounds at the rifle's rate) and the Uzi and heavy MG threw shotgun pellets.
# Now the perk reloads the holstered gun instead; that is checked too.
var main
var r
var fails := 0
var checks := 0
var launched := {}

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

var seen := {}

# Every round in flight carries the loadout it was fired with.
func _count_rounds() -> void:
	for projectile in r.projectiles:
		var id: int = projectile.get_instance_id()
		if not seen.has(id):
			seen[id] = true
			launched[projectile.loadout] = int(launched.get(projectile.loadout, 0)) + 1

func _hold(seconds: float) -> void:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < seconds * 1000.0:
		r.ammo[r.loadout] = r._capacity(r.loadout)
		r.reload_delay = 0.0
		r.player.hp = 100
		Input.action_press("fire")
		await get_tree().process_frame
		_count_rounds()
	Input.action_release("fire")
	for i in 3:
		await get_tree().process_frame
		_count_rounds()

func go() -> void:
	main = Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	preload("res://tests/opus/focus_guard.gd").attach(main)
	main.mode = "survival"
	main.map_id = "dust"
	main._start()
	r = main.run
	r.wave_delay = 999.0
	r.power_ups.auto_spawn = false
	await wait(1.5)
	var L = r.Loadout
	var Gear = preload("res://game/carrier_gear.gd")
	var guns := [["SPAS-12", 0, "shotgun"], ["AK-47", 1, "ak"], ["M4A1", 1, Gear.Kind.M4A1], ["Çift Uzi", 1, Gear.Kind.UZI], ["Ağır makineli", 1, Gear.Kind.HMG]]
	for perk in [false, true]:
		if perk:
			r.perks.ranks["altweapon"] = 1
		var tag := "with Yedek Silah" if perk else "without perks"
		for gun in guns:
			if gun[2] is String:
				if gun[2] == "ak":
					r.rifle_loadout = L.AR
				r.has_rifle = true
			else:
				r._take_rifle(gun[2])
			r._set_weapon(gun[1])
			var own: int = r.loadout
			await wait(0.4)
			launched.clear()
			var shots_before: int = r.shots_fired
			await _hold(3.0)
			await wait(0.2)
			var shots: int = r.shots_fired - shots_before
			var foreign := 0
			for kind in launched:
				if kind != own:
					foreign += launched[kind]
			var interval: float = float(r.SHOT_INTERVALS[gun[1]]) / float(r.RATE_FACTOR[own]) / r._rate_scale()
			var expected := 3.0 / interval
			print("FM %s %s shots %d expected %.1f rounds %s" % [tag, gun[0], shots, expected, launched])
			check(int(launched.get(own, 0)) >= shots, "%s: %s rounds were seen in flight (%d)" % [tag, gun[0], int(launched.get(own, 0))])
			check(foreign == 0, "%s: %s fires only its own rounds (%d from another gun)" % [tag, gun[0], foreign])
			check(absf(shots - expected) <= maxf(1.5, expected * 0.2), "%s: %s keeps its own rate (%d shots in 3 s, expected %.1f)" % [tag, gun[0], shots, expected])
			await wait(1.0)
	# The perk now loads the holstered gun: empty the shotgun, hold the rifle, wait.
	r.rifle_loadout = L.AR
	r._set_weapon(0)
	var shotgun: int = r.loadout
	r.ammo[shotgun] = 0
	r._set_weapon(1)
	await wait(float(r.CombatAudio.RELOAD_TIMES[0]) * r.perks.reload_scale() + 0.6)
	check(r.ammo[shotgun] == r._capacity(shotgun), "with Yedek Silah the holstered shotgun loads itself (%d/%d)" % [r.ammo[shotgun], r._capacity(shotgun)])
	r.perks.ranks.erase("altweapon")
	r._set_weapon(0)
	r.ammo[shotgun] = 0
	r._set_weapon(1)
	await wait(float(r.CombatAudio.RELOAD_TIMES[0]) * r.perks.reload_scale() + 0.6)
	check(r.ammo[shotgun] == 0, "without the perk the holstered shotgun stays empty")
	check(r.perks.speed_scale() == 1.0, "Yedek Silah no longer slows the carrier")
	await _sounds()
	print("FIRE_MODES_DONE checks %d fails=%d" % [checks, fails])
	get_tree().quit()


# The heavy MG and the Uzis play the owner's recordings as takes: one pull is one round and
# its echo, held fire loops the burst, letting go fades the loop.
func _sounds() -> void:
	var L = r.Loadout
	var Gear = preload("res://game/carrier_gear.gd")
	check(not r.rifle_voices.has(L.HEAVY_MG) and not r.rifle_voices.has(L.DUAL_UZI) and r.rifle_voices.has(L.M4A1), "heavy MG and Uzi no longer use the Cyber Apps clips; the M4A1 still does")
	for take in [r.hmg_take, r.uzi_takes[0], r.uzi_takes[1]]:
		var stream = take.auto_voice.stream
		check(stream is AudioStreamOggVorbis and stream.loop and stream.loop_offset > 0.0 and stream.loop_offset < stream.get_length() - 1.0,
				"take loops inside its file (offset %.3f of %.3f s)" % [stream.loop_offset, stream.get_length()])
		check(take.last_voice.stream != null and take.last_voice.stream.get_length() > 0.3, "take has its last round and echo")
	for gun in [["Ağır makineli", Gear.Kind.HMG, [r.hmg_take]], ["Çift Uzi", Gear.Kind.UZI, r.uzi_takes]]:
		r._take_rifle(gun[1])
		r._set_weapon(1)
		await wait(0.6)
		var takes: Array = gun[2]
		# One pull: a single round with its echo, no loop.
		r.ammo[r.loadout] = r._capacity(r.loadout)
		r.fire_delay = 0.0
		Input.action_press("fire")
		await get_tree().physics_frame
		await get_tree().physics_frame
		Input.action_release("fire")
		var lone := false
		for take in takes:
			lone = lone or take.last_voice.playing
		await wait(0.05)
		var looped := false
		for take in takes:
			looped = looped or take.auto_voice.playing
		check(lone and not looped, "%s: one pull plays one round and its echo (%s, loop %s)" % [gun[0], lone, looped])
		await wait(0.8)
		await _hold(1.2)
		# _hold released the trigger three frames ago; the loop should still be running at once
		# after the last rounds, then fade out within a few tenths of a second.
		var all_ran := true
		for take in takes:
			all_ran = all_ran and take.auto_voice.playing
		check(all_ran, "%s: held fire runs the burst loop (%d take(s))" % [gun[0], takes.size()])
		await wait(0.45)
		var stopped := true
		var echo := false
		for take in takes:
			stopped = stopped and not take.auto_voice.playing
			echo = echo or take.last_voice.playing
		check(stopped, "%s: letting go fades the loop out" % gun[0])
		await wait(1.0)
	# Taking another gun silences the takes at once.
	r._take_rifle(Gear.Kind.HMG)
	r._set_weapon(1)
	Input.action_press("fire")
	for i in 20:
		r.ammo[r.loadout] = r._capacity(r.loadout)
		await get_tree().physics_frame
	Input.action_release("fire")
	r._take_rifle(Gear.Kind.UZI)
	check(not r.hmg_take.auto_voice.playing and not r.hmg_take.last_voice.playing, "picking up another gun silences the heavy MG take")
