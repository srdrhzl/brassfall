extends RefCounted

const Mix32 := preload("res://game/mix32.gd")
## Shared-screen team. Slot zero is the existing leader. Other slots share the
## world, projectile pipeline, score and objectives but keep their own state.
const COLORS := [Color("#ffe3ab"), Color("#67f4ea"), Color("#aebbff"), Color("#ff9fdc")]
const RESCUE_RANGE := 2.0
const RESCUE_TIME := 1.25
const TETHER := 8.0
const MAG := 24
const KEYS := {
	&"team2_left": KEY_J, &"team2_right": KEY_L, &"team2_up": KEY_I, &"team2_down": KEY_K,
	&"team2_sprint": KEY_O, &"team2_help": KEY_U, &"team2_fire": KEY_ENTER, &"team2_reload": KEY_P,
}
const PLAY_ACTIONS := [
	"move_left", "move_right", "move_up", "move_down", "aim_left", "aim_right", "aim_up", "aim_down",
	"fire", "knife", "throw_grenade", "underbarrel", "switch_weapon", "sprint", "crouch", "aim_head", "aim_low",
	"interact", "perk_menu", "reload"
]

class Member:
	var actor
	var marker: Node3D
	var tag: Label3D
	var pad := -1
	var down := false
	var rescue := 0.0
	var helping := false
	var immunity := 0.0
	var aim := Vector3.FORWARD
	var velocity := Vector3.ZERO
	var next_round := 0.0
	var reload_left := 0.0
	var ammo := MAG
	var hits := 0
	var rank := 1
	var voice: AudioStreamPlayer

var active := false
var leader_down := false
var members: Array[Member] = []
var _held_bindings: Array = []
var _added_keys: Array[StringName] = []
var _last_wave := 0
var _pad_check := 0.0
var _creatures


func setup(run, count: int) -> void:
	if count <= 1 or run.mode != "survival" or active:
		return
	active = true
	_last_wave = run.wave
	_take_inputs()
	for i in mini(count, 4):
		var m := Member.new()
		m.actor = run.player if i == 0 else run._create_fighter(false, true)
		if i > 0:
			m.actor.position = _free_point(run, i)
			m.actor.reset_physics_interpolation()
			if m.actor.mocap != null:
				var rig = m.actor.mocap
				rig.reads_player_input = false
				rig.equip_rifle(true)
				rig.rifle.global_transform = rig.weapon_mount.global_transform
				m.marker = rig.rifle_muzzle
				m.marker.global_transform = rig.weapon_mount.global_transform * Transform3D(Basis.IDENTITY, run.RIFLE_MUZZLES[run.Loadout.AR])
			else:
				var model: Node3D = run._weapon_model(m.actor, true)
				model.position = Vector3(0.28, 0.91, -0.25) * run.FIGHTER_MODEL_SCALE
				m.marker = model.get_node(^"Muzzle")
			m.voice = AudioStreamPlayer.new()
			m.voice.bus = Mix32.GUNS
			m.voice.stream = run.shot_voices[1].stream
			m.voice.volume_db = Mix32.AK_SINGLE - 5.5
			m.voice.max_polyphony = 2
			m.actor.add_child(m.voice)
		m.tag = run._world_label(m.actor, "", 2.18, COLORS[i])
		m.tag.no_depth_test = true
		m.tag.pixel_size = 0.007
		members.append(m)
	_assign_pads(Input.get_connected_joypads())
	_creatures = run.creatures
	_creatures.team_target = target
	_creatures.team_bite = _bite.bind(run)
	_labels()


func _free_point(run, index: int) -> Vector3:
	var start: Vector3 = run.player.position
	for i in 12:
		var spot := start + Vector3.RIGHT.rotated(Vector3.UP, (i + 4 * index) * TAU / 12.0) * 1.55
		if not run.can_reach_pickup(spot):
			continue
		if run.glacier and (not run.Glacier.inside(spot, 0.5) or not run.Glacier.clear(start, spot)):
			continue
		if run.city and (not run.Avenue.inside(spot, 0.5) or not run.Avenue.clear(start, spot)):
			continue
		var free := true
		for m in members:
			if m.actor.position.distance_squared_to(spot) < 0.72:
				free = false
		if free:
			return spot
	return start


