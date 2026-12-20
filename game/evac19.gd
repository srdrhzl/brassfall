extends RefCounted
## Son Tahliye. All clocks belong to the pausable run. No autoload state, timers,
## independent input polling or competing wave-completion path.
const Survival := preload("res://game/survival.gd")
const TEAL := Color("#65f4ce")
const AMBER := Color("#ffb84f")
const DEFENSE_TIME := 90.0
const HOLD_RADIUS := 8.5
const REACH := 1.85
const AIRLIFT := 8.0
const CRAFT_OFFSET := Vector3(-1.45, 0.04, -1.65)
const TOWER_LANE := 14.7
const TOWER_DOOR := 1.55
const RESCUE_TIME := 12.0
enum Phase { TASK, DEFEND, BOARD, RESCUE }
enum Job { ANTENNA, MEDICAL, SIGNAL, POWER }
const TITLES := ["RÖLE", "İLAÇ", "İŞARET", "ENERJİ"]
const ACTIONS := ["Röleyi ayarla", "İlaç çantasını al", "İlk işareti yak", "Aküyü bağla"]
const SECOND := ["", "İlacı sığınağa götür", "İkinci işareti yak", ""]

var phase := Phase.TASK
var tasks: Array[int] = []
var completed := 0
var target := Vector3.ZERO
var landing := Vector3.ZERO
var sos := Vector3.INF
var rescued := false
var remaining := DEFENSE_TIME
var _second := false
var _calibration := 0.0
var _rescue_left := 0.0
var _next_spawn := 0.85
var _pack_delay := 26.0
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _scene: Node3D
var _marker: Node3D
var _tag: Label3D
var _zone: Node3D
var _sos_marker: Node3D
var helicopter: Node3D
var _landing_yaw := 2.35
var _hold_radius := HOLD_RADIUS
var _craft_offset := CRAFT_OFFSET
var _approach := Vector3(19, 11, -12)
var _rotor: Node3D
var _tail_rotor: Node3D
var _lamp: MeshInstance3D
var _squad: RefCounted


func setup(run: Node) -> void:
	_rng.seed = hash([run.random.seed, run.map_id, "Tahliye"])
	# Three distinct activities per run, with a fresh reachable site for every leg.
	var pool := [Job.ANTENNA, Job.MEDICAL, Job.SIGNAL, Job.POWER]
	for i in 3:
		tasks.append(pool.pop_at(_rng.randi_range(0, pool.size() - 1)))
	_scene = Node3D.new()
	_scene.name = "Son Tahliye"
	run.add_child(_scene)
	_marker = _beacon(run, TEAL)
	_tag = _label(run, _marker, "", TEAL)
	_sos_marker = _beacon(run, AMBER)
	_label(run, _sos_marker, "SOS  +1500", AMBER)
	_sos_marker.hide()
	_hold_radius = 3.95 if run.map_id == "tower" else HOLD_RADIUS
	if run.map_id == "city":
		# Descend along the avenue, not diagonally through the corner blocks.
		_hold_radius = 6.0
		_landing_yaw = 0.0
		_craft_offset = Vector3(-1.45, CRAFT_OFFSET.y, 0.0)
		_approach = Vector3(0.0, 11.0, 21.0)
	if run.map_id == "glacier":
		_hold_radius = 2.40
		# The northeast approach leaves room for the full rotor between the two ridges.
		var axis := Vector3(0.6, 0.0, -0.8)
		_landing_yaw = atan2(axis.x, axis.z)
		_craft_offset = Vector3.UP.cross(axis) * 1.04 + Vector3.UP * CRAFT_OFFSET.y
		_approach = axis * 19.0 + Vector3.UP * 11.0
	_zone = _ring_model(run, _scene, _hold_radius, TEAL)
	_zone.hide()
	_aircraft(run)
	_squad = run.get("squad")
	run.cinema.enabled = false
	run.nemesis_enabled = false
	run.wave_delay = 0.0
	run.final_wave = 0
	run.power_ups.begin_stage()
	_pressure(run, 1)
	_task_site(run)
	_banner(run, "SON TAHLİYE", "Üç görevi bitir  ·  İniş alanını koru")


