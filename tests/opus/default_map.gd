extends Node
# Survival on the default map (Toz Ovası), the path a new player takes. The owner's v16/v17
# suites pin the bounded classic arena, so this covers the streamed world, and also checks
# the fixes from the Fable review: fire does not shield the player from bites, accuracy
# counts trigger pulls, road distance keeps fractions, a blast flash always gets a light,
# and a map card clicked just before OYNA cannot rebuild the menu world over the run.
const WorldMaps := preload("res://game/world_maps.gd")
const FireFx := preload("res://game/fire_fx.gd")
const RunScript := preload("res://game/run.gd")
const SETTINGS := "user://brassfall_settings.cfg"

var out := ""
var main
var r
var fails := 0
var saved_settings := PackedByteArray()
var had_settings := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("go")


func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		fails += 1


func frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func go() -> void:
	out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	# Choosing a map saves settings; keep the player's own file as it was.
	had_settings = FileAccess.file_exists(SETTINGS)
	if had_settings:
		saved_settings = FileAccess.get_file_as_bytes(SETTINGS)
	main = Node.new()
	main.set_script(preload("res://game/main.gd"))
	add_child(main)
	preload("res://tests/opus/focus_guard.gd").attach(main)
	await frames(2)

	# Menu: pick a card, then OYNA while the card's dip to black is still running.
	main.mode = "survival"
	main.map_id = "harbor"
	main._choose_map(WorldMaps.DEFAULT)
	await frames(1)
	main._launch()
	await frames(40)
	while main.screen != "run" or not is_instance_valid(main.run):
		await frames(1)
	# The curtain lifts over 0.7 s once the run is in.
	await get_tree().create_timer(1.2).timeout
	r = main.run
	check(main.map_id == WorldMaps.DEFAULT and WorldMaps.DEFAULT == "dust", "default map is dust and is the one started")
	check(r.world != null, "dust run streams an endless world")
	check(not is_instance_valid(main.backdrop), "no menu world built over the run")
	check(get_viewport().get_camera_3d() == r.camera, "run camera is current")
	check(main.fader.color.a < 0.05 or not main.fader.visible, "loading curtain fully gone (alpha %.2f)" % main.fader.color.a)

	# The streamed world around the start.
	await frames(60)
	check(r.world.chunks.size() > 10, "chunks loaded around the player (%d)" % r.world.chunks.size())
	check(r.world._has_model("rock_b") and r.world._has_model("tyre"), "scanned models ready on dust")
	check(r.props.props.size() > 0, "physics props scattered (%d)" % r.props.props.size())

	# Road distance keeps fractions (it used the integer posmod before).
	var half: float = r.world.BLOCK * 0.5
	check(is_equal_approx(r.world._road_distance(Vector3(0.4, 0, half)), 0.4), "road distance 0.4 m stays 0.4")
	check(is_equal_approx(r.world._road_distance(Vector3(-0.4, 0, half)), 0.4), "road distance is symmetric across the street")

	# Fire does not grant melee immunity.
	r.wave_delay = 999.0
	r.player.hp = 100
	r.immunity = 0.0
	r._damage_player(6, false)
	check(r.player.hp == 94 and r.immunity == 0.0, "fire sting hurts without immunity")
	r._damage_player(18)
	check(r.player.hp == 76 and r.immunity > 0.0, "a bite right after a fire sting still lands")
	r._damage_player(18)
	check(r.player.hp == 76, "melee is still paced by its own immunity")
	r.player.hp = 100
	r.immunity = 0.0

	# Accuracy: one hit per trigger pull, however many pellets or bodies it touches.
	var shots_before: int = r.shots_fired
	var hits_before: int = r.hits_landed
	var pellet = RunScript.Projectile.new()
	pellet.salvo = 9001
	for i in 8:
		r._count_hit(pellet)
	pellet.salvo = 9002
	r._count_hit(pellet)
	check(r.hits_landed - hits_before == 2, "eight pellets of one salvo count once (%d)" % (r.hits_landed - hits_before))
	check(shots_before == 0 and hits_before == 0, "warm-up shots left out of the stats (shots %d hits %d)" % [shots_before, hits_before])
	r.hits_landed = hits_before

	# Lights: three burning pools, then a blast still gets its flash.
	var spot: Vector3 = r.player.global_position + Vector3(9, 0, 9)
	for i in 3:
		r.fire_fx.explosion(spot + Vector3(i * 4.0, 0, 0), 2.0, FireFx.Blast.FUEL)
	await frames(3)
	r.fire_fx.explosion(spot + Vector3(0, 0, 6), 2.0, FireFx.Blast.ROCKET)
	await frames(1)
	var flashing := 0
	for flash in r.fire_fx.flashes:
		if flash.light != null:
			flashing += 1
	check(flashing > 0, "blast flash has a light while three pools burn (%d)" % flashing)

	# A short real fight on the default map: four walkers placed 6-8 m out.
	r.wave = 1
	r.wave_spawned = 1
	var home: Vector3 = r.player.position
	for i in 4:
		r._spawn_enemy()
		var walker = r.enemies[-1]
		var angle := -0.6 + i * 0.4
		walker.position = home + Vector3(sin(angle), 0, -cos(angle)) * (6.0 + i * 0.6)
		walker.reset_physics_interpolation()
	var watch := 0
	while r.kill_count < 3 and watch < 1800 and not r.ended:
		# A level-up deals cards and pauses; take the first one like a player would.
		if r.choosing and r.perk_picker.cards.size() > 0:
			Input.action_release("fire")
			await get_tree().create_timer(0.6).timeout
			r.perk_picker._choose(r.perk_picker.cards[0])
			await frames(2)
		var target = null
		var best := INF
		for enemy in r.enemies:
			if is_instance_valid(enemy) and enemy.hp > 0:
				var d: float = enemy.position.distance_to(r.player.position)
				if d < best:
					best = d
					target = enemy
		r.immunity = 999.0
		r.player.hp = 100
		r.ammo[r.loadout] = 99
		if r.fire_lock:
			# After a pause the trigger must be let go once before it fires again.
			Input.action_release("fire")
		elif target != null:
			get_viewport().warp_mouse(r.camera.unproject_position(target.position + Vector3.UP * 1.1))
			Input.action_press("fire")
		else:
			Input.action_release("fire")
		if watch % 300 == 0:
			print("FIGHT t%d enemies %d nearest %.1f lock %s paused %s choosing %s ammo %d reload %.2f delay %.2f wave %d shots %d" % [watch, r.enemies.size(), best, r.fire_lock, get_tree().paused, r.choosing, r.ammo[r.loadout], r.reload_delay, r.fire_delay, r.wave, r.shots_fired])
		await frames(1)
		watch += 1
	Input.action_release("fire")
	check(r.kill_count >= 3, "killed %d on dust" % r.kill_count)
	check(r.shots_fired > 0 and r.hits_landed <= r.shots_fired, "accuracy within 0..100%% (%d/%d)" % [r.hits_landed, r.shots_fired])
	var shot := get_viewport().get_texture().get_image()
	shot.save_png(out.path_join("default_map.png"))

	if had_settings:
		var file := FileAccess.open(SETTINGS, FileAccess.WRITE)
		file.store_buffer(saved_settings)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	print("DEFAULT_MAP_DONE fails=%d" % fails)
	get_tree().quit(1 if fails > 0 else 0)