func _take_inputs() -> void:
	# Gameplay actions were mapped to every controller. Leave UI and pause
	# untouched, but do not let a helper's stick/trigger drive player one.
	for action in PLAY_ACTIONS:
		if not InputMap.has_action(action):
			continue
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				_held_bindings.append([action, event])
				InputMap.action_erase_event(action, event)
		Input.action_release(action)
	for name: StringName in KEYS:
		if InputMap.has_action(name):
			continue
		var key := InputEventKey.new()
		key.physical_keycode = KEYS[name]
		InputMap.add_action(name)
		InputMap.action_add_event(name, key)
		_added_keys.append(name)


func close() -> void:
	if not active:
		return
	active = false
	if is_instance_valid(_creatures):
		_creatures.team_target = Callable()
		_creatures.team_bite = Callable()
	_creatures = null
	for pair in _held_bindings:
		if InputMap.has_action(pair[0]) and not InputMap.action_has_event(pair[0], pair[1]):
			InputMap.action_add_event(pair[0], pair[1])
	_held_bindings.clear()
	for action in _added_keys:
		Input.action_release(action)
		InputMap.erase_action(action)
	_added_keys.clear()
	for m in members:
		if is_instance_valid(m.voice):
			m.voice.stop()


func _assign_pads(pads: Array[int]) -> void:
	var free := pads.duplicate()
	for m in members:
		if m.pad >= 0 and m.pad in free:
			free.erase(m.pad)
		else:
			m.pad = -1
	# Keep all connected devices on their existing seats. When a P3/P4
	# controller vanishes, P2 can hand over theirs and use the keyboard.
	for i in range(2, members.size()):
		if members[i].pad < 0 and free.is_empty() and members[1].pad >= 0:
			free.append(members[1].pad)
			members[1].pad = -1
	var first := 1 if pads.size() >= members.size() - 1 else 2
	for i in range(first, members.size()):
		if members[i].pad < 0 and not free.is_empty():
			members[i].pad = free.pop_front()


func scale_quota(base: int) -> int:
	return ceili(base * (1.0 + 0.38 * (members.size() - 1))) if active else base


func target(from: Vector3) -> Node3D:
	var nearest: Node3D = members[0].actor
	var best := INF
	for m in members:
		if not m.down:
			var d: float = m.actor.position.distance_squared_to(from)
			if d < best:
				best = d
				nearest = m.actor
	return nearest


func together(point: Vector3, radius: float = 3.5) -> bool:
	if not active:
		return true
	for m in members:
		if m.down or m.actor.position.distance_squared_to(point) > radius * radius:
			return false
	return true


func redirect(run, damage: int, paced: bool, attacker) -> bool:
	if run.ended or damage <= 0 or run.cinema.time > 0.0:
		return true
	if is_instance_valid(attacker):
		var hit := target(attacker.position)
		if run.city and not run.Avenue.clear(attacker.position, hit.position):
			return true
		if hit != run.player:
			for m in members:
				if m.actor == hit:
					_hurt(run, m, damage, paced)
					return true
	return leader_down


func _bite(victim: Node3D, damage: int, run) -> void:
	if run.ended or run.cinema.time > 0.0:
		return
	if victim == run.player:
		run._damage_player(damage)
		return
	for m in members:
		if m.actor == victim:
			_hurt(run, m, damage, true)
			return


func blast(run, center: Vector3, radius: float, peak_damage: int = 45) -> void:
	for i in range(1, members.size()):
		var m := members[i]
		var d: float = m.actor.global_position.slide(Vector3.UP).distance_to(center.slide(Vector3.UP))
		if d < radius and not run.ended:
			if run.tower and not run.Tower.clear(center, m.actor.global_position):
				continue
			if run.glacier and not run.Glacier.clear(center, m.actor.global_position):
				continue
			if run.city and not run.Avenue.clear(center, m.actor.global_position):
				continue
			_hurt(run, m, maxi(1, roundi(peak_damage * (1.0 - d / radius))), true)


func _hurt(run, m: Member, damage: int, paced: bool) -> void:
	if m.down or (paced and m.immunity > 0.0):
		return
	if run.power_ups != null and run.power_ups.active(run.PowerUps.Kind.SHIELD):
		return
	m.actor.hp = maxi(0, m.actor.hp - damage)
	if paced:
		m.immunity = 0.66
	run._play_hit(m.actor)
	if m.actor.hp == 0:
		_knock(run, m)