func _pressure(run: Node, level: int) -> void:
	run.wave = level
	run.wave_clock = 0.0
	run.wave_spawned = 0
	run.wave_kills = 0
	run.wave_quota = Survival.quota(level)


func _banner(run: Node, heading: String, note: String, tint := TEAL) -> void:
	if is_instance_valid(run.hud_fx):
		run.hud_fx.wave_banner(heading, note, tint)


func _landing_clear(run: Node, point: Vector3) -> bool:
	var fuselage := point + CRAFT_OFFSET
	var tail := Vector3(2.22, 0.0, -2.22)
	if run.map_id == "city":
		fuselage = point + _craft_offset
		tail = Vector3.BACK * 4.8
		return (run.Avenue.inside(point, _hold_radius) and run.Avenue.inside(fuselage, 4.5)
				and run.Avenue.inside(fuselage + tail, 1.15) and run.Avenue.clear(fuselage, fuselage + tail))
	if run.map_id == "glacier":
		fuselage = point + _craft_offset
		tail = Vector3.BACK.rotated(Vector3.UP, _landing_yaw) * 4.8
		if not point.is_zero_approx() or not run.Glacier.inside(point, _hold_radius):
			return false
		return run.Glacier.inside(fuselage, 4.5) and run.Glacier.inside(fuselage + tail, 1.15) and run.Glacier.clear(fuselage, fuselage + tail)
	if run.map_id == "tower":
		# The outer rotor tips can overhang the parapet. The inner tips must
		# stay clear of the central wall, and both skids remain on the balcony.
		var out := point.normalized()
		fuselage = point + out * TOWER_DOOR + Vector3.UP * CRAFT_OFFSET.y
		tail = Vector3.UP.cross(out) * 4.8
		if not run.Tower.inside(point, _hold_radius) or not run.Tower.inside(fuselage, 1.3):
			return false
		if not run.Tower.inside(fuselage - out * 4.44) or not run.Tower.inside(fuselage + tail, 1.15):
			return false
	elif run.map_id in ["citadel", "oasis"]:
		# Allow for the full 8.88 m rotor and the tail aligned with the crossing.
		tail = Vector3.RIGHT * 4.8
		if not run.court.inside(fuselage, 4.5) or not run.court.inside(fuselage + tail, 1.1):
			return false
	for sample: Vector3 in [fuselage, fuselage + tail]:
		if run.map_id == "grove" and not run.Grove.inside(sample, 2.4):
			return false
		if run.world != null:
			if not run.world.clear_at(sample, 2.4):
				return false
		else:
			if absf(sample.x) > run.ARENA.x - 2.4 or absf(sample.z) > run.ARENA.y - 2.4 or sample.z < run.projectile_surfaces.shore_z + 2.4:
				return false
			if run.wagon != null and run._wagon_box(2.4).has_point(sample):
				return false
		if not run.props.clear_at(sample, 2.4):
			return false
	return true


