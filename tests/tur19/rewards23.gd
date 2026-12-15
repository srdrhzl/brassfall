extends SceneTree
## Run with a fresh test APPDATA. Real menu, zombie death, pickup and perk UI.
const Menu := preload("res://game/main.gd")
const Power := preload("res://game/power_ups.gd")
const Perks := preload("res://game/perks.gd")
var fails := 0
var checks := 0
var opener := -1


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ", label)
		fails += 1


func _run() -> void:
	check(_cards(), "perk deals completed")
	var menu := Menu.new()
	root.add_child(menu)
	await process_frame
	for id in ["grove", "frost", "story"]:
		menu.mode = "story" if id == "story" else "survival"
		menu.map_id = id
		menu._start()
		menu.run.set_physics_process(false)
		menu.run.set_process(false)
		check(await _drops(menu.run, id), id + " drop scenario completed")
		menu._remove_run()
		await process_frame
	menu.queue_free()
	await process_frame
	await create_timer(0.45).timeout
	print("REWARDS23_DONE checks=%d fails=%d" % [checks, fails])
	quit(1 if fails else 0)


func _cards() -> bool:
	var rng := RandomNumberGenerator.new()
	var opening: Array[String] = []
	for seed_value in 24:
		rng.seed = seed_value
		var perks := Perks.new()
		var seen := {}
		for hand in 7:
			perks.pending += 1
			var draft := perks.offer(rng)
			check(draft.size() == perks.offer_count() and draft == perks.offer(rng), "banked offer stays intact")
			if hand == 0:
				for card in draft:
					check(not opening.has(card), "fresh cards on new run")
				opening = draft.duplicate()
			for id in draft:
				if seen.size() < Perks.PERKS.size():
					check(not seen.has(id), "fresh card before all 20 have appeared")
				seen[id] = true
			perks.take(draft[0])
		check(seen.size() == Perks.PERKS.size(), "all 20 cards in seven offers")
	return true


func _drops(r, id: String) -> bool:
	var p: Power = r.power_ups
	p.drop_rng.seed = 230
	var hero: Vector3 = r.player.global_position
	var at := hero + Vector3.LEFT * 3.1
	var size := Power.IDS.size()
	check(size == 8 and p.icons.size() == size and p.timers.size() == size, "icon and timer alignment")
	check(p.tokens.is_empty() and p.drop_delay > 0, "nothing on stage start")
	r.wave_delay = 0.0
	check(not p.on_zombie_killed(at), "opening grace")
	var enemy = r._create_fighter(false)
	enemy.position = at
	r.enemies.append(enemy)
	p.advance(65.0)
	check(p.tokens.is_empty(), "time alone cannot drop a reward even with enemies")
	p.auto_spawn = false
	check(not p.on_zombie_killed(at), "opt-out")
	p.auto_spawn = true
	p.dry_kills = Power.MAX_DRY_KILLS - 1
	check(not p.on_zombie_killed(at + Vector3.LEFT * 70.0), "no out-of-view reward")
	check(not p.on_zombie_killed(at + Vector3.FORWARD * 30.0), "no unreachable reward")
	var score_before: int = r.score
	p._activate(Power.Kind.DOUBLE_SCORE)
	r._kill(enemy, Vector3.RIGHT)
	var basic: int = 100 if id == "story" else r.Survival.kill_points(r.wave)
	check(r.score - score_before == basic * 2, "double zombie points")
	check(p.tokens.size() == 1, "one actual death produced a reward")
	if p.tokens.is_empty():
		print("DROP_DIAG ", id, " ", at, " visible ",r.camera.is_position_in_frustum(at+Vector3.UP), " reachable ",r.can_reach_pickup(at))
		return false
	var first: int = p.tokens[0].kind
	check(first != opener and first != Power.Kind.DOUBLE_SCORE, "different opener, skip active effect")
	opener = first
	check(p.tokens[0].node.global_position.is_equal_approx(at), "position of the fallen zombie")
	var wait := p.drop_delay
	p.begin_stage()
	check(wait >= Power.MIN_GAP and wait <= Power.MAX_GAP and p.drop_delay == wait, "cooldown persists across stages")
	check(not p.on_zombie_killed(at), "no simultaneous reward")
	p.advance(Power.TOKEN_LIFE + 0.1)
	check(p.tokens.is_empty() and not p.on_zombie_killed(at), "expired token and cooldown")
	p.advance(4.0)
	check(not p.active(Power.Kind.DOUBLE_SCORE), "score bonus expires")
	var seen := {first: true}
	var eligible := size - (1 if id == "story" else 0)
	var previous := first
	var waits := {}
	var attempts := {}
	for i in range(1, eligible * 3):
		p.advance(16.0)
		var rolled := false
		for n in Power.MAX_DRY_KILLS:
			if p.on_zombie_killed(at):
				attempts[n] = true
				rolled = true
				break
		check(rolled, "bounded dry streak")
		if not rolled: return false
		var kind: int = p.tokens[0].kind
		waits[snappedf(p.drop_delay, 0.1)] = true
		if i % eligible == 0:
			check(seen.size() == eligible, "rotation complete")
			seen.clear()
		check(not seen.has(kind) and previous != kind, "distinct rewards across rotation boundaries")
		check(id != "story" or kind != Power.Kind.PERK, "story excludes perk tickets")
		seen[kind] = true
		previous = kind
		p.begin_stage()
	check(waits.size() > 3 and attempts.size() > 1, "irregular times and kill counts")
	p.clear()
	r.player.hp = 55
	p.spawn(Power.Kind.MEND, hero)
	p.advance(0.3)
	p.advance(4.0)
	check(r.player.hp == 75, "healing rate")
	p.advance(4.0)
	check(r.player.hp == 95 and not p.active(Power.Kind.MEND), "healing stops at 40")
	p._activate(Power.Kind.MEND)
	p.advance(8.1)
	check(r.player.hp == 100, "healing capped")
	r.player.hp = 0
	p._activate(Power.Kind.MEND)
	p.advance(2.0)
	check(r.player.hp == 0 and not p.on_zombie_killed(at), "no reviving or rolling after death")
	r.player.hp = 100
	if id != "story":
		var pending: int = r.perks.pending
		var level: int = r.perks.level
		p.spawn(Power.Kind.PERK, hero)
		p.advance(0.3)
		check(r.perks.pending == pending + 1 and r.perks.level == level and not paused, "one extra choice with no forced pause")
		r._open_perks()
		await process_frame
		check(r.choosing and r.perk_picker.cards.size() == 3, "Q opens three cards")
		r.close_perks_now()
		paused = false
	print("REWARDS ", id, " opener=", Power.IDS[first], " types=", seen.size(), " distinct waits=", waits.size(), " roll counts=", attempts.keys())
	return true
