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
const FIGHTER_MODEL_SCALE := 1.43
const FALLBACK_WALK_CYCLE := 0.42
const FALLBACK_CHASE_CYCLE := 0.70
const RELAY_LOCATIONS := [Vector3(-5.0, 0, -2.1), Vector3(0, 0, 1.3), Vector3(5.4, 0, -2.8), Vector3(-0.9, 0, -4.5)]
const EXTRACTION := Vector3(8.4, 0, 4.7)
const CAPACITY := [4, 24]
const HIT_RADIUS := 0.47
const WALKER_RADIUS := 0.42
const PELLET_ANGLES := [0.0, -0.022, 0.022, -0.044, 0.044]
const PELLET_SPEEDS := [23.0, 24.2, 22.5, 21.6, 24.6]
const POINT_BLANK := 2.0
const DISTANT := 5.0
const BULLET_HEIGHT := 1.37
const TORSO_HALF_HEIGHT := 0.60
const MOUSE_AIM_GRACE := 1.2
const UPRIGHT_CONTACT_WINDOWS := [Vector2(0.065, 0.21), Vector2(0.48, 0.70)]
const CRAWL_CONTACT_WINDOWS := [Vector2(0.43, 0.72)]
const FALLBACK_CONTACT_WINDOWS := [Vector2(0.35, 0.64)]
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
	var launch_position: Vector3
	var shot_position: Vector3
	var direction: Vector3
	var traveled := 0.0
	var speed: float
	var reach: float
	var salvo: int
	var pellet: int
	var pellet_count: int
	var tracer: ProjectileFX.Tracer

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
var selected_weapon := 0
var ammo := [4, 24]
var has_rifle := false
var aim := Vector3(0, 0, -1)
var using_pad := false
var aiming_at_cursor := false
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
var projectile_fx: ProjectileFX
var effects: Array[Dictionary] = []
var corpses: Array[Node3D] = []
var detached_limbs: Array[Node3D] = []
var relays: Array[Node3D] = []
var relay_lights: Array[MeshInstance3D] = []
var relay_tags: Array[Label3D] = []
var player: Fighter
var camera: Camera3D
var weapon: Node3D
var rifle_drop: Node3D
var infected_audio := preload("res://game/infected_audio.gd").new()
var footsteps := preload("res://game/footsteps.gd").new()
var rifle_drop_model: Node3D
var extraction_marker: Node3D
var shot_voices: Array[AudioStreamPlayer] = []
var splash_voice: AudioStreamPlayer2D
var reload_sound: AudioStreamPlayer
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
	using_reference_stage = ReferenceStage.build(self, camera, layout)
	using_coastal_plate = layout == 0 and using_reference_stage
	if not using_reference_stage:
		Scenery.build(self, layout, tint, ARENA)
	projectile_fx = ProjectileFX.new()
	projectile_fx.camera = camera
	add_child(projectile_fx)
	add_child(infected_audio)
	add_child(footsteps)
	player = _create_fighter(false, true)
	player.position = Vector3(-3.8, 0, 6.5) if using_coastal_plate else Vector3(-1.2, 0, 4.2)
	_set_weapon(0)
	if mode == "story":
		_create_objectives()
	_create_hud()
	_create_audio()
	_prepare_wave()
	_update_hud()


func _exit_tree() -> void:
	for voice in shot_voices:
		voice.stop()
	if is_instance_valid(reload_sound):
		reload_sound.stop()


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