func _site(run: Node, distance: float, avoid := Vector3.INF, for_landing := false) -> Vector3:
	var origin: Vector3 = run.player.position
	var angle := _rng.randf_range(0.0, TAU)
	if run.map_id == "city" and for_landing:
		# Parked cars start outside the junction. Keep the boarding point beside the door.
		if not _landing_clear(run, Vector3.ZERO):
			_craft_offset = Vector3.UP * CRAFT_OFFSET.y
		return Vector3.ZERO
	if run.map_id == "glacier":
		if for_landing:
			if not _landing_clear(run, Vector3.ZERO):
				_craft_offset = Vector3.UP * CRAFT_OFFSET.y
			return Vector3.ZERO
		var reach := distance * _rng.randf_range(0.88, 1.12)
		var goal: Vector3 = run.Glacier.open_spot(origin, reach, angle, 0.8, avoid)
		if goal.is_finite() or avoid.is_finite():
			return goal
		# The central clearing is always reachable for a mandatory task.
		return Vector3.ZERO
	if run.map_id == "tower":
		# Follow the arc in either direction. Avoid placing a marker across
		# the solid center or on the outer lip, even when starting at a rail.
		var radial := origin.slide(Vector3.UP).normalized()
		if radial.is_zero_approx():
			radial = Vector3.BACK
		var turn := 1.0 if angle < PI else -1.0
		for scale in [1.0, 0.78, 0.62]:
			for side in [turn, -turn]:
				var arc := distance * float(scale) * float(side) / TOWER_LANE
				var goal := radial.rotated(Vector3.UP, arc) * TOWER_LANE
				if goal.distance_squared_to(avoid) <= 16.0 or not run.can_reach_pickup(goal):
					continue
				if not for_landing or _landing_clear(run, goal):
					return goal
		if for_landing:
			return radial * TOWER_LANE
	if for_landing and run.map_id in ["citadel", "oasis"]:
		# Keep the hull over the central lane and leave the boarding marker
		# on the near side. Vary the site without moving onto water or stairs.
		var hub: Vector3 = run.court.center - Vector3(0, 0, CRAFT_OFFSET.z)
		var offset := clampf(origin.x - hub.x + cos(angle) * distance, -6.0, 6.0)
		for dx: float in [offset, -offset, 0.0, -5.0, 5.0]:
			var door := hub + Vector3.RIGHT * dx
			if run.can_reach_pickup(door) and _landing_clear(run, door):
				return door
		return hub
	var fallback := Vector3.INF
	for ring in [distance, distance * 0.62, 3.8]:
		for i in 12:
			var p := origin + Vector3.RIGHT.rotated(Vector3.UP, angle + i * TAU / 12.0) * float(ring)
			if run.map_id == "city" and (not run.Avenue.inside(p, 0.8) or not run.Avenue.clear(origin, p)):
				continue
			if p.distance_squared_to(avoid) > 16.0 and run.can_reach_pickup(p):
				if not for_landing or _landing_clear(run, p):
					return p
				if not fallback.is_finite():
					fallback = p
	if fallback.is_finite():
		return fallback
	if run.map_id == "city":
		return Vector3.INF if avoid.is_finite() else Vector3.ZERO
	# In a pocket that has no straight exit, use the occupied, walkable cell.
	# An optional SOS must never compete with the boarding interaction.
	return origin if not avoid.is_finite() or origin.distance_to(avoid) > 4.0 else Vector3.INF


func _task_site(run: Node) -> void:
	target = _site(run, 12.0 if not _second else 8.0)
	_marker.position = target
	_tag.text = TITLES[tasks[completed]]
	if _second:
		_tag.text = "SIĞINAK" if tasks[completed] == Job.MEDICAL else "İŞARET II"


func _complete_job(run: Node) -> void:
	completed += 1
	_second = false
	_calibration = 0.0
	run.score += 350
	run.player.hp = mini(100, run.player.hp + 10)
	_pressure(run, completed + 1)
	if completed < tasks.size():
		_task_site(run)
		return
	phase = Phase.DEFEND
	landing = _site(run, 7.0, Vector3.INF, true)
	if run.map_id == "grove":
		# Keep the entire landing footprint clear even if all sampled sites fail.
		landing.x = clampf(landing.x, -32.0, 32.0)
		landing.z = clampf(landing.z, 3.5, 14.0)
	elif run.map_id == "frost":
		# Centre the skids on the walkway and line up the tail with the battlements.
		landing.z = -CRAFT_OFFSET.z
		_landing_yaw = PI * 0.5
	elif run.map_id in ["citadel", "oasis"]:
		_landing_yaw = PI * 0.5
	elif run.map_id == "tower":
		# Keep the door on the inner side and the long axis tangent to the rail.
		var out := landing.normalized()
		_landing_yaw = atan2(out.x, out.z) + PI * 0.5
		_craft_offset = out * TOWER_DOOR + Vector3.UP * CRAFT_OFFSET.y
		_approach = out * 21.0 + Vector3.UP * 11.0
	target = landing
	_marker.position = landing
	_tag.text = "İNİŞ ALANI"
	_zone.position = landing + Vector3.UP * 0.075 if run.map_id in ["tower", "glacier", "city"] else landing
	_zone.show()
	run.power_ups.begin_stage()
	run.second_wind_used = false
	_banner(run, "90 SANİYE", "Yeşil çemberde kal  ·  Helikopter yolda")


