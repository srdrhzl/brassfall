extends Node3D

signal finished(victory: bool, score: int, wave: int)

const Story := preload("res://game/story.gd")
const Survival := preload("res://game/survival.gd")
const Scenery := preload("res://game/scenery.gd")
const ReferenceStage := preload("res://game/reference_stage.gd")
const ActorArt := preload("res://game/actor_art.gd")
const MocapHero := preload("res://game/mocap_hero.gd")
const MocapZombie := preload("res://game/mocap_zombie.gd")
const ProjectileFX := preload("res://game/projectile_fx.gd")
const ProjectileSurfaces := preload("res://game/projectile_surfaces.gd")
const CombatAudio := preload("res://game/combat_audio.gd")
const DeathVisual := preload("res://game/death_visual.gd")
const CORPSE_LIMIT := 16
enum HitRegion { LEFT_CALF = -1, TORSO = 0, RIGHT_CALF = 1, HEAD = 2, LEFT_FOREARM = 3, RIGHT_FOREARM = 4, LEFT_UPPER_ARM = 5, RIGHT_UPPER_ARM = 6, LEFT_THIGH = 7, RIGHT_THIGH = 8 }

const HEAD_DAMAGE_SCALE := 2.20
const ARM_DAMAGE_SCALE := 0.74
const ARM_BREAK_DAMAGE := 24
const LEG_DAMAGE_SCALE := 0.48
const LEG_BREAK_DAMAGE := 20
const ARENA := Vector2(12.0, 8.0)
const WALK_SPEED := 2.35
const JOG_SPEED := 5.2
const PLAYER_ACCELERATION := 28.0
const PLAYER_BRAKING := 35.0
const JOG_ENTER_SPEED := 2.75
const JOG_EXIT_SPEED := 2.47
const FIGHTER_MODEL_SCALE := 1.43
const FALLBACK_WALK_CYCLE := 0.42
const FALLBACK_CHASE_CYCLE := 0.70
const RELAY_LOCATIONS := [Vector3(-5.0, 0, -2.1), Vector3(0, 0, 1.3), Vector3(5.4, 0, -2.8), Vector3(-0.9, 0, -4.5)]
const EXTRACTION := Vector3(8.4, 0, 4.7)
enum Loadout { HEAVY_SHOTGUN, AR, MICRO_SMG, SMG, SCOPED_AR, MG, ROCKET, TURRET, G18, DESERT_EAGLE, DOUBLE_BARREL, PUMP }
const LOADOUT_NAMES := ["SPAS-12", "AK-47", "MAC-10", "PP-19-01 Vityaz", "Dürbünlü AR", "SAKIN MG38", "RPG-7", "Sabit taret", "G18", "Desert Eagle", "Çift namlulu", "Av tüfeği"]
const CAPACITY := [4, 24, 32, 30, 24, 60, 1, 60, 17, 7, 2, 5]
const DAMAGE_POINTS := [10, 6, 2, 4, 6, 6, 10, 10, 5, 5, 10, 10]
const RATE_FACTOR := [1.0, 2.0, 3.0, 2.0, 2.0, 1.0, 1.0, 2.0, 1.0, 1.0, 1.0, 1.0]
const BLAST_RADIUS := 5.0
const HIT_RADIUS := 0.47
const WALKER_RADIUS := 0.42
const PELLET_SPEEDS := [23.0, 24.2, 22.5, 21.6, 24.6]
const RICOCHET_OFFSET := 0.028
const RICOCHET_SPEED := 0.61
const RICOCHET_REACH := 3.6
const RICOCHET_DAMAGE := 0.45
const SHOT_INTERVALS := [0.63, 0.11]
const SHOTGUN_EJECT_TIME := 0.25
const SHOTGUN_CYCLE_TIME := 0.45
const POINT_BLANK := 2.0
const DISTANT := 5.0
const BULLET_HEIGHT := 1.37
const TORSO_HALF_HEIGHT := 0.60
const MOUSE_AIM_GRACE := 1.2
# Contact phases by hand, left then right. The crawler's left hand supports the body.
const UPRIGHT_HAND_CONTACT := [Vector2(0.48, 0.70), Vector2(0.065, 0.21)]
const CRAWL_HAND_CONTACT := [Vector2.ZERO, Vector2(0.43, 0.72)]
const LEGACY_CRAWL_HAND_CONTACT := [Vector2(0.43, 0.72), Vector2(0.43, 0.72)]
const FALLBACK_HAND_CONTACT := [Vector2(0.35, 0.64), Vector2(0.35, 0.64)]
const ACCENT := Color("#efaa68")
const MINT := Color("#82d6ba")
const INK := Color("#172126")
const WHITE := Color("#f2ede1")

class Fighter extends Node3D:
	var body: Node3D
	var visual_actor: Node3D
	var mocap: MocapHero
	var zombie_rig: MocapZombie
	var carried_rifle: Node3D
	var left_leg: Node3D
	var right_leg: Node3D
	var left_arm: Node3D
	var right_arm: Node3D
	var hp: int
	var officer := false
	var gait := 0.0
	var stride := 0.0
	var pace := 1.0
	var attack := 0.0
	var hunger := 0.0
	var chasing := false
	var crawling := false
	var missing_leg := 0
	var crawl_applied := false
	var swing_time := -1.0
	var swing_duration := 0.9
	var swing_connected := false
	var swing_hands := PackedVector3Array()
	var attack_cooldown := 0.0
	var stagger := 0.0
	var last_hit_salvo := -1
	var left_arm_damage := 0
	var right_arm_damage := 0
	var left_leg_damage := 0
	var right_leg_damage := 0


class Projectile:
	var position: Vector3
	var segment_origin: Vector3
	var shot_position: Vector3
	var direction: Vector3
	var traveled := 0.0
	var speed: float
	var reach: float
	var salvo: int
	var pellet: int
	var pellet_count: int
	var tracer: ProjectileFX.Tracer
	var ricocheted := false
	var loadout := Loadout.AR
	var spread_applied := false
	var hits := 0
	var trail_clock := 0.0

var mode := "story"
var chapter_index := 0

var chapter: Dictionary
var wave := 1
var score := 0
var wave_spawned := 0
var wave_quota := 0
var chapter_wave_size := 0
var wave_delay := 1.4
var spawn_delay := 0.1
var waiting_relay := false
var extracting := false
var ended := false
var immunity := 0.0
var fire_delay := 0.0
var recoil := 0.0
var reload_delay := 0.0
var shotgun_cycle := -1.0
var shotgun_exit := Transform3D.IDENTITY
var shotgun_carrier_velocity := Vector3.ZERO
var selected_weapon := 0
var loadout := Loadout.HEAVY_SHOTGUN
var ammo := CAPACITY.duplicate()
var trial_meshes: Dictionary = {}
var display_mesh: MeshInstance3D
var has_rifle := false
var aim := Vector3(0, 0, -1)
var player_velocity := Vector3.ZERO
var player_jogging := false
var using_pad := false
var aiming_at_cursor := false
var cursor_target := Vector3.ZERO
var weapon_target := Vector3.ZERO
var last_mouse_aim := -MOUSE_AIM_GRACE
var salvo := 0
var using_reference_stage := false
var using_coastal_plate := false
var feedback := ""
var feedback_time := 0.0
var age := 0.0
var random := RandomNumberGenerator.new()
var materials: Dictionary = {}
var box_geometry := BoxMesh.new()
var sphere_geometry := SphereMesh.new()
var limb_geometry := CapsuleMesh.new()
var enemies: Array[Fighter] = []
var projectiles: Array[Projectile] = []
var combat_glow := preload("res://game/combat_glow.gd").new()
var gun_vfx := preload("res://game/gun_vfx.gd").new()
var casings := preload("res://game/casings.gd").new()
var casing_audio := preload("res://game/casing_audio.gd").new()
var projectile_fx: ProjectileFX
var projectile_surfaces: ProjectileSurfaces
var coastal_rocks: Node3D
var effects: Array[Dictionary] = []
var corpses: Array[Node3D] = []
var detached_limbs: Array[Node3D] = []
var relays: Array[Node3D] = []
var relay_lights: Array[MeshInstance3D] = []
var relay_tags: Array[Label3D] = []
var player: Fighter
var camera: Camera3D
var weapon: Node3D
var muzzle_marker: Node3D
var rifle_drop: Node3D
var infected_audio := preload("res://game/infected_audio.gd").new()
var footsteps := preload("res://game/footsteps.gd").new()
var rifle_drop_model: Node3D
var extraction_marker: Node3D
var shot_voices: Array[AudioStreamPlayer] = []
var impact_voice: AudioStreamPlayer2D
var splash_voice: AudioStreamPlayer2D
var reload_sound: AudioStreamPlayer
var relay_sound: AudioStreamPlayer
var stage_hud: Label
var counter_hud: Label
var goal_hud: Label
var help_hud: Label
var ammo_hud: Label
var health_hud: Label
var health_bar: ProgressBar
var hit_vignette: ColorRect
var crosshair: Label


func _ready() -> void:
	random.randomize()
	sphere_geometry.radial_segments = 12
	sphere_geometry.rings = 6
	limb_geometry.radial_segments = 10
	limb_geometry.rings = 5
	var chapters: Array = Story.chapters()
	chapter = chapters[clampi(chapter_index, 0, chapters.size() - 1)]
	chapter_wave_size = _story_wave_size(chapters)
	var tint: Color = chapter.color if mode == "story" else Color("#537e7d")
	_create_camera()
	var layout := int(chapter.layout) if mode == "story" else 0
	var plate_size := ReferenceStage.build(self, camera, layout)
	using_reference_stage = plate_size != Vector2.ZERO
	projectile_surfaces = ProjectileSurfaces.new(layout, camera, plate_size)
	using_coastal_plate = layout == 0 and using_reference_stage
	if using_coastal_plate:
		coastal_rocks = Node3D.new()
		coastal_rocks.name = "Painted rock colliders"
		add_child(coastal_rocks)
		_update_coastal_rocks()
		get_viewport().size_changed.connect(_update_coastal_rocks)
	if not using_reference_stage:
		Scenery.build(self, layout, tint, ARENA)
	projectile_fx = ProjectileFX.new()
	projectile_fx.camera = camera
	add_child(projectile_fx)
	combat_glow.camera = camera
	combat_glow.reference_stage = using_reference_stage
	add_child(combat_glow)
	add_child(gun_vfx)
	add_child(casings)
	add_child(casing_audio)
	casings.casing_contact.connect(_on_casing_contact)
	projectile_fx.surface_at = projectile_surfaces.floor_at
	add_child(infected_audio)
	add_child(footsteps)
	player = _create_fighter(false, true)
	player.position = Vector3(-3.8, 0, 6.5) if using_coastal_plate else Vector3(-1.2, 0, 4.2)
	_set_weapon(0)
	_aim_weapon()
	if mode == "story":
		_create_objectives()
	_create_hud()
	_create_audio()
	_prepare_wave()
	_update_hud()