func knock_leader(run) -> void:
	leader_down = true
	run.player_velocity = Vector3.ZERO
	run._silence_bursts()
	_knock(run, members[0])


func _knock(run, m: Member) -> void:
	m.down = true
	m.rescue = 0.0
	m.velocity = Vector3.ZERO
	m.actor.hp = 0
	if m.actor.mocap != null:
		var rig = m.actor.mocap
		rig.clip = &"W2_Crouch_Aim_Idle_v2"
		rig.playback.travel(rig.clip)
		rig.animation.set("parameters/Pace/scale", 1.0)
		rig.animation.advance(0.2)
	else:
		m.actor.body.rotation.x = -1.25
	m.tag.position.y = 1.65
	for other in members:
		if not other.down:
			return
	run._finish(false)


func _rescue(run, delta: float) -> void:
	for i in members.size():
		var m := members[i]
		if not m.down:
			continue
		var helped := false
		for other in members:
			if other.down or not other.helping:
				continue
			if other.actor.position.distance_squared_to(m.actor.position) <= RESCUE_RANGE * RESCUE_RANGE:
				var start: Vector3 = other.actor.global_position + Vector3.UP
				var end: Vector3 = m.actor.global_position + Vector3.UP
				if run.glacier and not run.Glacier.clear(start, end):
					continue
				if run.city and not run.Avenue.clear(start, end):
					continue
				if not start.is_equal_approx(end) and not run._surface_contact(start, start.direction_to(end), start.distance_to(end)).is_empty():
					continue
				helped = true
				other.helping = false
				break
		m.rescue = m.rescue + delta if helped else 0.0
		if m.rescue < RESCUE_TIME:
			continue
		m.rescue = 0.0
		m.actor.body.rotation.x = 0.0
		m.actor.hp = 50
		m.tag.position.y = 2.18
		m.down = false
		m.immunity = 2.0
		if i == 0:
			leader_down = false
			run.immunity = 2.0
		run._ring(m.actor.position, COLORS[i], 1.5, 0.5)
		run._show_feedback("P%d yeniden ayakta" % (i + 1))


func credit(projectile) -> void:
	var slot: int = projectile.squad_slot
	if slot <= 0 or slot >= members.size():
		return
	var m := members[slot]
	# Each helper fires a single projectile. Do not award another hit as it
	# pierces or bounces, even if a newer shot has landed in between.
	projectile.squad_slot = 0
	m.hits += 1
	m.rank = mini(6, 1 + floori(m.hits / 8.0))


static func _stick(v: Vector2) -> Vector2:
	var size := v.length()
	if size <= 0.22:
		return Vector2.ZERO
	return v * (minf((size - 0.22) / 0.78, 1.0) / size)


func advance(run, delta: float) -> void:
	if not active or run.ended:
		return
	run.zoom_level = maxf(run.zoom_level, 0.90)
	_pad_check -= delta
	if _pad_check <= 0.0:
		_pad_check = 0.45
		_assign_pads(Input.get_connected_joypads())
	members[0].helping = not leader_down and Input.is_action_pressed("interact")
	for i in range(1, members.size()):
		var m := members[i]
		m.immunity = maxf(m.immunity - delta, 0.0)
		m.helping = false
		if not m.down:
			if _last_wave != run.wave:
				m.actor.hp = mini(100, m.actor.hp + 18)
			_controls(run, m, i, delta)
		# Stay on the shared screen. A stranded actor rejoins only if a wall
		# keeps them outside the tether. Downed allies must still be revived.
		if m.actor.position.distance_squared_to(run.player.position) > TETHER * TETHER:
			m.actor.position = _free_point(run, i)
			if run.tower or run.glacier or run.city:
				m.velocity = Vector3.ZERO
			m.actor.reset_physics_interpolation()
	_last_wave = run.wave
	_rescue(run, delta)
	_labels()