func _together() -> bool:
	return _squad == null or not _squad.active or _squad.together(landing, 3.5)


func _near(run: Node, point: Vector3) -> bool:
	return (point.is_finite() and run.player.position.distance_squared_to(point) <= REACH * REACH
			and (run.map_id != "glacier" or run.Glacier.clear(run.player.position, point))
			and (run.map_id != "city" or run.Avenue.clear(run.player.position, point)))


func interact(run: Node) -> bool:
	if run.ended or run.player.hp <= 0:
		return false
	if phase == Phase.TASK and _near(run, target):
		var job := tasks[completed]
		if job == Job.ANTENNA:
			if _calibration <= 0.0:
				_calibration = 4.0
		elif job in [Job.MEDICAL, Job.SIGNAL] and not _second:
			_second = true
			_task_site(run)
		else:
			_complete_job(run)
		return true
	if phase == Phase.BOARD:
		if _near(run, landing):
			if _together():
				run.score += 1000
				run._finish(true)
			return true
		if not rescued and _near(run, sos):
			phase = Phase.RESCUE
			target = sos
			_rescue_left = RESCUE_TIME
			_pressure(run, 6)
			_banner(run, "SOS ALINDI", "12 saniye boyunca sığınağı koru", AMBER)
			return true
	return false


func advance(run: Node, delta: float) -> void:
	if run.ended or run.player.hp <= 0:
		return
	_t += delta
	run.wave_clock += delta
	_tag.position.y = 1.65 + 0.07 * sin(_t * 3.0)
	if phase == Phase.TASK:
		if (_calibration > 0.0 and run.player.position.distance_to(target) <= 3.0
				and (run.map_id != "city" or run.Avenue.clear(run.player.position, target))):
			_calibration -= delta
			if _calibration <= 0.00001:
				_complete_job(run)
	elif phase == Phase.DEFEND:
		if run.player.position.distance_to(landing) <= _hold_radius:
			remaining = maxf(0.0, remaining - delta)
			if run.wave == 4 and remaining <= 45.0:
				_pressure(run, 5)
				run.power_ups.begin_stage()
			if remaining <= 0.00001:
				remaining = 0.0
				phase = Phase.BOARD
				_zone.hide()
				_tag.text = "TAHLİYE"
				sos = _site(run, 9.5, landing)
				if sos.is_finite():
					_sos_marker.position = sos
					_sos_marker.show()
					_banner(run, "HELİKOPTER İNDİ", "Hemen ayrıl veya sarı SOS işaretine git")
				else:
					_banner(run, "HELİKOPTER İNDİ", "İniş alanına dön")
	elif (phase == Phase.RESCUE and run.player.position.distance_to(sos) <= 3.5
			and (run.map_id != "city" or run.Avenue.clear(run.player.position, sos))):
		_rescue_left -= delta
		if _rescue_left <= 0.00001:
			phase = Phase.BOARD
			rescued = true
			run.score += 1500
			_sos_marker.hide()
			target = landing
			_banner(run, "SIĞINAK GÜVENDE", "+1500 puan  ·  Helikoptere dön")
	if remaining < AIRLIFT:
		_fly(delta)
	# Pressure is continuous and capped. A lead player can leave without clearing mobs.
	_next_spawn -= delta
	if _next_spawn <= 0.0:
		var team: bool = _squad != null and _squad.active
		var cap := mini(run.LIVE_LIMIT, (16 if phase == Phase.TASK else 36) + (12 if team else 0))
		if run.enemies.size() < cap:
			run._spawn_enemy()
		_next_spawn = [0.0, 2.0, 1.6, 1.32, 1.07, 0.77, 0.58][run.wave] * (0.76 if team else 1.0)
	if phase == Phase.DEFEND:
		_pack_delay -= delta
		if _pack_delay <= 0.0:
			run._spawn_pack()
			_pack_delay = 24.0