func _update_coastal_rocks() -> void:
	for rock in coastal_rocks.get_children():
		coastal_rocks.remove_child(rock)
		rock.queue_free()
	projectile_surfaces.add_coastal_rocks(coastal_rocks)


func _exit_tree() -> void:
	for voice in shot_voices:
		voice.stop()
	for voice in [reload_sound, relay_sound, impact_voice, splash_voice]:
		if is_instance_valid(voice):
			voice.stop()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion and absf(event.axis_value) > 0.32:
		using_pad = true
	elif event is InputEventJoypadButton and event.pressed:
		using_pad = true
	elif event is InputEventMouseMotion and event.relative.length_squared() > 0.25:
		using_pad = false
		last_mouse_aim = age
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		using_pad = false
		last_mouse_aim = age
	elif event is InputEventKey and event.pressed:
		using_pad = false
		if not event.echo and not ended and event.keycode >= KEY_F1 and event.keycode <= KEY_F12:
			var slot := int(event.keycode - KEY_F1)
			_set_weapon(0 if _is_shotgun(slot) else 1, slot)
			_show_feedback(LOADOUT_NAMES[slot])
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if ended:
		return
	age += delta
	immunity = maxf(0.0, immunity - delta)
	recoil = move_toward(recoil, 0.0, delta * 5.8)
	feedback_time = maxf(0.0, feedback_time - delta)
	_move_player(delta)
	combat_glow.advance(delta)
	_process_effects(delta)
	_process_projectiles(delta)
	if ended:
		return
	_process_weapon(delta)
	if ended:
		return
	_process_wave(delta)
	_move_enemies(delta)
	projectile_fx.advance(delta)
	_update_hud()


func _create_camera() -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 21.0
	camera.position = Vector3(11, 16, 13)
	camera.far = 100.0
	add_child(camera)
	camera.look_at(Vector3(0, 0.15, 0))
	camera.make_current()


func _screen_direction(direction: Vector2) -> Vector3:
	var right := camera.global_basis.x
	var down := Vector3(camera.global_basis.z.x, 0, camera.global_basis.z.z).normalized()
	return right * direction.x + down * direction.y


