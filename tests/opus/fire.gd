extends Node
# Fire and explosions: a fuel drum is shot, its fuse burns, it bursts; walkers in the spill catch
# fire and burn to death; the spill dies down and its lights go out. Then a rocket blast and a
# burning-corpse burst. Snapshots follow the blast timeline (NOSNAP=1 skips them and measures
# frame time instead). Run through the test launcher as the "fire" scenario.
var out := ""
var main
var r
var clock := 0.0
var fails := 0
var barrel: RigidBody3D
var blast_at := -1.0
var spot := Vector3.ZERO
var shots := {}
var victims: Array = []
var worst := 0.0
var snapping := OS.get_environment("NOSNAP") != "1"

func _ready():
	# The game pauses itself when its window loses focus (main.gd, FOCUS_OUT). A test window
	# opened behind another one would stop there, so the harness keeps running and resumes.
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	main = Node.new()
	main.set_script(preload("res://game/main.gd"))
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(main)
	main.map_id = OS.get_environment("FIRE_MAP") if OS.get_environment("FIRE_MAP") != "" else "dust"
	main._start()
	r = main.run

func check(ok: bool, name: String):
	print(("PASS " if ok else "FAIL ") + name)
	if not ok: fails += 1

func snap(tag: String):
	if shots.has(tag): return
	shots[tag] = true
	if not snapping: return
	get_viewport().get_texture().get_image().save_png(out + "/" + tag + ".png")
	print("SNAP ", tag)

func spawn_at(at: Vector3):
	r.wave_spawned = 1
	r._spawn_enemy()
	var e = r.enemies[-1]
	e.position = at
	e.reset_physics_interpolation()
	return e

func at_time(t: float, tag: String, base: float) -> bool:
	return base >= 0.0 and clock - base >= t and not shots.has(tag)

func _process(delta):
	if main != null and main.game_paused:
		main._resume()
		print("FOCUS_PAUSE resumed")
	clock += delta
	if not is_instance_valid(r): return
	r.wave_delay = 999.0
	# Keep the player standing without immunity, which would tint the screen with the hurt vignette.
	r.player.hp = 100
	if blast_at >= 0.0 and clock - blast_at > 0.2 and clock - blast_at < 4.0 and not snapping:
		worst = maxf(worst, delta * 1000.0)
		if delta * 1000.0 > 16.0:
			print("SLOW %.2f s after blast: %.1f ms (cards %d, level %d, walkers %d)" % [clock - blast_at, delta * 1000.0, r.fire_fx.sprites.size(), r.perks.level, r.enemies.size()])
	# A freed body compares equal to null, so the setup runs on a flag, not on `barrel`.
	if clock > 1.0 and not shots.has("setup"):
		shots["setup"] = true
		for e in r.enemies.duplicate():
			r.enemies.erase(e); e.queue_free()
		spot = r.player.position + Vector3(4.5, 0, -2.5)
		barrel = r.props.spawn(0, spot)
		for i in 4:
			spawn_at(spot + Vector3(2.0, 0, 0).rotated(Vector3.UP, i * TAU / 4.0))
	if clock > 1.6 and is_instance_valid(barrel) and not shots.has("fuse_lit"):
		shots["fuse_lit"] = true
		for i in 3:
			r.props.shot(barrel, barrel.global_position + Vector3.UP * 0.4, Vector3.RIGHT, 0.2)
		check(r.fire_fx.sprites.size() > 0, "a punctured drum shows a flame jet")
	if shots.has("fuse_lit") and not shots.has("f1_fuse") and clock > 1.95:
		snap("f1_fuse")
	if blast_at < 0.0 and shots.has("fuse_lit") and not r.fire_fx.pools.is_empty():
		blast_at = clock
		check(clock - 1.6 > 0.45 and clock - 1.6 < 0.75, "the drum bursts after its fuse (%.2f s)" % (clock - 1.6))
		check(r.fire_fx.sprites.size() > 15, "fireball, smoke, dust, scorch and spill are drawn (%d cards)" % r.fire_fx.sprites.size())
		check(r.enemies.is_empty(), "walkers next to the drum die in the blast (%d left)" % r.enemies.size())
	for pair in [[0.02, "f2_flash"], [0.1, "f3_fireball"], [0.3, "f4_rolling"], [0.8, "f5_smoke"], [1.6, "f6_spill"], [3.0, "f7_column"], [6.0, "f8_dying"]]:
		if at_time(pair[0], pair[1], blast_at):
			snap(pair[1])
	if at_time(0.5, "victims", blast_at):
		shots["victims"] = true
		var center: Vector3 = r.fire_fx.pools[0].center if not r.fire_fx.pools.is_empty() else spot
		for i in 3:
			victims.append(spawn_at(center + Vector3(0.5, 0, 0).rotated(Vector3.UP, i * TAU / 3.0)))
	if at_time(0.9, "ignite", blast_at):
		shots["ignite"] = true
		var lit := 0
		for v in victims:
			if r.burning.has(v): lit += 1
		check(lit == 3, "walkers in the spill catch fire (%d/3)" % lit)
		check(r.fire_fx.body_flames >= 3, "burning walkers carry flames (%d)" % r.fire_fx.body_flames)
	if at_time(4.6, "burned", blast_at):
		shots["burned"] = true
		var alive := 0
		for v in victims:
			if r.enemies.has(v): alive += 1
		check(alive == 0, "burning walkers die within about three seconds (%d alive)" % alive)
	if at_time(10.5, "out", blast_at):
		shots["out"] = true
		check(r.fire_fx.pools.is_empty(), "the spill burns out")
		var lit := 0
		for light in r.fire_fx.lights:
			if light.visible: lit += 1
		check(lit == 0, "fire lights go dark (%d on)" % lit)
		print("SPRITES ", r.fire_fx.sprites.size())
		check(r.fire_fx.burning_at(spot) == false, "no fire left at the drum")
	if at_time(11.0, "rocket", blast_at):
		shots["rocket"] = true
		shots["rocket_at"] = clock
		r._explode(r.player.position + Vector3(-4, 0, -3), r.BLAST_RADIUS, r.FireFx.Blast.ROCKET)
	if shots.has("rocket_at"):
		var base: float = shots["rocket_at"]
		for pair in [[0.04, "r1_flash"], [0.25, "r2_fireball"], [0.9, "r3_smoke"], [2.0, "r4_after"]]:
			if at_time(pair[0], pair[1], base): snap(pair[1])
		if at_time(3.0, "ember", base):
			shots["ember"] = true
			shots["ember_at"] = clock
			r._ember_burst(r.player.position + Vector3(3, 0, 3))
	if shots.has("ember_at"):
		var base2: float = shots["ember_at"]
		for pair in [[0.08, "e1_burst"], [0.6, "e2_corpse_fire"]]:
			if at_time(pair[0], pair[1], base2): snap(pair[1])
		if at_time(2.0, "done", base2):
			shots["done"] = true
			if not snapping:
				print("BLAST_WORST_FRAME %.1f ms" % worst)
			print("FIRE_DONE fails=%d" % fails)
			get_tree().quit(0)