func update_hud(run: Node) -> void:
	if not is_instance_valid(_marker):
		return
	var distance: float = run.player.position.distance_to(target)
	var bearing := 0.0
	var turn := Vector3.INF
	if run.map_id == "tower":
		bearing = run.player.position.signed_angle_to(target, Vector3.UP)
		if absf(bearing) > 1.08:
			distance = absf(bearing) * TOWER_LANE
	elif run.map_id == "glacier" and not run.Glacier.clear(run.player.position, target):
		turn = run.Glacier.waypoint(run.player.position, target)
		distance = run.Glacier.distance(run.player.position, target)
	elif run.map_id == "city" and not run.Avenue.clear(run.player.position, target):
		turn = run.Avenue.waypoint(run.player.position, target)
		distance = run.player.position.distance_to(turn) + turn.distance_to(target)
	var key := "A / Çarpı" if run.using_pad else "F"
	if not run.using_pad and InputMap.has_action(&"interact"):
		for event in InputMap.action_get_events(&"interact"):
			if event is InputEventKey:
				key = OS.get_keycode_string(event.physical_keycode if event.physical_keycode else event.keycode)
				break
	var message := ""
	var title := "SON TAHLİYE"
	if phase == Phase.TASK:
		title = "GÖREV  %d / 3" % (completed + 1)
		message = SECOND[tasks[completed]] if _second else ACTIONS[tasks[completed]]
		if _calibration > 0.0:
			message = ("Rölenin yanında kal" if distance <= 3.0 and not turn.is_finite() else "Röleye dön") + "  ·  %d sn" % ceili(_calibration)
		elif distance <= REACH and _near(run, target):
			message = "[%s]  " % key + message
	elif phase == Phase.DEFEND:
		title = "TAHLİYE  ·  %02d:%02d" % [floori(ceili(remaining) / 60.0), ceili(remaining) % 60]
		message = "Yeşil çemberi koru" if distance <= _hold_radius else "Çembere dön  ·  Sayaç durdu"
	elif phase == Phase.RESCUE:
		title = "SOS  ·  %d sn" % ceili(_rescue_left)
		message = "Sığınağı koru" if distance <= 3.5 and not turn.is_finite() else "SOS noktasına dön  ·  Sayaç durdu"
	else:
		if _near(run, sos) and not rescued:
			message = "[%s]  Sığınağı koru  ·  12 sn  ·  +1500" % key
		elif distance <= REACH:
			message = "[%s]  Helikoptere bin" % key if _together() else "Tüm ekibi iniş alanında topla"
			if not rescued and sos.is_finite():
				message += "   /   Sarı SOS isteğe bağlı"
		else:
			message = "Helikoptere dön" if rescued or not sos.is_finite() else "Tahliyeye dön veya sarı SOS’a git"
	if distance > REACH and (phase != Phase.BOARD or not _near(run, sos) or rescued):
		message += "  ·  %d m" % ceili(distance)
	run.goal_hud.text = message
	run.goal_hud.modulate.a = 1.0
	run.wave_hud.text = title
	run.counter_hud.text = "%d / 3 HEDEF   ·   %d ENFEKTE" % [completed, run._living_threats()]
	# Reuse the game's existing HUD arrow, even in a crowded endless map.
	var size: Vector2 = run.get_viewport().get_visible_rect().size
	var screen: Vector2 = run.camera.unproject_position(target + Vector3.UP)
	var offset := screen - size * 0.5
	if absf(bearing) > 1.08:
		offset = Vector2(signf(bearing) * size.x, 0.0)
	elif turn.is_finite():
		# Lead around the mountain even when the marker itself is on screen.
		var origin: Vector2 = run.camera.unproject_position(run.player.position)
		var next: Vector2 = run.camera.unproject_position(turn)
		offset = origin.direction_to(next) * size.length()
	var safe := (size * 0.5 - Vector2(36, 105)).max(Vector2.ONE)
	var k := maxf(absf(offset.x) / safe.x, absf(offset.y) / safe.y)
	run.hunt_arrow.visible = k > 1.0
	if k > 1.0:
		run.hunt_arrow.position = size * 0.5 + offset / k
		run.hunt_arrow.rotation = offset.angle()
		run.hunt_arrow.color = AMBER if phase == Phase.RESCUE else TEAL