func _controls(run, m: Member, i: int, delta: float) -> void:
	var movement := Vector2.ZERO
	var look := Vector2.ZERO
	var fire := false
	var reload_now := false
	var sprint := false
	if m.pad >= 0:
		movement = _stick(Vector2(Input.get_joy_axis(m.pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(m.pad, JOY_AXIS_LEFT_Y)))
		look = _stick(Vector2(Input.get_joy_axis(m.pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(m.pad, JOY_AXIS_RIGHT_Y)))
		fire = Input.get_joy_axis(m.pad, JOY_AXIS_TRIGGER_RIGHT) > 0.35
		sprint = Input.is_joy_button_pressed(m.pad, JOY_BUTTON_LEFT_SHOULDER)
		m.helping = Input.is_joy_button_pressed(m.pad, JOY_BUTTON_A)
		reload_now = Input.is_joy_button_pressed(m.pad, JOY_BUTTON_X)
	if i == 1:
		movement = (movement + Input.get_vector("team2_left", "team2_right", "team2_up", "team2_down")).limit_length()
		fire = fire or Input.is_action_pressed("team2_fire")
		sprint = sprint or Input.is_action_pressed("team2_sprint")
		m.helping = m.helping or Input.is_action_pressed("team2_help")
		reload_now = reload_now or Input.is_action_just_pressed("team2_reload")
	if m.helping:
		fire = false
	var speed: float = run.JOG_SPEED if sprint else run.WALK_SPEED
	var desired: Vector3 = run._screen_direction(movement) * speed
	var gap: Vector3 = run.player.position - m.actor.position
	if gap.length_squared() > 6.5 * 6.5:
		# Follow the bend when terrain blocks the direct path to the leader.
		if run.tower:
			gap = run.Tower.waypoint(m.actor.position, run.player.position) - m.actor.position
		elif run.glacier:
			gap = run.Glacier.waypoint(m.actor.position, run.player.position) - m.actor.position
		elif run.city:
			gap = run.Avenue.waypoint(m.actor.position, run.player.position) - m.actor.position
		if desired.dot(gap) <= 0.0:
			desired = gap.normalized() * (run.JOG_SPEED + 0.8)
	m.velocity = m.velocity.move_toward(desired, delta * run.PLAYER_ACCELERATION)
	var before: Vector3 = m.actor.position
	run._move_in_arena(m.actor, m.velocity * delta, 0.5)
	if run.world == null and not run.tower and not run.glacier and not run.city:
		m.actor.position.x = clampf(m.actor.position.x, -run.ARENA.x + 0.5, run.ARENA.x - 0.5)
		m.actor.position.z = clampf(m.actor.position.z, -run.ARENA.y + 0.5, run.ARENA.y - 0.5)
	var step: Vector3 = m.actor.position - before
	m.velocity = step / delta
	var manual := look.length_squared() > 0.01
	if manual:
		var pitch := maxf(0.1, absf(run.camera.global_basis.z.y))
		m.aim = run._screen_direction(Vector2(look.x, look.y / pitch)).normalized()
	elif not step.is_zero_approx() and not fire:
		m.aim = step.normalized()
	m.next_round = maxf(0.0, m.next_round - delta)
	if m.reload_left > 0.0:
		m.reload_left = maxf(0.0, m.reload_left - delta)
		if m.reload_left == 0.0:
			m.ammo = MAG
	elif m.ammo == 0 or (reload_now and m.ammo < MAG):
		m.reload_left = 1.25
		if m.actor.mocap != null:
			m.actor.mocap.reload_duration = m.reload_left
			m.actor.mocap.reload_left = m.reload_left
	var ready := fire and m.next_round <= 0.0 and m.reload_left <= 0.0
	var goal := Vector3.INF
	if ready:
		goal = _assist(run, m, manual)
		if goal.is_finite():
			m.aim = (goal - m.actor.position).slide(Vector3.UP).normalized()
	var old_yaw: float = m.actor.rotation.y
	m.actor.rotation.y = rotate_toward(old_yaw, atan2(-m.aim.x, -m.aim.z), delta * 16.0)
	if m.actor.mocap != null:
		m.actor.mocap.move(step, m.velocity.length() > run.JOG_ENTER_SPEED, delta, angle_difference(old_yaw, m.actor.rotation.y) / delta)
		var rig = m.actor.mocap
		var desired_aim: Vector3 = rig.aim_pivot().direction_to(goal) if goal.is_finite() else m.aim
		var swing := Quaternion(-m.marker.global_basis.z.normalized(), desired_aim)
		if swing.get_angle() > 0.58:
			swing = Quaternion.IDENTITY.slerp(swing, 0.58 / swing.get_angle())
		rig.rotate_upper_body(Basis(swing))
	else:
		run._animate_fighter(m.actor, step.length() / (delta * speed), delta, step.length() * 3.0)
	if ready and -m.actor.basis.z.dot(m.aim) > 0.95:
		_shoot(run, m, i, goal)


func _assist(run, m: Member, manual: bool) -> Vector3:
	var best := 18.0 * 18.0
	var at := Vector3.INF
	for family in 2:
		var group: Array = run.enemies if family == 0 else run.creatures.living
		for target_actor in group:
			var gap: Vector3 = target_actor.position - m.actor.position
			var d := gap.length_squared()
			if d < 0.00001 or d >= best or (manual and m.aim.dot(gap.normalized()) < 0.96):
				continue
			if run.tower and not run.Tower.clear(m.actor.position, target_actor.position):
				continue
			if run.glacier and not run.Glacier.clear(m.actor.position, target_actor.position):
				continue
			if run.city and not run.Avenue.clear(m.actor.position, target_actor.position):
				continue
			var point: Vector3 = run._hit_center(target_actor) if family == 0 else target_actor.global_position + Vector3.UP * target_actor.height * 0.55
			var eye: Vector3 = m.actor.global_position + Vector3.UP * 1.22
			if not run._surface_contact(eye, eye.direction_to(point), eye.distance_to(point)).is_empty():
				continue
			best = d
			at = point
	return at


func _shoot(run, m: Member, i: int, point: Vector3) -> void:
	var muzzle := m.marker.global_position
	if not point.is_finite():
		point = muzzle + m.aim * 20.0
	# Keep the shot on the character side of cover at point-blank range.
	var back: Vector3 = m.actor.global_position + Vector3.UP * muzzle.y
	if ((run.tower and not run.Tower.clear(back, muzzle))
			or (run.glacier and not run.Glacier.clear(back, muzzle))
			or (run.city and not run.Avenue.clear(back, muzzle))
			or not run._surface_contact(back, back.direction_to(muzzle), back.distance_to(muzzle)).is_empty()):
		muzzle = back
	var direction := muzzle.direction_to(point)
	if direction.dot(m.aim) <= 0.0:
		muzzle = back
		direction = back.direction_to(point)
	var shot = run.Projectile.new()
	run.salvo += 1
	run.shots_fired += 1
	shot.salvo = run.salvo
	shot.squad_slot = i
	shot.shot_position = m.actor.global_position
	shot.position = muzzle
	shot.segment_origin = muzzle
	shot.direction = direction
	shot.reach = run.ARENA.length() * 2.1
	shot.speed = shot.reach / run.TRIAL_FLIGHT_SECONDS
	shot.pellet_count = 1
	shot.spread_applied = true
	shot.power = 0.90 + 0.06 * (m.rank - 1)
	shot.tracer = run.projectile_fx.add_tracer(muzzle, false, true)
	shot.tracer.max_tail = run.PELLET_TRACE_LENGTH
	run.projectiles.append(shot)
	run.gun_vfx.fire_muzzle(muzzle, direction, true, m.marker, false)
	m.voice.play()
	m.ammo -= 1
	m.next_round = 0.16
	if m.actor.mocap != null:
		m.actor.mocap.play_shot(true)


func _labels() -> void:
	for i in members.size():
		var m := members[i]
		var label := "P%d  %d" % [i + 1, m.actor.hp]
		if m.down:
			var help_key := "U / A" if i == 0 else "F / A"
			label = "P%d  ·  %s  YARDIM  %d%%" % [i + 1, help_key, floori(100 * m.rescue / RESCUE_TIME)]
		elif i > 1 and m.pad < 0:
			label = "P%d  KUMANDA?" % (i + 1)
		elif i > 0:
			label += "  ·  S%d  ·  %s" % [m.rank, "…" if m.reload_left > 0.0 else str(m.ammo)]
		if m.tag.text != label:
			m.tag.text = label
			m.tag.modulate = Color("#ff826b") if m.down else COLORS[i]