func _physics_process(delta: float) -> void:
	if ended:
		return
	age += delta
	immunity = maxf(0.0, immunity - delta)
	fire_delay = maxf(0.0, fire_delay - delta)
	recoil = move_toward(recoil, 0.0, delta * 5.8)
	feedback_time = maxf(0.0, feedback_time - delta)
	_move_player(delta)
	_process_projectiles(delta)
	_process_weapon(delta)
	if ended:
		return
	_process_wave(delta)
	_move_enemies(delta)
	_process_effects(delta)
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
	var jogging := Input.is_action_pressed("sprint")
	var max_speed := JOG_SPEED if jogging else WALK_SPEED
	var previous_position := player.position
	var desired_step := _screen_direction(movement) * max_speed * delta
	_move_in_arena(player, desired_step, 0.5)
	var step := player.position - previous_position
	aiming_at_cursor = false
	if aim_stick.length_squared() > 0.01:
		var pitch := maxf(0.1, absf(camera.global_basis.z.y))
		aim = _screen_direction(Vector2(aim_stick.x, aim_stick.y / pitch)).normalized()
	elif not using_pad and (age - last_mouse_aim < MOUSE_AIM_GRACE or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		aiming_at_cursor = true
		var target_height := player.global_position.y + BULLET_HEIGHT
		var offset := _cursor_aim_point(get_viewport().get_mouse_position(), target_height) - player.global_position
		offset.y = 0.0
		if offset.length_squared() > 0.09:
			aim = offset.normalized()
	elif step.length_squared() > 0.00001:
		aim = step.normalized()
	player.rotation.y = atan2(-aim.x, -aim.z)
	if is_instance_valid(player.mocap):
		player.mocap.move(global_basis * step, jogging, delta)
		return
	_animate_fighter(player, clampf(step.length() / (max_speed * delta), 0.0, 1.0), delta)
	player.body.rotation.x = recoil * 0.12
	weapon.position.z = (-0.28 + recoil * 0.23) * FIGHTER_MODEL_SCALE
	weapon.rotation.x = sin(maxf(0.0, reload_delay) * 4.2) * 0.31 + recoil * 0.16


func _cursor_aim_point(point: Vector2, muzzle_height: float) -> Vector3:
	var ray := camera.project_ray_normal(point)
	var origin := camera.project_ray_origin(point)
	var nearest := INF
	var midpoint := 0.0
	for enemy in enemies:
		var interval := _shot_interval(origin, ray, enemy)
		if interval.x < nearest:
			nearest = interval.x
			midpoint = (interval.x + interval.y) * 0.5
	if nearest < INF:
		return origin + ray * midpoint
	var intersection: Variant = Plane(Vector3.UP, muzzle_height).intersects_ray(origin, ray)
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
			ammo[selected_weapon] = CAPACITY[selected_weapon]
	if Input.is_action_just_pressed("reload"):
		_start_reload()
	if Input.is_action_pressed("fire") and fire_delay <= 0.0 and reload_delay <= 0.0:
		if ammo[selected_weapon] == 0:
			_start_reload()
		else:
			_fire()


func _start_reload() -> void:
	if reload_delay > 0.0 or ammo[selected_weapon] == CAPACITY[selected_weapon]:
		return
	reload_delay = 1.12 if selected_weapon == 0 else 1.38
	reload_sound.play()


func _fire() -> void:
	ammo[selected_weapon] -= 1
	var rifle := selected_weapon == 1
	fire_delay = 0.11 if rifle else 0.63
	recoil = 0.46 if rifle else 1.0
	shot_voices[selected_weapon].play()
	var muzzle := _weapon_muzzle()
	var target := _cursor_aim_point(get_viewport().get_mouse_position(), muzzle.y) if aiming_at_cursor else _directional_aim_point(muzzle.y)
	var shot_direction := muzzle.direction_to(target)
	if shot_direction.is_zero_approx():
		shot_direction = aim
	salvo += 1
	var angles := [0.0] if rifle else PELLET_ANGLES
	for index in angles.size():
		_launch_projectile(muzzle, shot_direction.rotated(Vector3.UP, angles[index]), rifle, index, angles.size())
	if is_instance_valid(player.mocap):
		player.mocap.play_shot(rifle)
	elif is_instance_valid(player.visual_actor) and player.visual_actor.has_method("play_recoil"):
		player.visual_actor.call("play_recoil")
	var sparks_direction := shot_direction.slide(Vector3.UP).normalized()
	_add_sparks(to_local(muzzle), global_basis.inverse() * (aim if sparks_direction.is_zero_approx() else sparks_direction), 3 if rifle else 7)
	var flash := _mesh(self, sphere_geometry, to_local(muzzle), Vector3(0.24, 0.22, 0.26), _material(Color("#ffe8aa"), true))
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var muzzle_light := OmniLight3D.new()
	muzzle_light.light_color = Color("#ffcc85")
	muzzle_light.light_energy = 1.7
	muzzle_light.omni_range = 3.8
	add_child(muzzle_light)
	muzzle_light.global_position = muzzle
	effects.append({"node": flash, "time": 0.055, "kind": "flash"})
	effects.append({"node": muzzle_light, "time": 0.065, "kind": "flash"})


func _weapon_muzzle() -> Vector3:
	if is_instance_valid(player.mocap) and selected_weapon == 1:
		return player.mocap.rifle_muzzle.global_position
	if is_instance_valid(player.visual_actor) and player.visual_actor.visible:
		return player.visual_actor.call("muzzle_position")
	# The shared weapon model has its barrel tip at this local coordinate.
	return weapon.to_global(Vector3(0, 0.048, -0.705))


func _launch_projectile(muzzle: Vector3, direction: Vector3, rifle: bool, index: int, count: int) -> void:
	var projectile := Projectile.new()
	projectile.shot_position = player.global_position
	projectile.launch_position = muzzle
	projectile.direction = direction
	projectile.speed = 31.0 if rifle else PELLET_SPEEDS[index]
	projectile.reach = 16.0 if rifle else 8.0
	projectile.salvo = salvo
	projectile.pellet = index
	projectile.pellet_count = count
	projectile.tracer = projectile_fx.add_tracer(muzzle, rifle)
	projectiles.append(projectile)


func _process_projectiles(delta: float) -> void:
	for index in range(projectiles.size() - 1, -1, -1):
		var projectile := projectiles[index]
		var direction := projectile.direction
		var start := projectile.launch_position + direction * projectile.traveled
		var step := minf(projectile.speed * delta, projectile.reach - projectile.traveled)
		var target: Fighter
		var hit_region := HitRegion.TORSO
		# Bound the full horizontal sweep, including the extended crawl pose.
		var end := start + direction * step
		var sweep := Rect2(Vector2(start.x, start.z), Vector2.ZERO).expand(Vector2(end.x, end.z)).grow(3.0)
		for enemy in enemies:
			var at := enemy.global_position
			if not sweep.has_point(Vector2(at.x, at.z)):
				continue
			var interval := _shot_interval(start, direction, enemy)
			if interval.x <= step:
				step = interval.x
				target = enemy
				hit_region = int(interval.z)
		projectile.traveled += step
		var head := projectile.launch_position + direction * projectile.traveled
		var tail_length := 0.94 if projectile.pellet_count == 1 else (0.65 if projectile.pellet == 0 else 0.38)
		var tail := projectile.launch_position + direction * maxf(0.0, projectile.traveled - tail_length)
		projectile.tracer.draw_segment(tail, head)
		if is_instance_valid(target):
			_projectile_impact(projectile, target, head, hit_region)
			effects.append({"node": projectile.tracer, "time": 0.037, "kind": "flash"})
			projectiles.remove_at(index)
		elif projectile.traveled >= projectile.reach:
			projectile.tracer.queue_free()
			projectiles.remove_at(index)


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
	var falloff := lerpf(1.0, 2.0 / 3.0, smoothstep(POINT_BLANK, DISTANT, distance))
	var budget := roundi(_walker_health() * falloff)
	var pellet := projectile.pellet
	var count := projectile.pellet_count
	# Partition the rounded damage of one trigger across its pellets.
	var damage := floori(float(budget * (pellet + 1)) / count) - floori(float(budget * pellet) / count)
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

		var facing := atan2(-offset.x, -offset.z)
		if distance > 0.001:
			enemy.rotation.y = lerp_angle(enemy.rotation.y, facing, minf(delta * 11.0, 1.0))
		var attack_reach := (1.05 if enemy.crawling else 0.96)
		if distance <= attack_reach and enemy.attack_cooldown <= 0.0 and enemy.stagger <= 0.0:
			if distance > 0.001:
				enemy.rotation.y = facing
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
		if distance > attack_reach * 0.81:
			var step := minf(pace * delta, distance - attack_reach * 0.81)
			_move_in_arena(enemy, _enemy_separation(enemy, offset) * step, 0.4)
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
	var windows := FALLBACK_CONTACT_WINDOWS
	if enemy.zombie_rig != null:
		windows = CRAWL_CONTACT_WINDOWS if enemy.crawling else UPRIGHT_CONTACT_WINDOWS
	var hero_bottom := player.global_position + Vector3.UP * 0.13
	var hero_top := player.global_position + Vector3.UP * 1.64
	for window: Vector2 in windows:
		var from := maxf(previous, window.x * enemy.swing_duration)
		var to := minf(enemy.swing_time, window.y * enemy.swing_duration)
		if from > to:
			continue
		for index in mini(enemy.swing_hands.size(), hands_now.size()):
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
		if is_instance_valid(enemy.carried_rifle):
			enemy.carried_rifle.hide()
		_spawn_rifle(enemy.position)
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
	reload_sound.play()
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


func _spawn_rifle(location: Vector3) -> void:
	rifle_drop = Node3D.new()
	rifle_drop.position = location
	add_child(rifle_drop)
	rifle_drop_model = _weapon_model(rifle_drop, true)
	rifle_drop_model.position.y = 1.12
	rifle_drop_model.rotation.y = random.randf_range(-PI, PI)
	var drop := rifle_drop_model.create_tween()
	drop.set_parallel(true)
	drop.tween_property(rifle_drop_model, "position:y", 0.12, 0.40).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	drop.tween_property(rifle_drop_model, "rotation:z", 1.46, 0.40)
	drop.chain().tween_property(rifle_drop_model, "position:y", 0.16, 0.07).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	drop.chain().tween_property(rifle_drop_model, "position:y", 0.09, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.52
	ring.outer_radius = 0.58
	_mesh(rifle_drop, ring, Vector3(0, 0.04, 0), Vector3.ONE, _material(MINT, true))
	_world_label(rifle_drop, "OTOMATİK TÜFEK", 1.04, MINT)
	_show_feedback("Özel harekâtçı tüfeğini düşürdü")


func _set_weapon(index: int) -> void:
	selected_weapon = index
	reload_delay = 0.0
	if is_instance_valid(player.mocap):
		if not is_instance_valid(weapon):
			weapon = _mounted_shotgun(player.mocap.weapon_mount)
		weapon.visible = index == 0
		player.mocap.equip_rifle(index == 1)
		return
	if is_instance_valid(weapon):
		weapon.queue_free()
	weapon = _weapon_model(player, index == 1)
	weapon.position = Vector3(0.28, 0.91, -0.25) * FIGHTER_MODEL_SCALE
	weapon.scale = Vector3.ONE * FIGHTER_MODEL_SCALE
	if is_instance_valid(player.visual_actor):
		var baked_weapon: bool = player.visual_actor.call("set_rifle_equipped", index == 1)
		player.visual_actor.visible = baked_weapon
		player.body.visible = not baked_weapon
		weapon.visible = not baked_weapon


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
	pump.rotation.x = PI * 0.5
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
		_mesh(model, box_geometry, Vector3(0, -0.023, -0.42), Vector3(0.16, 0.12, 0.26), stock)
	return model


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
		carried.position = Vector3(0.025, -0.31, 0)
		carried.rotation.x = 1.18
		carried.scale = Vector3.ONE * 0.75
	if is_player:
		fighter.mocap = MocapHero.attach(fighter) as MocapHero
		if is_instance_valid(fighter.mocap):
			fighter.mocap.foot_planted.connect(_foot_contact.bind(true))
			fighter.body.hide()
			return fighter
	if using_reference_stage:
		var role := "hero" if is_player else ("officer" if officer else "walker")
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
	footsteps.play_step(at.distance_to(player.position), is_player)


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
		spark.look_at(origin + velocity)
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
	var weapon_name := "Pompalı" if selected_weapon == 0 else "Otomatik tüfek"
	ammo_hud.text = "%s  %02d / %02d" % [weapon_name, ammo[selected_weapon], CAPACITY[selected_weapon]]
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
		crosshair.position = camera.unproject_position(_directional_aim_point(_weapon_muzzle().y)) - crosshair.size * 0.5


func _show_feedback(message: String) -> void:
	feedback = message
	feedback_time = 2.6


func _create_audio() -> void:
	for rifle: bool in [false, true]:
		var voice := AudioStreamPlayer.new()
		voice.stream = preload("res://game/combat_audio.gd").voice(rifle)
		voice.volume_db = -9.5 if rifle else -7.0
		voice.max_polyphony = 4
		add_child(voice)
		shot_voices.append(voice)
	splash_voice = AudioStreamPlayer2D.new()
	splash_voice.stream = preload("res://game/combat_audio.gd").splash()
	splash_voice.max_distance = 1500.0
	add_child(splash_voice)
	projectile_fx.connect("floor_splash", _on_floor_splash)
	reload_sound = AudioStreamPlayer.new()
	reload_sound.volume_db = -23.0
	add_child(reload_sound)
	reload_sound.stream = _make_sound(0.075, 330.0, 49.0, 0.32)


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