func _label(run: Node, parent: Node3D, caption: String, tint: Color) -> Label3D:
	var label: Label3D = run._world_label(parent, caption, 1.65, tint)
	label.no_depth_test = true
	label.pixel_size = 0.0085
	label.outline_size = 12
	return label


func _ring_model(run: Node, parent: Node3D, radius: float, tint: Color) -> Node3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - 0.05
	mesh.outer_radius = radius + 0.05
	mesh.rings = 64
	mesh.ring_segments = 6
	var ring: MeshInstance3D = run._mesh(parent, mesh, Vector3.UP * 0.075, Vector3.ONE, run._material(tint, true))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring


func _beacon(run: Node, tint: Color) -> Node3D:
	var root := Node3D.new()
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_scene.add_child(root)
	_ring_model(run, root, REACH, tint)
	run._mesh(root, run.box_geometry, Vector3.UP * 0.25, Vector3(0.86, 0.48, 0.56), run._material(Color("#28404b")))
	run._mesh(root, run.box_geometry, Vector3.UP * 0.53, Vector3(0.91, 0.09, 0.61), run._material(tint, true))
	run._mesh(root, run.box_geometry, Vector3(0.33, 0.87, 0.14), Vector3(0.05, 0.7, 0.05), run._material(tint, true))
	return root