func _move_player(delta: float) -> void:
	var movement := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var aim_stick := Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down", 0.23)
	var max_speed := JOG_SPEED if Input.is_action_pressed("sprint") else WALK_SPEED
	if loadout == Loadout.TURRET:
		movement = Vector2.ZERO
		player_velocity = Vector3.ZERO
	var target_velocity := _screen_direction(movement) * max_speed
	var rate := PLAYER_ACCELERATION
	if target_velocity.length_squared() < player_velocity.length_squared() or target_velocity.dot(player_velocity) < 0.0:
		rate = PLAYER_BRAKING
	player_velocity = player_velocity.move_toward(target_velocity, rate * delta)
	var previous_position := player.position
	_move_in_arena(player, player_velocity * delta, 0.5)
	var step := player.position - previous_position
	player_velocity = step / delta
	var speed := player_velocity.length()
	player_jogging = speed > (JOG_EXIT_SPEED if player_jogging else JOG_ENTER_SPEED)
	aiming_at_cursor = false
	if aim_stick.length_squared() > 0.01:
		var pitch := maxf(0.1, absf(camera.global_basis.z.y))
		aim = _screen_direction(Vector2(aim_stick.x, aim_stick.y / pitch)).normalized()
	elif not using_pad and (age - last_mouse_aim < MOUSE_AIM_GRACE or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		aiming_at_cursor = true
		var target_height := player.global_position.y + BULLET_HEIGHT
		cursor_target = _cursor_aim_point(get_viewport().get_mouse_position(), target_height, true)
		var offset := cursor_target - player.global_position
		offset.y = 0.0
		if offset.length_squared() > 0.09:
			aim = offset.normalized()
	elif step.length_squared() > 0.00001:
		aim = step.normalized()
	player.rotation.y = atan2(-aim.x, -aim.z)
	if is_instance_valid(player.mocap):
		player.mocap.move(global_basis * step, player_jogging, delta)
		return
	_animate_fighter(player, clampf(speed / max_speed, 0.0, 1.0), delta)
	player.body.rotation.x = recoil * 0.12
	weapon.position.z = (-0.28 + recoil * 0.23) * FIGHTER_MODEL_SCALE
	weapon.rotation = Vector3(sin(maxf(0.0, reload_delay) * 4.2) * 0.31 + recoil * 0.16, 0.0, 0.0)


func _cursor_aim_point(point: Vector2, muzzle_height: float, ground_on_miss := false) -> Vector3:
	var ray := camera.project_ray_normal(point)
	var origin := camera.project_ray_origin(point)
	var nearest := INF
	var midpoint := 0.0
	for enemy in enemies:
		var interval := _shot_interval(origin, ray, enemy)
		if interval.x < nearest:
			nearest = interval.x
			midpoint = (interval.x + interval.y) * 0.5
	var pick := PhysicsRayQueryParameters3D.create(origin, origin + ray * camera.far, ProjectileSurfaces.LAYER)
	var surface := get_world_3d().direct_space_state.intersect_ray(pick)
	if not surface.is_empty() and origin.distance_to(surface.position) < nearest:
		return Vector3(surface.position) - Vector3(surface.normal) * 0.06
	if nearest < INF:
		return origin + ray * midpoint
	var intersection: Variant = Plane(Vector3.UP, ProjectileFX.FLOOR_Y if ground_on_miss else muzzle_height).intersects_ray(origin, ray)
	if intersection is Vector3:
		return intersection
	return player.global_position + aim * 3.5 + Vector3.UP * BULLET_HEIGHT


func _directional_aim_point(muzzle_height: float) -> Vector3:
	var origin := player.global_position
	var target := origin + aim * 3.5
	target.y = muzzle_height
	var nearest := 16.0 if selected_weapon == 1 else 8.0
	for enemy in enemies:
		var offset := enemy.global_position - origin
		offset.y = 0.0
		var ahead := aim.dot(offset)
		var miss := offset - aim * ahead
		var radius := HIT_RADIUS if enemy.officer else WALKER_RADIUS
		if ahead > 0.0 and ahead < nearest and miss.length_squared() < radius * radius:
			nearest = ahead
			target = origin + aim * ahead
			target.y = _hit_center(enemy).y
			if Input.is_action_pressed("aim_head"):
				target = _head_target(enemy).origin
			elif Input.is_action_pressed("aim_low") and not enemy.crawling:
				var aim_line := target
				var best_offset := INF
				for side in [-1, 1]:
					var joints := _leg_segment(enemy, side)
					if joints.size() != 2:
						continue
					var calf := (joints[0] + joints[1]) * 0.5
					var lateral := Vector2(aim_line.x - calf.x, aim_line.z - calf.z).length_squared()
					if lateral < best_offset:
						best_offset = lateral
						target = calf
	return target


func _move_in_arena(fighter: Fighter, amount: Vector3, margin: float) -> void:
	var next := fighter.position + amount
	var west_edge := -ARENA.x + (0.7 if using_coastal_plate else 0.0)
	fighter.position.x = clampf(next.x, west_edge + margin, ARENA.x - margin)
	fighter.position.z = clampf(next.z, -ARENA.y + margin, ARENA.y - margin)


func _process_weapon(delta: float) -> void:
	if fire_delay > 0.0:
		fire_delay -= delta
	if Input.is_action_just_pressed("switch_weapon") and has_rifle:
		_set_weapon(1 - selected_weapon)
	if Input.is_action_just_pressed("interact"):
		if is_instance_valid(rifle_drop) and player.position.distance_to(rifle_drop.position) < 1.65:
			rifle_drop.queue_free()
			rifle_drop = null
			has_rifle = true
			_set_weapon(1)
			_show_feedback("Otomatik tüfek alındı")
		elif waiting_relay and player.position.distance_to(_relay_for_wave()) < 1.5:
			_activate_relay()
		elif extracting and player.position.distance_to(EXTRACTION) < 1.8:
			_finish(true)
			return
	if reload_delay > 0.0:
		reload_delay -= delta
		if reload_delay <= 0.0:
			ammo[loadout] = CAPACITY[loadout]
	if Input.is_action_just_pressed("reload"):
		_start_reload()
	_aim_weapon()
	_advance_shotgun_cycle(delta)
	if Input.is_action_pressed("fire") and fire_delay <= 0.000001 and reload_delay <= 0.0:
		if ammo[loadout] == 0:
			_start_reload()
		else:
			_fire()
	fire_delay = maxf(0.0, fire_delay)


func _start_reload() -> void:
	if loadout == Loadout.TURRET or reload_delay > 0.0 or ammo[loadout] == CAPACITY[loadout]:
		return
	reload_delay = CombatAudio.RELOAD_TIMES[selected_weapon]
	reload_sound.stream = CombatAudio.reload_clip(selected_weapon == 1)
	reload_sound.play()


func _fire() -> void:
	ammo[loadout] -= 1
	var rifle := selected_weapon == 1
	combat_glow.shot_fired(rifle)
	fire_delay += (0.90 if loadout == Loadout.ROCKET else float(SHOT_INTERVALS[selected_weapon])) / float(RATE_FACTOR[loadout])
	recoil = 0.46 if rifle else 1.0
	shot_voices[selected_weapon].play()
	var muzzle := _weapon_muzzle()
	var shot_direction := -muzzle_marker.global_basis.z.normalized()
	var port := _ejection_port(rifle)
	if rifle:
		casings.eject(port, true, player_velocity)
	else:
		shotgun_cycle = 0.0
		shotgun_exit = port
		shotgun_carrier_velocity = player_velocity
	salvo += 1
	var count := 1 if rifle else PELLET_SPEEDS.size()
	for index in count:
		_launch_projectile(muzzle, shot_direction, rifle, index, count)
	if is_instance_valid(player.mocap):
		player.mocap.play_shot(rifle)
	_muzzle_flash(muzzle, shot_direction, rifle)


func _ejection_port(rifle: bool) -> Transform3D:
	# Offset in barrel coordinates so the port stays on the receiver while aiming up or down.
	var offset := Vector3(0.071, -0.044, 0.48) if rifle else Vector3(0.062, -0.019, 0.56)
	return Transform3D(muzzle_marker.global_basis.orthonormalized(), muzzle_marker.to_global(offset))


func _advance_shotgun_cycle(delta: float) -> void:
	if shotgun_cycle < 0.0:
		return
	if selected_weapon == 0:
		shotgun_exit = _ejection_port(false)
		shotgun_carrier_velocity = player_velocity
	var previous := shotgun_cycle
	shotgun_cycle = minf(shotgun_cycle + delta, SHOTGUN_CYCLE_TIME)
	var pull := smoothstep(0.11, SHOTGUN_EJECT_TIME, shotgun_cycle)
	var close := smoothstep(SHOTGUN_EJECT_TIME, SHOTGUN_CYCLE_TIME, shotgun_cycle)
	var pump := weapon.get_node_or_null(^"Pump") as Node3D
	if pump != null:
		var rest := -0.403 if is_instance_valid(player.mocap) else -0.42
		pump.position.z = rest + 0.093 * (pull - close)
	if previous < SHOTGUN_EJECT_TIME and shotgun_cycle >= SHOTGUN_EJECT_TIME:
		casings.eject(shotgun_exit, false, shotgun_carrier_velocity)
	if shotgun_cycle >= SHOTGUN_CYCLE_TIME:
		shotgun_cycle = -1.0


func _muzzle_flash(muzzle: Vector3, shot_direction: Vector3, rifle: bool) -> void:
	gun_vfx.fire_muzzle(muzzle, shot_direction, rifle, muzzle_marker, using_reference_stage)


func _weapon_muzzle() -> Vector3:
	return muzzle_marker.global_position


func _aim_weapon() -> void:
	var muzzle := _weapon_muzzle()
	weapon_target = cursor_target if aiming_at_cursor else _directional_aim_point(muzzle.y)
	var mocap := player.mocap
	var pivot := mocap.aim_pivot() if is_instance_valid(mocap) else weapon.global_position
	var offset := muzzle - pivot
	var axis := -muzzle_marker.global_basis.z.normalized()
	var target := weapon_target - pivot
	if target.is_zero_approx():
		target = aim
	# Find a point on the bore at the same radius from the pivot as the target.
	# Rotating that radius onto the target aims the offset muzzle without moving the grip.
	var reach := maxf(target.length(), (offset + axis * 0.02).length())
	var along := offset.dot(axis)
	var lateral_squared := offset.length_squared() - along * along
	var bore := offset + axis * (sqrt(maxf(0.0, reach * reach - lateral_squared)) - along)
	var swing := Basis(Quaternion(bore.normalized(), target.normalized()))
	if is_instance_valid(mocap):
		mocap.rotate_upper_body(swing)
	else:
		weapon.global_basis = swing * weapon.global_basis


func _launch_projectile(muzzle: Vector3, direction: Vector3, rifle: bool, index: int, count: int) -> void:
	var projectile := Projectile.new()
	projectile.shot_position = player.global_position
	projectile.loadout = loadout
	projectile.position = muzzle
	projectile.segment_origin = muzzle
	projectile.direction = direction
	projectile.speed = 31.0 if rifle else PELLET_SPEEDS[index]
	projectile.reach = 16.0 if rifle else 8.0
	if loadout == Loadout.ROCKET:
		projectile.direction = muzzle.direction_to(weapon_target)
		projectile.reach = muzzle.distance_to(weapon_target)
		projectile.speed = 12.0
	projectile.salvo = salvo
	projectile.pellet = index
	projectile.pellet_count = count
	if index == 0:
		projectile.tracer = projectile_fx.add_tracer(muzzle, rifle, true)
		combat_glow.begin_projectile(projectile.tracer.get_instance_id(), muzzle, direction, rifle, true)
	projectiles.append(projectile)


func _process_projectiles(delta: float) -> void:
	for index in range(projectiles.size() - 1, -1, -1):
		var projectile := projectiles[index]
		var remaining_time := delta
		while remaining_time > 0.0:
			var speed := projectile.speed
			var previous_distance := projectile.traveled
			if not _advance_projectile(projectile, remaining_time):
				projectiles.remove_at(index)
				break
			# A second sweep in the same tick uses only the time left after the bounce.
			if projectile.speed == speed and projectile.traveled - previous_distance >= speed * remaining_time - 0.00001:
				break
			if projectile.traveled <= previous_distance and projectile.hits == 0:
				break
			remaining_time -= (projectile.traveled - previous_distance) / speed


func _advance_projectile(projectile: Projectile, delta: float) -> bool:
	var direction := projectile.direction
	var start := projectile.position
	var step := minf(projectile.speed * delta, projectile.reach - projectile.traveled)
	if step <= 0.0:
		_finish_tracer(projectile)
		return false
	if projectile.loadout == Loadout.ROCKET:
		return _advance_rocket(projectile, step, delta)
	var straight_range := POINT_BLANK if _is_shotgun(projectile.loadout) else DISTANT
	if projectile.loadout != Loadout.SCOPED_AR and not projectile.spread_applied:
		if projectile.traveled < straight_range - 0.00001:
			step = minf(step, straight_range - projectile.traveled)
		else:
			var yaw := random.randf_range(-0.034, 0.034)
			if _is_shotgun(projectile.loadout):
				yaw = lerpf(-0.12, 0.12, float(projectile.pellet) / maxi(1, projectile.pellet_count - 1))
			direction = direction.rotated(Vector3.UP, yaw).normalized()
			projectile.direction = direction
			projectile.segment_origin = start
			projectile.spread_applied = true
	var contact := _surface_contact(start, direction, step)
	if not contact.is_empty():
		var point: Vector3 = contact.position
		step = clampf((point - start).dot(direction), 0.0, step)

	# Bound the full horizontal sweep, including the extended crawl pose.
	var end := start + direction * step
	var sweep := Rect2(Vector2(start.x, start.z), Vector2.ZERO).expand(Vector2(end.x, end.z)).grow(3.0)
	var target: Fighter
	var hit_region := HitRegion.TORSO
	for enemy in enemies:
		var at := enemy.global_position
		if not sweep.has_point(Vector2(at.x, at.z)):
			continue
		var interval := _shot_interval(start, direction, enemy)
		if interval.x < step or (contact.is_empty() and interval.x == step):
			step = interval.x
			target = enemy
			hit_region = int(interval.z)

	projectile.position = start + direction * step
	projectile.traveled += step
	if projectile.tracer != null:
		projectile.tracer.draw_segment(projectile.segment_origin, projectile.position)
		combat_glow.move_projectile(projectile.tracer.get_instance_id(), projectile.position, direction)
	if is_instance_valid(target):
		if projectile.loadout == Loadout.TURRET:
			projectile.hits += 1
			_kill(target, projectile.direction, projectile.position, false, DeathVisual.Part.LEFT_ARM)
			if projectile.hits < 5 and projectile.traveled < projectile.reach:
				return true
			_finish_tracer(projectile)
			return false
		_projectile_impact(projectile, target, projectile.position, hit_region)
		_finish_tracer(projectile)
		return false
	if not contact.is_empty():
		return _strike_surface(projectile, contact.normal, contact.surface)
	if projectile.traveled >= projectile.reach:
		_finish_tracer(projectile)
		return false
	return true


func _advance_rocket(projectile: Projectile, step: float, delta: float) -> bool:
	projectile.position += projectile.direction * step
	projectile.traveled += step
	if projectile.tracer != null:
		projectile.tracer.draw_segment(projectile.position - projectile.direction * minf(0.95, projectile.traveled), projectile.position)
		combat_glow.move_projectile(projectile.tracer.get_instance_id(), projectile.position, projectile.direction)
	projectile.trail_clock -= delta
	if projectile.trail_clock <= 0.0:
		projectile.trail_clock = 0.045
		var plume := _mesh(self, sphere_geometry, to_local(projectile.position), Vector3.ONE * 0.18, _material(Color("#99948c")))
		effects.append({"node": plume, "time": 0.42, "kind": "rocket_smoke"})
		var flame := _mesh(self, sphere_geometry, to_local(projectile.position), Vector3.ONE * 0.23, _material(Color("#ffb34f"), true))
		effects.append({"node": flame, "time": 0.07, "kind": "rocket_flame"})
	if projectile.traveled < projectile.reach - 0.00001:
		return true
	var center := projectile.position
	var ground := Vector2(center.x, center.z)
	for enemy: Fighter in enemies.duplicate():
		var at := enemy.global_position
		if ground.distance_to(Vector2(at.x, at.z)) <= BLAST_RADIUS:
			_kill(enemy, (at - center + Vector3.UP * 0.1).normalized(), at)
	var player_at := player.global_position
	var distance := ground.distance_to(Vector2(player_at.x, player_at.z))
	if distance < BLAST_RADIUS:
		_damage_player(maxi(1, roundi(45.0 * (1.0 - distance / BLAST_RADIUS))))
	combat_glow.impact(center, Vector3.UP, &"stone")
	_add_sparks(to_local(center), Vector3(0.6, 0.8, 0.0), 18)
	var fireball := _mesh(self, sphere_geometry, to_local(center), Vector3.ONE * 1.4, _material(Color("#ff9c43"), true))
	effects.append({"node": fireball, "time": 0.22, "kind": "rocket_blast"})
	_finish_tracer(projectile)
	return false


func _surface_contact(start: Vector3, direction: Vector3, step: float) -> Dictionary:
	var contact := {}
	if direction.y < -0.0001:
		var floor_distance := maxf(0.0, (start.y - ProjectileFX.FLOOR_Y) / -direction.y)
		if floor_distance <= step:
			step = floor_distance
			var point := start + direction * step
			contact = {"position": point, "normal": Vector3.UP, "surface": projectile_surfaces.floor_at(point)}
	if step <= 0.0:
		return contact
	var ray := PhysicsRayQueryParameters3D.create(start, start + direction * step, ProjectileSurfaces.LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		contact = {"position": hit.position, "normal": hit.normal, "surface": hit.collider.get_meta(&"projectile_surface", ProjectileSurfaces.STONE)}
	return contact


func _strike_surface(projectile: Projectile, normal: Vector3, surface: StringName) -> bool:
	var point := projectile.position
	var outgoing := projectile.direction.bounce(normal).normalized()
	var incidence := -projectile.direction.dot(normal)
	var hard := surface != ProjectileSurfaces.EARTH
	if projectile.pellet == 0:
		combat_glow.impact(point, normal, surface)
		var surface_basis := Basis(Quaternion(Vector3.UP, normal))
		if surface != ProjectileSurfaces.METAL:
			gun_vfx.burst("Impact_Concrete" if hard else "Impact_Dirt", point, surface_basis)
		if hard:
			var tangent := outgoing.slide(normal).normalized()
			if tangent.is_zero_approx():
				tangent = surface_basis.x
			var spark_basis := Basis(tangent, normal, tangent.cross(normal))
			if not gun_vfx.burst("Ricochet_Sparks", point, spark_basis):
				_add_sparks(to_local(point), global_basis.inverse() * outgoing, 3)
	var had_tracer := projectile.tracer != null
	_finish_tracer(projectile)
	if projectile.loadout == Loadout.TURRET or not hard or projectile.ricocheted or incidence <= 0.025 or incidence >= 0.57 or projectile.reach - projectile.traveled <= RICOCHET_OFFSET:
		return false
	projectile.ricocheted = true
	projectile.direction = outgoing
	projectile.speed *= RICOCHET_SPEED
	projectile.reach = minf(projectile.reach, projectile.traveled + RICOCHET_REACH)
	projectile.position = point + normal * RICOCHET_OFFSET
	projectile.segment_origin = projectile.position
	if had_tracer:
		projectile.tracer = projectile_fx.add_tracer(projectile.position, false, false)
		combat_glow.begin_projectile(projectile.tracer.get_instance_id(), projectile.position, outgoing, projectile.pellet_count == 1, false)
	return true


func _finish_tracer(projectile: Projectile) -> void:
	if projectile.tracer != null:
		combat_glow.end_projectile(projectile.tracer.get_instance_id())
		effects.append({"node": projectile.tracer, "time": ProjectileFX.TRACER_FADE, "kind": "tracer"})
		projectile.tracer = null


func _hit_center(enemy: Fighter) -> Vector3:
	if is_instance_valid(enemy.zombie_rig):
		var segments := enemy.zombie_rig.torso_segment()
		if segments.size() == 2:
			return (segments[0] + segments[1]) * 0.5
	if enemy.crawling:
		return enemy.to_global(Vector3(0.0, 0.47, -0.22))
	return enemy.global_position + Vector3.UP * 1.34


func _head_target(enemy: Fighter) -> Transform3D:
	if is_instance_valid(enemy.zombie_rig):
		return enemy.zombie_rig.head_target()
	if is_instance_valid(enemy.visual_actor) and enemy.visual_actor.visible:
		return enemy.visual_actor.call("head_target")
	var basis := enemy.body.global_basis.orthonormalized()
	var center := enemy.body.to_global(Vector3(0.0, 1.43, -0.065))
	return Transform3D(basis, center)


func _body_interval(origin: Vector3, direction: Vector3, enemy: Fighter) -> Vector2:
	var radius := HIT_RADIUS if enemy.officer else WALKER_RADIUS
	if is_instance_valid(enemy.zombie_rig):
		var segments := enemy.zombie_rig.torso_segment()
		if segments.size() == 2:
			return _segment_interval(origin, direction, segments, radius * 0.92, 0.29, 0.13, enemy.global_basis.x)
	var radii := Vector3(radius, TORSO_HALF_HEIGHT, 0.32)
	if enemy.crawling:
		radii = Vector3(radius, 0.31, 0.58)
	var axes := enemy.global_basis.orthonormalized().transposed()
	return _ellipsoid_interval(axes * (origin - _hit_center(enemy)), axes * direction, radii)


func _segment_interval(origin: Vector3, direction: Vector3, joints: PackedVector3Array, width: float, depth: float, margin: float, across_hint := Vector3.RIGHT) -> Vector2:
	if joints.size() != 2:
		return Vector2(INF, INF)
	var segment := joints[1] - joints[0]
	var length := segment.length()
	if length < 0.12:
		return Vector2(INF, INF)
	var vertical := segment / length
	var perpendicular := Vector3.FORWARD if absf(vertical.dot(across_hint)) > 0.85 else across_hint
	if absf(vertical.dot(perpendicular)) > 0.85:
		perpendicular = Vector3.RIGHT
	var across := perpendicular.slide(vertical).normalized()
	var axes := Basis(across, vertical, across.cross(vertical)).transposed()
	var middle := (joints[0] + joints[1]) * 0.5
	return _ellipsoid_interval(axes * (origin - middle), axes * direction, Vector3(width, length * 0.5 + margin, depth))


func _ellipsoid_interval(offset_world: Vector3, direction: Vector3, radii: Vector3) -> Vector2:
	# Transform to a unit sphere while retaining world-distance parameters.
	var offset := offset_world / radii
	var scaled_direction := direction / radii
	var direction_squared := scaled_direction.length_squared()
	var projected := offset.dot(scaled_direction)
	var discriminant := projected * projected - direction_squared * (offset.length_squared() - 1.0)
	if discriminant < 0.0:
		return Vector2(INF, INF)
	var half_span := sqrt(discriminant)
	var exit := (-projected + half_span) / direction_squared
	if exit < 0.0:
		return Vector2(INF, INF)
	var entry := maxf(0.0, (-projected - half_span) / direction_squared)
	return Vector2(entry, exit)


func _shot_interval(origin: Vector3, direction: Vector3, enemy: Fighter) -> Vector3:
	var torso := _body_interval(origin, direction, enemy)
	var closest := Vector3(torso.x, torso.y, HitRegion.TORSO)
	var head := _head_target(enemy)
	var head_radii := Vector3(0.15, 0.18, 0.17) if enemy.officer else Vector3(0.14, 0.17, 0.16)
	if not is_instance_valid(enemy.zombie_rig):
		head_radii *= 1.26
	var axes := head.basis.transposed()
	var skull := _ellipsoid_interval(axes * (origin - head.origin), axes * direction, head_radii)
	if skull.x < closest.x:
		closest = Vector3(skull.x, skull.y, HitRegion.HEAD)
	for side in [-1, 1]:
		if enemy.missing_leg != side:
			var calf_width := 0.18 if enemy.officer else 0.15
			var calf := _segment_interval(origin, direction, _leg_segment(enemy, side), calf_width, calf_width, 0.10)
			if calf.x < closest.x:
				closest = Vector3(calf.x, calf.y, side)
		var thigh_width := 0.18 if enemy.officer else 0.16
		var thigh := _segment_interval(origin, direction, _thigh_segment(enemy, side), thigh_width, thigh_width, 0.025)
		if thigh.x < closest.x:
			closest = Vector3(thigh.x, thigh.y, HitRegion.LEFT_THIGH if side < 0 else HitRegion.RIGHT_THIGH)
		var arm_width := 0.105 if enemy.officer else 0.095
		var forearm := _segment_interval(origin, direction, _arm_segment(enemy, side), arm_width, arm_width, 0.09)
		if forearm.x < closest.x:
			closest = Vector3(forearm.x, forearm.y, HitRegion.LEFT_FOREARM if side < 0 else HitRegion.RIGHT_FOREARM)
		var shoulder := _segment_interval(origin, direction, _arm_segment(enemy, side, true), arm_width * 1.22, arm_width * 1.22, 0.03)
		if shoulder.x < closest.x:
			closest = Vector3(shoulder.x, shoulder.y, HitRegion.LEFT_UPPER_ARM if side < 0 else HitRegion.RIGHT_UPPER_ARM)
	return closest


func _arm_segment(enemy: Fighter, side: int, upper := false) -> PackedVector3Array:
	if is_instance_valid(enemy.zombie_rig):
		if upper:
			return enemy.zombie_rig.limb_segment(&"left_upper_arm" if side < 0 else &"right_upper_arm")
		return enemy.zombie_rig.limb_segment(&"left_arm" if side < 0 else &"right_arm")
	var joint := enemy.left_arm if side < 0 else enemy.right_arm
	if not is_instance_valid(joint):
		return PackedVector3Array()
	var elbow := joint.to_global(Vector3(0, -0.24, 0))
	return PackedVector3Array([joint.global_position, elbow]) if upper else PackedVector3Array([elbow, joint.to_global(Vector3(0, -0.49, 0))])


func _thigh_segment(enemy: Fighter, side: int) -> PackedVector3Array:
	if is_instance_valid(enemy.zombie_rig):
		return enemy.zombie_rig.limb_segment(&"left_thigh" if side < 0 else &"right_thigh")
	var joint := enemy.left_leg if side < 0 else enemy.right_leg
	if not is_instance_valid(joint):
		return PackedVector3Array()
	return PackedVector3Array([joint.global_position, joint.to_global(Vector3(0, -0.28, 0))])


func _leg_part(side: int) -> StringName:
	return &"left_leg" if side < 0 else &"right_leg"


func _leg_segment(enemy: Fighter, side: int) -> PackedVector3Array:
	if is_instance_valid(enemy.zombie_rig) and enemy.zombie_rig.has_method("limb_segment"):
		var posed: PackedVector3Array = enemy.zombie_rig.call("limb_segment", _leg_part(side))
		if posed.size() == 2:
			return posed
	var joint := enemy.left_leg if side < 0 else enemy.right_leg
	if not is_instance_valid(joint):
		return PackedVector3Array()
	return PackedVector3Array([joint.to_global(Vector3(0, -0.28, 0)), joint.to_global(Vector3(0, -0.57, -0.04))])


func _projectile_impact(projectile: Projectile, enemy: Fighter, point: Vector3, hit_region := HitRegion.TORSO) -> void:
	var offset := projectile.shot_position - enemy.global_position
	var distance := Vector2(offset.x, offset.z).length()
	var points := float(DAMAGE_POINTS[projectile.loadout])
	if _is_shotgun(projectile.loadout):
		points = lerpf(10.0, 5.0, smoothstep(POINT_BLANK, DISTANT, distance))
	var budget := roundi(_walker_health() * points / 10.0)
	var pellet := projectile.pellet
	var count := projectile.pellet_count
	# Partition the rounded damage of one trigger across its pellets.
	var damage := floori(float(budget * (pellet + 1)) / count) - floori(float(budget * pellet) / count)
	if projectile.ricocheted:
		damage = maxi(1, roundi(damage * RICOCHET_DAMAGE))
	var head := hit_region == HitRegion.HEAD
	var calf := hit_region in [HitRegion.LEFT_CALF, HitRegion.RIGHT_CALF]
	var forearm := hit_region in [HitRegion.LEFT_FOREARM, HitRegion.RIGHT_FOREARM]
	if head:
		damage = roundi(damage * HEAD_DAMAGE_SCALE)
	elif hit_region in [HitRegion.LEFT_UPPER_ARM, HitRegion.RIGHT_UPPER_ARM, HitRegion.LEFT_THIGH, HitRegion.RIGHT_THIGH]:
		damage = maxi(1, roundi(damage * ARM_DAMAGE_SCALE))
	elif calf:
		damage = maxi(1, roundi(damage * LEG_DAMAGE_SCALE))
	elif forearm:
		damage = maxi(1, roundi(damage * ARM_DAMAGE_SCALE))
		if hit_region == HitRegion.LEFT_FOREARM:
			enemy.left_arm_damage += damage
		else:
			enemy.right_arm_damage += damage
	enemy.hp -= damage

	var first_hit := enemy.last_hit_salvo != projectile.salvo
	if first_hit:
		enemy.last_hit_salvo = projectile.salvo
		enemy.stagger = 0.15 if count == 1 else 0.25
		_play_hit(enemy)
		if enemy.hp > 0 and enemy.zombie_rig != null:
			enemy.zombie_rig.react_to_hit(projectile.direction, 0.15 if count == 1 else 0.24)
		_play_impact(point, count, head)
		var impact_axis := -projectile.direction
		combat_glow.impact(point, impact_axis, &"flesh")
		gun_vfx.burst("Impact_Flesh", point, Basis(Quaternion(Vector3.UP, impact_axis)))
		if not (head and enemy.hp <= 0):
			projectile_fx.mark_entry(enemy, point)
	var scatter := 9 if count == 1 else (4 if first_hit else 2)
	if head and enemy.hp <= 0:
		projectile_fx.blood_spray(point, projectile.direction, 23, 1.82, &"head")
	else:
		var surface := &"head" if head else (&"bone" if calf else &"flesh")
		projectile_fx.blood_spray(point, projectile.direction, scatter, 1.18 if head else 0.86, surface)

	if enemy.hp <= 0:
		var severed := _fatal_limb(enemy, hit_region, damage)
		_kill(enemy, projectile.direction, point, head, severed)
	elif calf:
		_damage_leg(enemy, hit_region, damage, projectile.direction)


func _fatal_limb(enemy: Fighter, hit_region: int, damage: int) -> int:
	match hit_region:
		HitRegion.LEFT_FOREARM:
			if enemy.left_arm_damage >= ARM_BREAK_DAMAGE:
				return DeathVisual.Part.LEFT_ARM
		HitRegion.RIGHT_FOREARM:
			if enemy.right_arm_damage >= ARM_BREAK_DAMAGE:
				return DeathVisual.Part.RIGHT_ARM
		HitRegion.LEFT_CALF:
			if enemy.missing_leg != -1 and enemy.left_leg_damage + damage >= LEG_BREAK_DAMAGE + (4 if enemy.officer else 0):
				return DeathVisual.Part.LEFT_LEG
		HitRegion.RIGHT_CALF:
			if enemy.missing_leg != 1 and enemy.right_leg_damage + damage >= LEG_BREAK_DAMAGE + (4 if enemy.officer else 0):
				return DeathVisual.Part.RIGHT_LEG
	return -1


func _damage_leg(enemy: Fighter, side: int, damage: int, direction: Vector3) -> void:
	if enemy.missing_leg != 0:
		return
	if side < 0:
		enemy.left_leg_damage += damage
	else:
		enemy.right_leg_damage += damage
	var accumulated := enemy.left_leg_damage if side < 0 else enemy.right_leg_damage
	if accumulated < LEG_BREAK_DAMAGE + (4 if enemy.officer else 0):
		return
	var segment := _leg_segment(enemy, side)
	var leg := _leg_part(side)
	if segment.size() == 2:
		var source: MeshInstance3D
		if is_instance_valid(enemy.zombie_rig) and enemy.zombie_rig.has_method("limb_mesh"):
			source = enemy.zombie_rig.call("limb_mesh", leg) as MeshInstance3D
		var side_axis := enemy.global_basis.x.normalized() * side
		var index := DeathVisual.Part.LEFT_LEG if side < 0 else DeathVisual.Part.RIGHT_LEG
		_prune_effect_nodes(detached_limbs)
		var loose := DeathVisual.spawn_lost_limb(self, camera, enemy.global_position.y, enemy.officer, index, side_axis, segment, direction, source)
		loose.connect("piece_landed", projectile_fx.ground_splash)
		detached_limbs.append(loose)
	enemy.missing_leg = side
	enemy.crawling = true
	enemy.attack = 0.0
	enemy.stagger = maxf(enemy.stagger, 0.28)
	if is_instance_valid(enemy.zombie_rig) and enemy.zombie_rig.has_method("set_limb_lost"):
		enemy.zombie_rig.call("set_limb_lost", leg)
	else:
		_shorten_fallback_leg(enemy.left_leg if side < 0 else enemy.right_leg)


func _shorten_fallback_leg(joint: Node3D) -> void:
	if not is_instance_valid(joint):
		return
	for child in joint.get_children():
		if child is MeshInstance3D:
			if child.mesh == limb_geometry:
				child.position.y *= 0.49
				child.scale.y *= 0.49
			else:
				child.hide()


func _walker_health() -> int:
	return 65 + (mini(30, chapter_index * 3) if mode == "story" else 0)


func _play_hit(fighter: Fighter) -> void:
	if is_instance_valid(fighter.visual_actor) and fighter.visual_actor.has_method("play_hit"):
		fighter.visual_actor.call("play_hit")


func _prepare_wave() -> void:
	wave_spawned = 0
	wave_quota = Survival.quota(wave) if mode == "survival" else chapter_wave_size + mini(3, wave - 1)
	spawn_delay = 0.15
	wave_delay = 1.4 if wave == 1 else 1.2
	waiting_relay = false


func _story_wave_size(chapters: Array) -> int:
	var prior_total := 0
	var minimum := 0
	var quota := 0
	for index in range(clampi(chapter_index, 0, chapters.size() - 1) + 1):
		var entry: Dictionary = chapters[index]
		var count := int(entry.waves)
		var extra := floori(count * (count - 1) * 0.5)
		minimum = maxi(minimum, int(entry.quota))
		quota = maxi(minimum, ceili(float(prior_total + 1 - extra) / count))
		prior_total = quota * count + extra
	return quota


func _process_wave(delta: float) -> void:
	if ended or waiting_relay or extracting:
		return
	if wave_delay > 0.0:
		wave_delay -= delta
		return
	var cap := Survival.cap_enemies(wave) if mode == "survival" else mini(14, 5 + floori(chapter_index / 2.0))
	if wave_spawned < wave_quota:
		spawn_delay -= delta
		if spawn_delay <= 0.0 and enemies.size() < cap:
			_spawn_enemy()
			spawn_delay = lerpf(0.78, 0.41, _infected_pressure())
		return
	if not enemies.is_empty():
		return
	score += Survival.wave_bonus(wave) if mode == "survival" else 150 * wave
	player.hp = mini(100, player.hp + 18)
	if mode == "survival":
		wave += 1
		_prepare_wave()
	else:
		waiting_relay = true
		_show_feedback("Alan temiz")


func _spawn_enemy() -> void:
	var officer := wave == 1 and wave_spawned == 0
	var enemy := _create_fighter(officer)
	var candidates := [
		Vector3(ARENA.x - 0.5, 0, random.randf_range(-ARENA.y + 1.0, ARENA.y - 1.0)),
		Vector3(random.randf_range(-ARENA.x + 1.0, ARENA.x - 1.0), 0, -ARENA.y + 0.5),
	]
	if not using_coastal_plate:
		candidates.append(Vector3(-ARENA.x + 0.5, 0, random.randf_range(-ARENA.y + 1.0, ARENA.y - 1.0)))
		candidates.append(Vector3(random.randf_range(-ARENA.x + 1.0, ARENA.x - 1.0), 0, ARENA.y - 0.5))
	elif wave > 1:
		candidates.append(Vector3(-ARENA.x + 1.2, 0, random.randf_range(1.3, 6.1)))
		candidates.append(Vector3(random.randf_range(-6.8, 2.3), 0, ARENA.y - 0.5))
	candidates.shuffle()
	for point: Vector3 in candidates:
		enemy.position = point
		if point.distance_squared_to(player.position) > 40.0:
			break
	enemy.gait = random.randf_range(0.0, TAU)
	enemy.pace = random.randf_range(0.91, 1.12) * (1.08 if officer else 1.0)
	var offset := player.position - enemy.position
	enemy.rotation.y = atan2(-offset.x, -offset.z)
	enemies.append(enemy)
	wave_spawned += 1
	if officer:
		_show_feedback("Dönüşmüş özel harekâtçı yaklaşıyor")


func _infected_pressure() -> float:
	if mode == "survival":
		return Survival.pressure(wave)
	return clampf((chapter_index + 0.55 * (wave - 1)) / 20.0, 0.0, 1.0)


func _move_enemies(delta: float) -> void:
	var pressure := _infected_pressure()
	for enemy in enemies:
		var offset := player.position - enemy.position
		var distance := offset.length()
		enemy.stagger = maxf(0.0, enemy.stagger - delta)
		enemy.attack_cooldown = maxf(0.0, enemy.attack_cooldown - delta)
		if distance < lerpf(7.0, 10.3, pressure):
			enemy.hunger = move_toward(enemy.hunger, 1.0, delta * lerpf(0.48, 1.24, pressure))
		else:
			enemy.hunger = move_toward(enemy.hunger, 0.0, delta * 0.34)
		enemy.chasing = enemy.hunger > (0.36 if enemy.chasing else 0.66)
		if enemy.crawling and not enemy.crawl_applied:
			_enter_enemy_crawl(enemy)
		if enemy.swing_time >= 0.0:
			_advance_enemy_swing(enemy, pressure, delta)
			if ended:
				return
			continue
		if enemy.zombie_rig != null and enemy.zombie_rig.collapse_left > 0.0:
			enemy.zombie_rig.locomote(&"crawl", 0.0, delta)
			continue

		var has_crawl_strike := enemy.crawling and enemy.zombie_rig != null and enemy.zombie_rig.has_crawl_strike
		var attack_reach := 1.60 if has_crawl_strike else (1.05 if enemy.crawling else 0.96)
		var stop_distance := 1.38 if has_crawl_strike else attack_reach * 0.81
		var steering := _enemy_separation(enemy, offset)
		var target_direction := offset if distance <= attack_reach else steering
		if target_direction.length_squared() > 0.000001:
			var facing := atan2(-target_direction.x, -target_direction.z)
			var turn_rate := 2.3 if enemy.crawling else 4.0
			enemy.rotation.y = rotate_toward(enemy.rotation.y, facing, delta * turn_rate)
		var forward := -enemy.basis.z.normalized()
		var faces_player := distance <= 0.001 or forward.dot(offset / distance) >= 0.965
		if distance <= attack_reach and faces_player and enemy.attack_cooldown <= 0.0 and enemy.stagger <= 0.0:
			_begin_enemy_swing(enemy)
			continue

		var animation: StringName = &"walk"
		var playback_rate := lerpf(0.98, 1.25, pressure)
		if enemy.crawling:
			animation = &"crawl"
			playback_rate = lerpf(0.84, 1.11, pressure)
		elif enemy.chasing:
			animation = &"chase"
			playback_rate = lerpf(0.88, 1.19, pressure)
		playback_rate *= enemy.pace * (0.22 if enemy.stagger > 0.0 else 1.0)
		var pace := MocapZombie.ground_speed(animation, playback_rate)
		var before := enemy.position
		if distance > stop_distance and not steering.is_zero_approx():
			var remaining := distance - stop_distance
			var approach := remap(smoothstep(0.0, 0.44, remaining), 0.0, 1.0, 0.15, 1.0)
			var alignment := maxf(0.0, forward.dot(steering.normalized()))
			var step := minf(pace * approach * alignment * delta, remaining)
			_move_in_arena(enemy, steering * step, 0.4)
		var speed := enemy.position.distance_to(before) / delta
		if enemy.zombie_rig != null:
			if speed < 0.004 and not enemy.crawling:
				animation = &"idle"
			enemy.zombie_rig.locomote(animation, speed, delta)
		else:
			var cycle_distance := FALLBACK_CHASE_CYCLE if animation == &"chase" else FALLBACK_WALK_CYCLE
			var stride := cycle_distance * 0.48 * minf(speed / 0.12, 1.0)
			_animate_fighter(enemy, stride, delta, speed * delta * TAU / cycle_distance)


func _enemy_separation(enemy: Fighter, offset: Vector3) -> Vector3:
	var direction := offset.normalized()
	for neighbor in enemies:
		if neighbor == enemy:
			continue
		var separation := enemy.position - neighbor.position
		var spacing := separation.length_squared()
		if spacing > 0.001 and spacing < 0.67:
			direction += separation.normalized() * (1.0 - sqrt(spacing) / 0.82)
	return direction.limit_length()


func _enter_enemy_crawl(enemy: Fighter) -> void:
	enemy.crawl_applied = true
	enemy.swing_time = -1.0
	enemy.swing_hands.clear()
	enemy.attack = 0.0
	enemy.attack_cooldown = 0.38
	if enemy.zombie_rig != null:
		enemy.zombie_rig.enter_crawl()
	else:
		if is_instance_valid(enemy.visual_actor):
			enemy.visual_actor.hide()
		enemy.body.show()


func _begin_enemy_swing(enemy: Fighter) -> void:
	enemy.swing_time = 0.0
	enemy.swing_connected = false
	enemy.swing_duration = 0.92
	if enemy.zombie_rig != null:
		enemy.swing_duration = enemy.zombie_rig.begin_attack(enemy.crawling)
	else:
		_animate_fighter(enemy, 0.0, 0.0)
	enemy.attack = enemy.swing_duration
	enemy.swing_hands = _enemy_hands(enemy)
	infected_audio.windup(enemy.global_position, player.global_position, camera.global_basis.x, enemy.hunger, enemy.crawling)


func _advance_enemy_swing(enemy: Fighter, pressure: float, delta: float) -> void:
	var previous := enemy.swing_time
	enemy.swing_time = minf(enemy.swing_time + delta, enemy.swing_duration)
	enemy.attack = enemy.swing_duration - enemy.swing_time
	if enemy.zombie_rig != null:
		enemy.zombie_rig.advance_attack(enemy.swing_time - previous)
	else:
		_animate_fighter(enemy, 0.0, delta)
	var hands_now := _enemy_hands(enemy)
	if not enemy.swing_connected:
		_check_enemy_contact(enemy, previous, hands_now)
	enemy.swing_hands = hands_now
	if enemy.swing_time >= enemy.swing_duration:
		enemy.swing_time = -1.0
		enemy.attack = 0.0
		enemy.attack_cooldown = lerpf(0.66, 0.32, pressure)


func _enemy_hands(enemy: Fighter) -> PackedVector3Array:
	if enemy.zombie_rig != null:
		return enemy.zombie_rig.hand_positions()
	return PackedVector3Array([
		enemy.left_arm.to_global(Vector3(0, -0.49, 0)),
		enemy.right_arm.to_global(Vector3(0, -0.49, 0)),
	])


func _check_enemy_contact(enemy: Fighter, previous: float, hands_now: PackedVector3Array) -> void:
	var span := enemy.swing_time - previous
	if span <= 0.0:
		return
	var windows := FALLBACK_HAND_CONTACT
	if enemy.zombie_rig != null:
		if enemy.crawling:
			windows = CRAWL_HAND_CONTACT if enemy.zombie_rig.has_crawl_strike else LEGACY_CRAWL_HAND_CONTACT
		else:
			windows = UPRIGHT_HAND_CONTACT
	var hero_bottom := player.global_position + Vector3.UP * 0.13
	var hero_top := player.global_position + Vector3.UP * 1.64
	for index in mini(enemy.swing_hands.size(), hands_now.size()):
		if not enemy.swing_hands[index].is_finite() or not hands_now[index].is_finite():
			continue
		var window: Vector2 = windows[index]
		var from := maxf(previous, window.x * enemy.swing_duration)
		var to := minf(enemy.swing_time, window.y * enemy.swing_duration)
		if window == Vector2.ZERO or from > to:
			continue
		var a := enemy.swing_hands[index].lerp(hands_now[index], (from - previous) / span)
		var b := enemy.swing_hands[index].lerp(hands_now[index], (to - previous) / span)
		var nearest := Geometry3D.get_closest_points_between_segments(a, b, hero_bottom, hero_top)
		if nearest[0].distance_squared_to(nearest[1]) <= 0.47 * 0.47:
			enemy.swing_connected = true
			if immunity <= 0.0:
				_damage_player(12 if enemy.crawling else (27 if enemy.officer else 18))
			return


func _damage_player(damage: int) -> void:
	player.hp = maxi(0, player.hp - damage)
	_play_hit(player)
	immunity = 0.66
	if player.hp == 0:
		_finish(false)


func _kill(enemy: Fighter, direction: Vector3, point := Vector3.INF, head := false, severed := -1) -> void:
	if not enemies.has(enemy):
		return
	enemies.erase(enemy)
	score += Survival.kill_points(wave) if mode == "survival" else (180 if enemy.officer else 100)
	if enemy.officer and not has_rifle and not is_instance_valid(rifle_drop):
		_spawn_rifle(enemy.position, enemy.carried_rifle)
	_prune_effect_nodes(corpses)
	var head_center := _head_target(enemy).origin if head else Vector3.INF
	var corpse := DeathVisual.spawn(self, enemy, camera, enemy.officer, direction, point, severed, random, enemy.missing_leg, enemy.zombie_rig, head_center)
	corpse.connect("piece_landed", projectile_fx.ground_splash)
	corpses.append(corpse)


func _prune_effect_nodes(nodes: Array[Node3D]) -> void:
	for index in range(nodes.size() - 1, -1, -1):
		if not is_instance_valid(nodes[index]):
			nodes.remove_at(index)
	if nodes.size() >= CORPSE_LIMIT:
		nodes.pop_front().queue_free()


func _finish(victory: bool) -> void:
	if ended:
		return
	ended = true
	finished.emit(victory, score, wave)


func _relay_for_wave() -> Vector3:
	return relays[mini(wave - 1, relays.size() - 1)].position


func _activate_relay() -> void:
	var index := mini(wave - 1, relays.size() - 1)
	relay_lights[index].material_override = _material(MINT, true)
	relay_tags[index].modulate = MINT
	relay_tags[index].text = "HAZIR"
	relay_sound.play()
	waiting_relay = false
	if wave == int(chapter.waves):
		extracting = true
		extraction_marker.show()
		_show_feedback("Hat açık. Tahliye noktasına ilerle.")
		return
	wave += 1
	_prepare_wave()
	_show_feedback("Kontrol noktası etkin")


func _create_objectives() -> void:
	var count := int(chapter.waves)
	for i in count:
		var relay := Node3D.new()
		relay.position = RELAY_LOCATIONS[i % RELAY_LOCATIONS.size()]
		add_child(relay)
		relays.append(relay)
		_mesh(relay, box_geometry, Vector3(0, 0.36, 0), Vector3(0.43, 0.72, 0.42), _material(Color("#415155")))
		_mesh(relay, box_geometry, Vector3(0, 0.76, 0), Vector3(0.59, 0.15, 0.52), _material(Color("#687878")))
		ProjectileSurfaces.add_box(relay, Vector3(0, 0.36, 0), Vector3(0.43, 0.72, 0.42), ProjectileSurfaces.METAL)
		ProjectileSurfaces.add_box(relay, Vector3(0, 0.76, 0), Vector3(0.59, 0.15, 0.52), ProjectileSurfaces.METAL)
		var light := _mesh(relay, box_geometry, Vector3(0, 0.70, 0.275), Vector3(0.32, 0.09, 0.025), _material(ACCENT, true))
		relay_lights.append(light)
		var tag := str(i + 1)
		if i == count - 1:
			tag = "RÖLE" if chapter_index == 0 else "TERMİNAL"
		relay_tags.append(_world_label(relay, tag, 1.28, ACCENT))
	extraction_marker = Node3D.new()
	extraction_marker.position = EXTRACTION
	add_child(extraction_marker)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.88
	ring.outer_radius = 0.96
	_mesh(extraction_marker, ring, Vector3(0, 0.04, 0), Vector3.ONE, _material(MINT, true))
	_world_label(extraction_marker, "TAHLİYE", 0.95, MINT)
	extraction_marker.hide()


func _spawn_rifle(location: Vector3, carried: Node3D = null) -> void:
	rifle_drop = Node3D.new()
	rifle_drop.position = location
	add_child(rifle_drop)
	if is_instance_valid(carried):
		carried.reparent(rifle_drop, true)
		rifle_drop_model = carried
	else:
		rifle_drop_model = _weapon_model(rifle_drop, true)
		rifle_drop_model.position.y = 1.12

	# Keep the ring and pickup directly under the weapon, including prone drops.
	var release := rifle_drop_model.global_transform
	rifle_drop.global_position = Vector3(release.origin.x, rifle_drop.global_position.y, release.origin.z)
	rifle_drop_model.global_transform = release
	var model := rifle_drop_model
	var start_rotation := model.quaternion
	var forward := -model.basis.z
	if Vector2(forward.x, forward.z).length_squared() < 0.001:
		forward = model.basis.y
	var yaw := atan2(-forward.x, -forward.z)
	var roll := PI * 0.5 if model.basis.x.y >= 0.0 else -PI * 0.5
	var rest_rotation := Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.BACK, roll)
	var start_y := model.position.y
	var start_clearance := maxf(0.0, start_y - _rifle_rest_height(model))
	var duration := maxf(0.08, sqrt(2.0 * start_clearance / 9.8))
	var drop := model.create_tween()
	drop.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	drop.tween_method(func(progress: float):
		model.quaternion = start_rotation.slerp(rest_rotation, progress)
		model.position.y = _rifle_rest_height(model) + start_clearance * (1.0 - progress * progress)
	, 0.0, 1.0, duration)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.52
	ring.outer_radius = 0.58
	_mesh(rifle_drop, ring, Vector3(0, 0.04, 0), Vector3.ONE, _material(MINT, true))
	_world_label(rifle_drop, "OTOMATİK TÜFEK", 1.04, MINT)
	_show_feedback("Özel harekâtçı tüfeğini düşürdü")


func _rifle_rest_height(model: Node3D) -> float:
	var lowest := 0.0
	var attitude := Transform3D(model.basis, Vector3.ZERO)
	for child in model.get_children():
		if child is MeshInstance3D:
			var bounds: AABB = (attitude * child.transform) * child.get_aabb()
			lowest = minf(lowest, bounds.position.y)
	return -lowest


func _is_shotgun(slot: int) -> bool:
	return slot in [Loadout.HEAVY_SHOTGUN, Loadout.DOUBLE_BARREL, Loadout.PUMP]


func _attach_trial_mesh(holder: Node3D) -> void:
	if is_instance_valid(display_mesh):
		display_mesh.hide()
		display_mesh.queue_free()
	display_mesh = null
	# Optional locally licensed models are stored muzzle-first at their origin.
	if not trial_meshes.has(loadout):
		var path := "res://game/art/loadouts/%d.glb" % loadout
		if not FileAccess.file_exists(path):
			return
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_buffer(FileAccess.get_file_as_bytes(path), path.get_base_dir(), state) != OK:
			return
		var meshes := state.get_meshes()
		if meshes.is_empty():
			return
		trial_meshes[loadout] = meshes[0].mesh.get_mesh()
	for child in holder.find_children("*", "MeshInstance3D", true, false):
		child.hide()
	display_mesh = MeshInstance3D.new()
	display_mesh.mesh = trial_meshes[loadout]
	muzzle_marker.add_child(display_mesh)


func _set_weapon(index: int, profile := -1) -> void:
	loadout = index if profile < 0 else profile
	selected_weapon = index
	if reload_delay > 0.0 and is_instance_valid(reload_sound):
		reload_sound.stop()
	reload_delay = 0.0
	if is_instance_valid(player.mocap):
		if not is_instance_valid(weapon):
			weapon = _mounted_shotgun(player.mocap.weapon_mount)
		weapon.visible = index == 0
		player.mocap.equip_rifle(index == 1)
		muzzle_marker = player.mocap.rifle_muzzle if index == 1 else weapon.get_node(^"Muzzle")
		_attach_trial_mesh(player.mocap.rifle if index == 1 else weapon)
		return
	if is_instance_valid(weapon):
		weapon.queue_free()
	weapon = _weapon_model(player, index == 1)
	weapon.position = Vector3(0.28, 0.91, -0.25) * FIGHTER_MODEL_SCALE
	weapon.scale = Vector3.ONE * FIGHTER_MODEL_SCALE
	muzzle_marker = weapon.get_node(^"Muzzle")
	_attach_trial_mesh(weapon)


func _mounted_shotgun(mount: Node3D) -> Node3D:
	var model := Node3D.new()
	model.name = "Shotgun"
	mount.add_child(model)
	var dark := _material(Color("#343733"))
	var steel := _material(Color("#717976"))
	var wood := _material(Color("#795033"))
	var stock := _mesh(model, box_geometry, Vector3(0, -0.036, 0.148), Vector3(0.086, 0.105, 0.32), wood)
	stock.rotation.x = -0.10
	_mesh(model, box_geometry, Vector3(0, -0.052, 0.31), Vector3(0.086, 0.107, 0.025), dark)
	_mesh(model, box_geometry, Vector3(0, 0.024, -0.14), Vector3(0.093, 0.097, 0.27), dark)
	var tube := CylinderMesh.new()
	tube.radial_segments = 12
	var barrel := _mesh(model, tube, Vector3(0, 0.048, -0.485), Vector3(0.061, 0.22, 0.061), steel)
	barrel.rotation.x = PI * 0.5
	var magazine := _mesh(model, tube, Vector3(0, -0.006, -0.45), Vector3(0.044, 0.18, 0.044), dark)
	magazine.rotation.x = PI * 0.5
	var pump := _mesh(model, tube, Vector3(0, -0.013, -0.403), Vector3(0.094, 0.102, 0.091), wood)
	pump.name = "Pump"
	pump.rotation.x = PI * 0.5
	_add_muzzle_marker(model)
	return model


func _weapon_model(parent: Node3D, rifle: bool) -> Node3D:
	var model := Node3D.new()
	parent.add_child(model)
	var steel := _material(Color("#657a78") if rifle else Color("#849390"))
	var stock := _material(Color("#303b43") if rifle else Color("#9d6141"))
	_mesh(model, box_geometry, Vector3(0, 0, 0.13), Vector3(0.15, 0.15, 0.42), stock)
	_mesh(model, box_geometry, Vector3(0, 0.025, -0.21), Vector3(0.13, 0.13, 0.44), steel)
	_mesh(model, box_geometry, Vector3(0, 0.048, -0.53), Vector3(0.078, 0.078, 0.35), steel)
	if rifle:
		var magazine := _mesh(model, box_geometry, Vector3(0, -0.11, -0.18), Vector3(0.095, 0.24, 0.14), stock)
		magazine.rotation.x = -0.3
		_mesh(model, box_geometry, Vector3(0, 0.12, -0.26), Vector3(0.075, 0.09, 0.19), stock)
	else:
		var pump := _mesh(model, box_geometry, Vector3(0, -0.023, -0.42), Vector3(0.16, 0.12, 0.26), stock)
		pump.name = "Pump"
	_add_muzzle_marker(model)
	return model


func _add_muzzle_marker(model: Node3D) -> void:
	var marker := Node3D.new()
	marker.name = "Muzzle"
	marker.position = Vector3(0, 0.048, -0.705)
	model.add_child(marker)


func _create_fighter(officer: bool, is_player := false) -> Fighter:
	var fighter := Fighter.new()
	fighter.officer = officer
	fighter.hp = 100 if is_player else (140 if officer else _walker_health())
	add_child(fighter)
	if using_reference_stage:
		ReferenceStage.add_contact_shadow(fighter, 1.0 if is_player or officer else 0.86)
	fighter.body = Node3D.new()
	fighter.body.scale = Vector3.ONE * FIGHTER_MODEL_SCALE
	fighter.add_child(fighter.body)
	if not is_player:
		fighter.zombie_rig = MocapZombie.attach(fighter, officer) as MocapZombie
		if fighter.zombie_rig != null:
			fighter.zombie_rig.foot_planted.connect(_foot_contact.bind(false))
			fighter.body.hide()
			if officer:
				_attach_slung_rifle(fighter)
				_world_label(fighter, "ÖZEL HAREKÂT", 2.72, Color("#ddece6"))
			return fighter
	var torso_color := Color("#c57743") if is_player else Color("#77776c")
	if officer:
		torso_color = Color("#384d5c")
	elif not is_player:
		torso_color = torso_color.lerp(Color("#685b54"), random.randf_range(0.0, 1.0))
	var torso := _material(torso_color)
	var skin := _material(Color("#ceb191") if is_player else Color("#a7a387"))
	var dark := _material(Color("#2a343a") if is_player or officer else Color("#41493e"))
	var body := fighter.body
	var officer_tag: Label3D
	_mesh(body, box_geometry, Vector3(0, 0.93, 0), Vector3(0.47, 0.58, 0.28), torso)
	for x in [-0.19, 0.19]:
		_mesh(body, sphere_geometry, Vector3(x, 1.10, -0.025), Vector3(0.30, 0.34, 0.32), torso)
	_mesh(body, box_geometry, Vector3(0, 0.65, 0), Vector3(0.46, 0.095, 0.31), dark)
	_mesh(body, sphere_geometry, Vector3(0, 1.40, -0.065), Vector3(0.32, 0.39, 0.33), skin)
	if is_player or officer:
		_mesh(body, sphere_geometry, Vector3(0, 1.52, -0.035), Vector3(0.39, 0.30, 0.37), dark)
		_mesh(body, box_geometry, Vector3(0, 0.91, 0.18), Vector3(0.32, 0.40, 0.11), dark)
	if is_player:
		_mesh(body, box_geometry, Vector3(0, 0.93, 0.247), Vector3(0.24, 0.07, 0.025), _material(ACCENT, true))
		for x in [-0.15, 0.15]:
			_mesh(body, box_geometry, Vector3(x, 1.01, -0.155), Vector3(0.065, 0.36, 0.04), dark)
	else:
		var eyes := _material(Color("#ff9475") if officer else Color("#eee88e"), true)
		for x in [-0.061, 0.061]:
			_mesh(body, sphere_geometry, Vector3(x, 1.43, -0.226), Vector3(0.042, 0.035, 0.026), eyes)
	if officer:
		_mesh(body, box_geometry, Vector3(0, 0.99, -0.16), Vector3(0.29, 0.08, 0.068), _material(Color("#859d9b")))
		officer_tag = _world_label(fighter, "ÖZEL HAREKÂT", 1.84 * FIGHTER_MODEL_SCALE, Color("#ddece6"))
	fighter.left_leg = _limb(body, Vector3(-0.145, 0.64, 0), 0.58, 0.16, dark)
	fighter.right_leg = _limb(body, Vector3(0.145, 0.64, 0), 0.58, 0.16, dark)
	for leg in [fighter.left_leg, fighter.right_leg]:
		_mesh(leg, box_geometry, Vector3(0, -0.57, -0.06), Vector3(0.17, 0.12, 0.27), dark)
	fighter.left_arm = _limb(body, Vector3(-0.31, 1.15, 0), 0.49, 0.14, torso)
	fighter.right_arm = _limb(body, Vector3(0.31, 1.15, 0), 0.49, 0.14, torso)
	for arm in [fighter.left_arm, fighter.right_arm]:
		_mesh(arm, sphere_geometry, Vector3(0, -0.49, 0), Vector3(0.145, 0.15, 0.15), skin)
	if is_player:
		fighter.left_arm.rotation.x = 0.95
		fighter.right_arm.rotation.x = 1.15
	elif officer:
		var carried := _weapon_model(fighter.right_arm, true)
		fighter.carried_rifle = carried
		carried.position = Vector3(0.025, -0.31, 0)
		carried.rotation.x = 1.18
		carried.scale = Vector3.ONE * 0.75
	if is_player:
		fighter.mocap = MocapHero.attach(fighter) as MocapHero
		if is_instance_valid(fighter.mocap):
			fighter.mocap.foot_planted.connect(_foot_contact.bind(true))
			fighter.body.hide()
			return fighter
	if using_reference_stage and not is_player:
		var role := "officer" if officer else "walker"
		fighter.visual_actor = ActorArt.attach(fighter, role, camera)
		if is_instance_valid(fighter.visual_actor) and fighter.visual_actor.has_signal("foot_planted"):
			fighter.visual_actor.connect("foot_planted", _foot_contact.bind(is_player))
		fighter.body.visible = not is_instance_valid(fighter.visual_actor)
		if officer and not fighter.body.visible:
			officer_tag.position.y = 3.06
	return fighter


func _attach_slung_rifle(officer: Fighter) -> void:
	var carrier := officer.zombie_rig.model.find_child("Back carrier", true, false) as Node3D
	if carrier == null:
		return
	var gun := _weapon_model(carrier, true)
	# Mount in world units so the imported skeleton's centimeter scale is immaterial.
	var basis_on_back := officer.global_basis.orthonormalized().rotated(officer.global_basis.x.normalized(), deg_to_rad(85))
	basis_on_back = basis_on_back.rotated(officer.global_basis.z.normalized(), deg_to_rad(-29))
	gun.global_transform = Transform3D(basis_on_back.scaled(Vector3.ONE * 0.90),
			carrier.global_position + officer.global_basis.z.normalized() * 0.11)
	officer.carried_rifle = gun


func _foot_contact(at: Vector3, is_player: bool) -> void:
	if not is_instance_valid(player) or ended:
		return
	if is_player:
		footsteps.play_hero_step(clampf(player_velocity.length() / JOG_SPEED, 0.0, 1.0))
	else:
		footsteps.play_infected_step(at - player.global_position, camera.global_basis.x)


func _limb(parent: Node3D, at: Vector3, length: float, width: float, material: StandardMaterial3D) -> Node3D:
	var joint := Node3D.new()
	joint.position = at
	parent.add_child(joint)
	_mesh(joint, limb_geometry, Vector3(0, -length / 2.0, 0), Vector3(width, length / 2.0, width), material)
	return joint


func _animate_fighter(fighter: Fighter, stride: float, delta: float, gait_advance := 0.0) -> void:
	fighter.stride = lerpf(fighter.stride, stride, minf(1.0, delta * 10.0))
	fighter.gait += delta * (5.2 + fighter.stride * 6.5) if fighter == player else gait_advance
	var step := sin(fighter.gait) * fighter.stride
	fighter.left_leg.rotation.x = step * 0.62
	fighter.right_leg.rotation.x = -step * 0.62
	fighter.body.position.y = absf(step) * 0.066
	if is_instance_valid(fighter.visual_actor):
		fighter.visual_actor.call("set_motion", fighter.stride, fighter.gait)
	if fighter != player:
		fighter.body.rotation.x = -1.14 if fighter.crawling else (-0.17 + fighter.stagger * 0.65)
		if fighter.crawling:
			fighter.body.position.y = 0.31
			fighter.body.position.z = 0.76
		var phase := fighter.swing_time / fighter.swing_duration
		var reach := sin(PI * clampf((phase - 0.17) / 0.67, 0.0, 1.0)) * 0.68
		fighter.left_arm.rotation.x = 0.92 - step * 0.21 + reach
		fighter.right_arm.rotation.x = 1.08 + step * 0.29 + reach
		fighter.left_arm.rotation.z = reach * 0.38
		fighter.right_arm.rotation.z = -reach * 0.38


func _world_label(parent: Node3D, message: String, height: float, color: Color) -> Label3D:
	var tag := Label3D.new()
	tag.position.y = height
	tag.text = message
	tag.font_size = 40
	tag.outline_size = 8
	tag.pixel_size = 0.0065
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = color
	parent.add_child(tag)
	return tag


func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, dimensions: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	instance.scale = dimensions
	instance.material_override = material
	parent.add_child(instance)
	return instance


func _material(color: Color, glow := false) -> StandardMaterial3D:
	var key := color.to_html() + str(glow)
	if materials.has(key):
		return materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.89
	material.emission_enabled = glow
	if glow:
		material.emission = color
		material.emission_energy_multiplier = 0.6
	materials[key] = material
	return material


func _add_sparks(origin: Vector3, direction: Vector3, count: int) -> void:
	for i in count:
		var velocity := direction.rotated(Vector3.UP, random.randf_range(-0.57, 0.57)) * random.randf_range(1.3, 6.2)
		velocity.y = random.randf_range(-0.4, 2.6)
		var spark := _mesh(self, box_geometry, origin, Vector3(0.028, 0.028, 0.15), _material(Color("#ffb965"), true))
		spark.look_at(to_global(origin + velocity))
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		effects.append({"node": spark, "time": random.randf_range(0.09, 0.21), "kind": "spark", "velocity": velocity})


func _process_effects(delta: float) -> void:
	for i in range(effects.size() - 1, -1, -1):
		var effect := effects[i]
		effect.time -= delta
		var node: Node3D = effect.node
		if effect.time <= 0.0:
			node.queue_free()
			effects.remove_at(i)
		elif effect.kind == "tracer":
			var tracer := node as ProjectileFX.Tracer
			tracer.streak.set_instance_shader_parameter("visibility_weight", effect.time / ProjectileFX.TRACER_FADE)
		elif effect.kind == "rocket_blast":
			node.scale += Vector3.ONE * delta * 13.0
		elif effect.kind == "rocket_smoke":
			node.position.y += delta * 0.45
			node.scale += Vector3.ONE * delta * 0.35
		elif effect.kind == "spark":
			node.position += Vector3(effect.velocity) * delta
			effect.velocity += Vector3.DOWN * delta * 5.4


func _create_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	hit_vignette = ColorRect.new()
	hit_vignette.color = Color(0.85, 0.15, 0.09, 0)
	hit_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hit_vignette)
	hit_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var top_left := _panel(root, Vector2(0, 0), Vector4(22, 18, 310, 89))
	var left := _panel_content(top_left)
	stage_hud = _label(left, 14, ACCENT)
	var title := _label(left, 25, WHITE)
	title.text = str(chapter.title) if mode == "story" else "Hayatta Kalma"

	var top_right := _panel(root, Vector2(1, 0), Vector4(-232, 18, -22, 89))
	var right := _panel_content(top_right)
	counter_hud = _label(right, 14, ACCENT)
	health_hud = _label(right, 15, WHITE)
	var bar_background := StyleBoxFlat.new()
	bar_background.bg_color = Color("#334247")
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = MINT
	health_bar = ProgressBar.new()
	health_bar.show_percentage = false
	health_bar.custom_minimum_size.y = 4
	health_bar.add_theme_stylebox_override("background", bar_background)
	health_bar.add_theme_stylebox_override("fill", bar_fill)
	right.add_child(health_bar)

	var bottom_left := _panel(root, Vector2(0, 1), Vector4(22, -90, 485, -16))
	var bottom := _panel_content(bottom_left)
	goal_hud = _label(bottom, 18, WHITE)
	help_hud = _label(bottom, 13, Color("#b0c3c5"))

	var bottom_right := _panel(root, Vector2(1, 1), Vector4(-232, -90, -22, -16))
	var weapons := _panel_content(bottom_right)
	var weapon_tag := _label(weapons, 13, ACCENT)
	weapon_tag.text = "SİLAH"
	ammo_hud = _label(weapons, 18, WHITE)

	crosshair = _label(root, 20, WHITE)
	crosshair.text = "+"
	crosshair.modulate = Color(1, 1, 1, 0.85)