func _aircraft(run: Node) -> void:
	helicopter = Node3D.new()
	helicopter.name = "Kurtarma helikopteri"
	_scene.add_child(helicopter)
	helicopter.hide()
	var paint: StandardMaterial3D = run._material(Color("#d87327"))
	var dark: StandardMaterial3D = run._material(Color("#182833"))
	var glass: StandardMaterial3D = run._material(Color("#1b3a49"))
	var white: StandardMaterial3D = run._material(Color("#e1e2d6"))
	var box: BoxMesh = run.box_geometry
	var oval := SphereMesh.new()
	oval.radial_segments = 18
	oval.rings = 9
	run._mesh(helicopter, oval, Vector3(0, 1.28, -0.05), Vector3(2.12, 1.92, 4.15), paint)
	run._mesh(helicopter, oval, Vector3(0, 1.48, -1.04), Vector3(2.0, 1.44, 2.30), glass)
	run._mesh(helicopter, oval, Vector3(0, 1.04, -1.23), Vector3(1.90, 0.83, 2.08), paint)
	run._mesh(helicopter, oval, Vector3(0, 0.65, -0.43), Vector3(1.8, 0.67, 2.90), dark)
	run._mesh(helicopter, box, Vector3(0, 1.76, -2.09), Vector3(0.08, 0.81, 0.12), dark).rotation.x = 0.49
	run._mesh(helicopter, box, Vector3(0, 2.06, 0.25), Vector3(1.14, 0.42, 1.74), white)
	run._mesh(helicopter, box, Vector3(0, 1.52, 2.84), Vector3(0.36, 0.44, 4.26), paint).rotation.x = -0.09
	run._mesh(helicopter, box, Vector3(0, 2.0, 4.77), Vector3(0.13, 1.63, 0.58), white).rotation.x = 0.27
	run._mesh(helicopter, box, Vector3(0, 1.7, 4.05), Vector3(2.1, 0.08, 0.5), paint)
	for sign_x in [-1.0, 1.0]:
		var x := float(sign_x)
		run._mesh(helicopter, box, Vector3(x * 0.98, 1.25, 0.2), Vector3(0.10, 1.03, 0.94), dark)
		run._mesh(helicopter, box, Vector3(x * 1.045, 1.26, 0.68), Vector3(0.06, 1.13, 0.08), white)
		run._mesh(helicopter, box, Vector3(x * 1.045, 1.26, -0.32), Vector3(0.06, 1.13, 0.08), paint)
		run._mesh(helicopter, box, Vector3(x * 1.02, 0.70, 0.18), Vector3(0.27, 0.08, 1.11), white)
		run._mesh(helicopter, box, Vector3(x * 0.97, 1.59, -1.04), Vector3(0.09, 0.87, 0.07), dark).rotation.x = 0.25
		run._mesh(helicopter, oval, Vector3(x * 0.50, 2.03, 0.46), Vector3(0.56, 0.57, 1.86), dark)
		run._mesh(helicopter, oval, Vector3(x * 0.50, 2.05, 0.08), Vector3(0.60, 0.56, 1.22), paint)
		run._mesh(helicopter, box, Vector3(x * 0.93, 0.12, 0), Vector3(0.10, 0.11, 3.35), dark)
		run._mesh(helicopter, box, Vector3(x * 0.93, 0.21, -1.82), Vector3(0.10, 0.11, 0.45), dark).rotation.x = 0.45
		for z in [-0.72, 0.72]:
			run._mesh(helicopter, box, Vector3(x * 0.78, 0.43, z), Vector3(0.09, 0.78, 0.09), dark).rotation.z = x * 0.4
	for z in [2.65, 3.1]:
		run._mesh(helicopter, box, Vector3(0, 1.52 + (z - 2.84) * 0.09, z), Vector3(0.39, 0.47, 0.20), white).rotation.x = -0.09
	_rotor = Node3D.new()
	helicopter.add_child(_rotor)
	_rotor.position.y = 2.64
	run._mesh(helicopter, box, Vector3.UP * 2.42, Vector3(0.17, 0.48, 0.17), dark)
	for i in 2:
		run._mesh(_rotor, box, Vector3.ZERO, Vector3(8.88, 0.05, 0.14), dark).rotation.y = i * PI * 0.5
	_tail_rotor = Node3D.new()
	helicopter.add_child(_tail_rotor)
	_tail_rotor.position = Vector3(-0.21, 2.06, 4.78)
	run._mesh(_tail_rotor, box, Vector3.ZERO, Vector3(0.07, 1.48, 0.13), dark)
	_lamp = run._mesh(helicopter, oval, Vector3(0, 2.86, 4.97), Vector3.ONE * 0.21, run._material(Color("#ff5034"), true))


func _fly(delta: float) -> void:
	var t := 1.0 - clampf(remaining / AIRLIFT, 0.0, 1.0)
	var drift := (1.0 - t) * (1.0 - t)
	helicopter.position = landing + _craft_offset + _approach * drift
	helicopter.rotation = Vector3(-0.12 * drift, _landing_yaw + 0.32 * drift, 0.13 * drift)
	if not helicopter.visible:
		helicopter.show()
		helicopter.reset_physics_interpolation()
	_rotor.rotate_y(15.0 * delta)
	_tail_rotor.rotate_x(24.0 * delta)
	_lamp.visible = fmod(_t, 1.1) < 0.28