func _panel(parent: Control, anchor: Vector2, offsets: Vector4) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	panel.anchor_left = anchor.x
	panel.anchor_right = anchor.x
	panel.anchor_top = anchor.y
	panel.anchor_bottom = anchor.y
	panel.offset_left = offsets.x
	panel.offset_top = offsets.y
	panel.offset_right = offsets.z
	panel.offset_bottom = offsets.w
	var style := StyleBoxFlat.new()
	style.bg_color = Color(INK, 0.95)
	style.border_color = Color("#425255")
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _panel_content(panel: PanelContainer) -> VBoxContainer:
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 2)
	panel.add_child(content)
	return content


func _label(parent: Control, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color("#101615"))
	label.add_theme_constant_override("outline_size", 3)
	parent.add_child(label)
	return label


func _update_hud() -> void:
	stage_hud.text = "%s   /   BÖLÜM %02d" % [chapter.act, chapter_index + 1] if mode == "story" else "SONSUZ ARENA"
	var remaining := wave_quota - wave_spawned + enemies.size()
	if mode == "story":
		counter_hud.text = "DALGA %d/%d   ·   KALAN %d" % [wave, chapter.waves, remaining]
	else:
		counter_hud.text = "DALGA %d   ·   KALAN %d" % [wave, remaining]
	health_hud.text = "CAN %d   ·   PUAN %d" % [player.hp, score]
	health_bar.value = player.hp
	hit_vignette.color.a = immunity * 0.16
	var weapon_name: String = LOADOUT_NAMES[loadout]
	ammo_hud.text = "%s  %02d / %02d" % [weapon_name, ammo[loadout], CAPACITY[loadout]]
	if reload_delay > 0.0:
		ammo_hud.text = "%s  ·  Doluyor" % weapon_name
	var interact_key := "A / Çarpı" if using_pad else "F"
	if is_instance_valid(rifle_drop) and player.position.distance_to(rifle_drop.position) < 1.65:
		goal_hud.text = "%s  ·  Otomatik tüfeği al" % interact_key
	elif extracting:
		goal_hud.text = "%s  ·  Tahliyeye geç" % interact_key if player.position.distance_to(EXTRACTION) < 1.8 else "Tahliye noktasına ilerle"
	elif waiting_relay:
		var objective := str(chapter.objective) if wave == int(chapter.waves) else "Kontrol noktasını etkinleştir"
		goal_hud.text = "%s  ·  %s" % [interact_key, objective] if player.position.distance_to(_relay_for_wave()) < 1.5 else ("Son terminale ilerle" if wave == int(chapter.waves) else "Kontrol noktası %d’ye ilerle" % wave)
	elif feedback_time > 0.0:
		goal_hud.text = feedback
	elif mode == "story":
		goal_hud.text = str(chapter.objective)
	elif wave_delay > 0.0:
		goal_hud.text = "Sıradaki dalgaya hazırlan"
	else:
		goal_hud.text = "Dalgayı durdur"
	help_hud.text = "Sol çubuk yürü   ·   LB koş   ·   Sağ çubuk nişan   ·   RT ateş" if using_pad else "WASD yürü   ·   Shift koş   ·   Sol tık ateş   ·   R doldur   ·   Tab silah"
	crosshair.visible = using_pad
	if using_pad:
		crosshair.position = camera.unproject_position(weapon_target) - crosshair.size * 0.5


func _show_feedback(message: String) -> void:
	feedback = message
	feedback_time = 2.6


func _create_audio() -> void:
	for rifle: bool in [false, true]:
		var voice := AudioStreamPlayer.new()
		voice.stream = CombatAudio.voice(rifle)
		voice.volume_db = -9.5 if rifle else -7.0
		voice.max_polyphony = 4
		add_child(voice)
		shot_voices.append(voice)
	splash_voice = AudioStreamPlayer2D.new()
	splash_voice.stream = CombatAudio.splash()
	splash_voice.max_distance = 1500.0
	add_child(splash_voice)
	projectile_fx.connect("floor_splash", _on_floor_splash)
	reload_sound = AudioStreamPlayer.new()
	reload_sound.volume_db = -19.0
	reload_sound.stream = CombatAudio.reload_clip(false)
	add_child(reload_sound)
	relay_sound = AudioStreamPlayer.new()
	relay_sound.volume_db = -23.0
	relay_sound.stream = _make_sound(0.075, 330.0, 49.0, 0.32)
	add_child(relay_sound)
	impact_voice = AudioStreamPlayer2D.new()
	impact_voice.stream = CombatAudio.impact()
	impact_voice.max_distance = 1500.0
	impact_voice.max_polyphony = 3
	add_child(impact_voice)


func _play_impact(at: Vector3, pellet_count: int, head: bool) -> void:
	var distance := at.distance_to(player.global_position)
	impact_voice.position = camera.unproject_position(at)
	var level := -14.0 if head else (-17.0 if pellet_count == 1 else -19.0)
	impact_voice.volume_db = level - distance * 0.7
	impact_voice.play()


func _on_casing_contact(at: Vector3, rifle: bool, strength: float) -> void:
	var distance := at.distance_to(player.global_position)
	var hard := projectile_surfaces.floor_at(at) != ProjectileSurfaces.EARTH
	casing_audio.play_contact(camera.unproject_position(at), distance, rifle, hard, strength)


func _on_floor_splash(at: Vector3) -> void:
	var distance := at.distance_to(player.global_position)
	if distance > 9.0 or splash_voice.playing:
		return
	splash_voice.position = camera.unproject_position(at)
	splash_voice.volume_db = -16.0 - distance * 0.9
	splash_voice.play()


func _make_sound(duration: float, frequency: float, decay: float, noise_level: float) -> AudioStreamWAV:
	const SAMPLE_RATE := 22050
	var sample_count := roundi(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var filter := 0.0
	for i in sample_count:
		var time := float(i) / SAMPLE_RATE
		var noise := random.randf_range(-1.0, 1.0)
		filter = lerpf(filter, noise, 0.53)
		var pulse := sin(TAU * frequency * time / (1.0 + time * 4.5))
		var sound := (filter * noise_level + pulse * (1.0 - noise_level)) * exp(-time * decay)
		data.encode_s16(i * 2, roundi(sound * 24500.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.data = data
	return stream
