extends RefCounted
## One scheduled walker becomes the wave leader. No extra timer, queue or win
## condition: ordinary enemy accounting, death, scoring and Second Pulse still apply.

const Survival := preload("res://game/survival.gd")
enum Role { SCREAMER, HEAVY, MOTHER, STALKER, ALPHA, COLLECTOR }
enum Phase { PURSUIT, WARNING, RECOVERY }

# Name, move, encounter hint, color, size, health in walker units, pace.
const ROLES := [
	["ÇIĞLIKÇI", "ÇIĞLIK", "Yakındaki sürüyü hızlandırır", Color("#ff915a"), 1.50, 12, 0.94],
	["EZİCİ", "SARSINTI", "Çemberin dışına çık", Color("#ffcb5a"), 2.05, 20, 0.66],
	["ANAÇ", "KULUÇKA", "Küçük enfekteleri çağırır", Color("#caf464"), 1.75, 21, 0.78],
	["İZCİ", "SIÇRAMA", "İşaretli yere geçer", Color("#75efff"), 1.38, 18, 1.08],
	["ALFA", "ULUMA", "Hayvan sürüsünü toplar", Color("#d3a3ff"), 1.63, 25, 0.88],
	["TOPLAYICI", "EMİLİM", "Düşenlerden güç alır. Çemberden çık", Color("#ff6d83"), 2.08, 36, 0.71],
]
# Local mutations affect the whole encounter, even before the first special.
# Title, area multiplier, recovery seconds, movement multiplier.
const TERRAIN := {
	"grove": ["HARABE", 1.0, 3.9, 1.0],
	"frost": ["SUR", 0.85, 4.0, 0.98],
	"citadel": ["TAÇ KAPISI", 0.97, 4.0, 1.0],
	"oasis": ["GÜNEŞ VAHASI", 0.92, 3.9, 1.0],
	"tower": ["ZİRVE KULESİ", 0.90, 4.0, 1.0],
	"glacier": ["BUZUL GEÇİDİ", 0.85, 4.0, 1.0],
}
const ARRIVAL := 15.0
const WINDUP := 1.35
const REACH := [10.0, 3.8, 2.3, 1.35, 9.0, 2.65]

var enabled := true
var target: Node3D
var role := -1
var phase := Phase.PURSUIT
var max_hp := 0
var _ready := false
var _wave := 0
var _terrain: Array
var _title := ""
var _ink: Color
var _left := 0.0
var _cue: Node3D
var _rim: MeshInstance3D
var _timer: MeshInstance3D
var _tag: Label3D
var _crest: Node3D
var _growth: BoneAttachment3D
var _shell: StandardMaterial3D
var _readout := ""
var _blessed: Array[Dictionary] = []
var _drained := {}
var _casts := 0
var _enraged := false


func setup(run) -> void:
	_disarm()
	_ready = run.mode == "survival"
	_wave = 0
	_terrain = TERRAIN.get(run.map_id, TERRAIN.grove)


func spawn_if_due(run) -> bool:
	if not enabled or not _ready or run.mode != "survival" or run.ended:
		return false
	if run.wave % 5 != 0 or run.wave <= 0 or run.wave > 30 or run.wave == _wave:
		return false
	if run.wave_clock < ARRIVAL or run.enemies.size() >= run.LIVE_LIMIT or run.wave_spawned >= run.wave_quota:
		return false
	_disarm()
	_wave = run.wave
	role = floori(_wave / 5.0) - 1
	var profile: Array = ROLES[role]
	_title = "%s  /  %s" % [_terrain[0], profile[0]]
	_ink = profile[3]
	var actor = run._create_fighter(false, false, role % 3)
	actor.position = run._offscreen_point()
	var direction: Vector3 = run.player.position - actor.position
	if run.map_id == "glacier":
		direction = run.Glacier.waypoint(actor.position, run.player.position) - actor.position
	actor.rotation.y = atan2(-direction.x, -direction.z)
	actor.pose_phase = run.wave_spawned % 12
	actor.giant = true # No instant defeats or duplicate boss from Second Pulse.
	actor.bulk = float(profile[4])
	actor.scale = Vector3.ONE * actor.bulk
	if run.map_id == "glacier":
		actor.reset_physics_interpolation()
	actor.pace = float(profile[6]) * float(_terrain[3])
	max_hp = run._walker_health() * int(profile[5])
	if run.squad.active:
		max_hp = roundi(max_hp * (1.0 + 0.36 * (run.squad.members.size() - 1)))
	actor.hp = max_hp
	if is_instance_valid(actor.zombie_rig):
		actor.zombie_rig.gait_style = role % 5
		_carapace(actor.zombie_rig.skeleton)
	run.enemies.append(actor)
	run.wave_spawned += 1
	target = actor
	phase = Phase.PURSUIT
	_left = 1.4
	_casts = 0
	_enraged = false
	_readout = ""
	_tag = run._world_label(actor, "", 2.46, _ink)
	_tag.name = "LeaderName"
	_tag.pixel_size = 0.011 / actor.bulk
	_tag.font_size = 34
	_tag.no_depth_test = true
	_crest = Node3D.new()
	actor.add_child(_crest)
	_circle(_crest, _ink, 0.74, 0.055)
	if role == Role.COLLECTOR:
		_circle(_crest, _ink.lightened(0.38), 0.96, 0.04)
		for i in 3:
			run._ring(run.player.position, _ink, 1.5 + i * 1.8, 0.6 + i * 0.35, 0.55)
	_cue = Node3D.new()
	_cue.name = "LeaderWarning"
	_cue.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	run.add_child(_cue)
	_cue.hide()
	_rim = _circle(_cue, _ink, 1.0, 0.045)
	_timer = _circle(_cue, _ink.lightened(0.52), 1.0, 0.025)
	_label()
	if is_instance_valid(run.hud_fx):
		run.hud_fx.wave_banner("SON LİDER  ·  TOPLAYICI" if role == Role.COLLECTOR else _title, profile[2], _ink)
	return true


# A single rigid surface on the upper spine: vocal sacs, armor, eggs,
# paired fins, a narrow mane or a full fan. It follows the live mocap pose.
func _carapace(skeleton: Skeleton3D) -> void:
	if not is_instance_valid(skeleton) or skeleton.find_bone("Spine2") < 0:
		return
	_growth = BoneAttachment3D.new()
	_growth.name = "LeaderGrowth"
	skeleton.add_child(_growth)
	_growth.bone_name = "Spine2"
	var bulb := SphereMesh.new()
	bulb.radial_segments = 10
	bulb.rings = 5
	var spike := CylinderMesh.new()
	spike.radial_segments = 8
	spike.rings = 1
	spike.top_radius = 0.015
	spike.bottom_radius = 0.5
	spike.height = 1.0
	var surface := SurfaceTool.new()
	var lobes: int = [2, 3, 5, 2, 5, 9][role]
	for i in lobes:
		var t := 2.0 * float(i) / (lobes - 1) - 1.0
		var shape: Mesh = bulb
		var center := Vector3(t * 0.18, 0.12, -0.13)
		var size := Vector3(0.23, 0.27, 0.22)
		var angle := Vector3(-0.48, 0.0, -t * 0.52)
		match role:
			Role.HEAVY:
				size = Vector3(0.34, 0.25, 0.39)
				center.x *= 1.32
			Role.MOTHER:
				center.y += 0.12 * (i % 2)
				center.z -= 0.09 * (1 - i % 2)
				size = Vector3(0.19, 0.23, 0.18)
			Role.STALKER, Role.ALPHA, Role.COLLECTOR:
				shape = spike
				size = Vector3(0.14, 0.49 - absf(t) * 0.11, 0.15)
				center.y += 0.08
				center.z -= 0.07
				if role == Role.STALKER:
					size.y = 0.53
					angle.z = -t * 0.86
				elif role == Role.COLLECTOR:
					size.y = 0.58 - 0.13 * (i % 2)
					angle.z = -t * 1.31
					center.x *= 1.45
		var basis := Basis.from_euler(angle) * Basis.from_scale(size)
		surface.append_from(shape, 0, Transform3D(basis, center))
	_shell = StandardMaterial3D.new()
	_shell.albedo_color = _ink.darkened(0.5)
	_shell.roughness = 0.62
	_shell.emission_enabled = true
	_shell.emission = _ink
	_shell.emission_energy_multiplier = 0.14
	surface.set_material(_shell)
	var instance := MeshInstance3D.new()
	instance.mesh = surface.commit()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_growth.add_child(instance)


func _circle(parent: Node3D, color: Color, radius: float, width: float) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.outer_radius = radius
	mesh.inner_radius = radius - width
	mesh.rings = 48
	mesh.ring_segments = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	ring.mesh = mesh
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.07
	parent.add_child(ring)
	return ring


func _label() -> void:
	var percent := clampi(ceili(100.0 * target.hp / max_hp), 0, 100)
	var word: String = ROLES[role][1] if phase == Phase.WARNING else ROLES[role][0]
	if _enraged and phase == Phase.WARNING:
		word = "ÇÖKÜŞ"
	var value := "%s  ·  %d%%" % [word, percent]
	if value != _readout:
		_readout = value
		_tag.text = value
		_tag.modulate = Color.WHITE if phase == Phase.WARNING else _ink


func advance(run, delta: float) -> void:
	if role < 0:
		return
	if not is_instance_valid(target) or not enabled or run.ended or _wave != run.wave:
		_disarm()
		return
	_label()
	if delta <= 0.0 or run.paralysed.has(target):
		return
	if role == Role.COLLECTOR and not _enraged and target.hp <= max_hp * 0.5:
		_enraged = true
		target.pace *= 1.18
		run._show_feedback("Toplayıcı öfkelendi  ·  Çember genişliyor")
	_left -= delta
	if phase == Phase.WARNING:
		_timer.scale = _rim.scale * clampf(_left / WINDUP, 0.04, 1.0)
		if _shell:
			_shell.emission_energy_multiplier = 0.25 + 0.95 * (1.0 - _left / WINDUP)
		if _left <= 0:
			if _shell:
				_shell.emission_energy_multiplier = 0.14
			phase = Phase.RECOVERY
			_left = float(_terrain[2]) * (0.63 if _enraged else 1.0)
			_cue.hide()
			_resolve(run)
		return
	if _left > 0:
		return
	if phase == Phase.RECOVERY:
		_unrally()
		phase = Phase.PURSUIT
	# Only commit to a move in range. Telegraph the actual fixed location so
	# a dodge, freeze or interruption always behaves as the marker promises.
	var range_limit := 5.6 if role == Role.HEAVY else 12.0
	var hero: Node3D = run.squad.target(target.position) if run.squad.active else run.player
	if target.position.distance_squared_to(hero.position) > range_limit * range_limit or target.swing_time >= 0:
		_left = 0.15
		return
	var spot := target.position
	if role == Role.STALKER:
		spot = _flank(run)
		if not spot.is_finite():
			_left = 0.65
			return
	elif role == Role.COLLECTOR:
		spot = hero.position
	phase = Phase.WARNING
	_left = WINDUP
	_cue.position = spot
	var radius := float(REACH[role]) * float(_terrain[1]) * (1.24 if _enraged else 1.0)
	_rim.scale = Vector3(radius, 1.0, radius)
	_timer.scale = _rim.scale
	_cue.show()
	target.attack_cooldown = maxf(target.attack_cooldown, WINDUP + 0.25)
	target.stagger = maxf(target.stagger, WINDUP)
	_label()


func _flank(run) -> Vector3:
	var heading: Vector3 = (target.position - run.player.position).slide(Vector3.UP).normalized()
	if heading.is_zero_approx():
		heading = Vector3.FORWARD
	for i in 6:
		var turn := (PI * 0.53 + floori(i / 2.0) * 0.56) * (-1 if (i + _casts) % 2 else 1)
		var spot: Vector3 = run.player.position + heading.rotated(Vector3.UP, turn) * 4.8
		if run.map_id == "glacier" and (not run.Glacier.inside(spot, 0.85) or not run.Glacier.clear(target.position, spot)):
			continue
		if run.map_id == "tower" and not run.Tower.inside(spot, 0.85):
			continue
		if run.map_id in ["citadel", "oasis"] and not run.court.inside(spot, 0.85):
			continue
		if run.can_reach_pickup(spot) and (run.world == null or run.world.clear_at(spot, 0.65)):
			return spot
	if run.map_id == "tower":
		# Switch directions on the balcony without ever jumping into the shaft.
		var here: Vector3 = run.player.position.slide(Vector3.UP)
		var radius := clampf(here.length(), 11.6, 17.8)
		for side in [-1.0, 1.0]:
			var flank := here.normalized().rotated(Vector3.UP, float(side) * 4.8 / radius) * radius
			if run.Tower.inside(flank, 0.85) and run.can_reach_pickup(flank):
				return flank
	elif run.map_id in ["citadel", "oasis"]:
		# If the player is in a corner, give the stalker a clear inward target.
		var inward: Vector3 = run.court.center - run.player.position
		var fallback: Vector3 = run.player.position + inward.normalized() * 4.8
		if not inward.is_zero_approx() and run.court.inside(fallback, 0.85) and run.can_reach_pickup(fallback):
			return fallback
	return Vector3.INF


func _resolve(run) -> void:
	_casts += 1
	var at := _cue.position
	var radius := _rim.scale.x
	run._ring(at, _ink, radius, 0.42, 0.88)
	match role:
		Role.SCREAMER:
			for other in run.enemies:
				if other == target or other.giant or other.position.distance_squared_to(at) > radius * radius:
					continue
				_blessed.append({"unit": other, "field": &"pace", "before": other.pace})
				other.pace *= 1.45
				if _blessed.size() == 8:
					break
		Role.HEAVY:
			run.props.blast(at, radius * 0.75)
			run.landing_fx.impact(at)
			_strike(run, at, radius, 23)
		Role.MOTHER:
			_brood(run, at, radius)
		Role.STALKER:
			# Knockback during the warning can invalidate the original corridor.
			if run.map_id == "glacier" and (not run.Glacier.inside(at, 0.85) or not run.Glacier.clear(target.position, at)):
				return
			if run.world == null or run.world.clear_at(at, 0.65):
				run._ring(target.position, _ink, 1.4, 0.31)
				target.position = at
				target.reset_physics_interpolation()
				target.attack_cooldown = 0.65
				_strike(run, at, radius, 12)
		Role.ALPHA:
			# Bring forward one existing pack, never spawn past the animal cap.
			if run.packs_spawned < Survival.animal_packs(_wave) and run._spawn_pack():
				run.packs_spawned += 1
			for animal in run.creatures.living:
				_blessed.append({"unit": animal, "field": &"speed", "before": animal.speed})
				animal.speed *= 1.26
		Role.COLLECTOR:
			_absorb(run)
			_strike(run, at, radius, 22 if _enraged else 16)


func _strike(run, at: Vector3, radius: float, damage: int) -> void:
	if run.squad.active:
		run.squad.blast(run, at, radius, damage)
	if run.player.position.distance_squared_to(at) <= radius * radius:
		# The marker, not proximity to its caster, decides who is hit.
		run._damage_player(damage, true, null if run.squad.active else target)


func absorb_blast(actor) -> bool:
	if not is_instance_valid(target) or target != actor:
		return false
	actor.hp -= ceili(max_hp * 0.25)
	return actor.hp > 0


func _brood(run, at: Vector3, radius: float) -> void:
	# Move two future spawns forward. Never exceed either quota or live cap.
	var side: Vector3 = (run.player.position - at).cross(Vector3.UP).normalized()
	if side.is_zero_approx():
		side = Vector3.RIGHT
	for signum in [-1, 1]:
		if run.enemies.size() >= run.LIVE_LIMIT or run.wave_spawned >= run.wave_quota:
			break
		var spot: Vector3 = at + side * radius * signum
		if run.map_id == "glacier":
			# Reinforcements use the same two valley mouths as the wave, even
			# when the caller is pressed against a ridge or on the junction.
			spot = run._offscreen_point()
			if not run.Glacier.inside(spot):
				continue
		elif run.map_id == "tower" and not run.Tower.inside(spot, 0.4):
			var lane := clampf(at.length(), 11.2, 18.2)
			spot = at.normalized().rotated(Vector3.UP, radius * signum / lane) * lane
			if not run.Tower.inside(spot, 0.4):
				continue
		if run.map_id in ["citadel", "oasis"] and not run.court.inside(spot, 0.4):
			continue
		if spot.distance_squared_to(run.player.position) < 2.0 or (run.map_id != "glacier" and not run.can_reach_pickup(spot)):
			continue
		var child = run._create_fighter(false)
		child.position = spot
		child.bulk = 0.77
		child.scale = Vector3.ONE * child.bulk
		child.hp = ceili(run._walker_health() * 0.62)
		child.sprinter = true
		child.attack_cooldown = 0.75
		child.pose_phase = run.wave_spawned % 12
		if run.map_id == "glacier":
			var direction: Vector3 = run.Glacier.waypoint(spot, run.player.position) - spot
			child.rotation.y = atan2(-direction.x, -direction.z)
			child.reset_physics_interpolation()
		run.enemies.append(child)
		run.wave_spawned += 1


func _absorb(run) -> void:
	# Keep the actor and all death data intact for the second heartbeat.
	var count := 0
	for body in run.corpses:
		if not is_instance_valid(body) or body.is_queued_for_deletion() or _drained.has(body.get_instance_id()):
			continue
		var actor = body.get("_actor")
		if not is_instance_valid(actor) or target.position.distance_squared_to(actor.global_position) > 64.0:
			continue
		_drained[body.get_instance_id()] = true
		run._ring(actor.global_position, _ink, 1.1, 0.5)
		count += 1
		if count == 3:
			break
	if count:
		target.hp = mini(max_hp, target.hp + 26 * count)
		run._show_feedback("Toplayıcı  ·  %d bedenden güç aldı" % count)


func _unrally() -> void:
	for item in _blessed:
		if is_instance_valid(item.unit):
			item.unit.set(item.field, item.before)
	_blessed.clear()


func _disarm() -> void:
	_unrally()
	_drained.clear()
	for node in [_tag, _crest, _cue, _growth]:
		if is_instance_valid(node):
			node.hide()
			node.queue_free()
	_tag = null
	_crest = null
	_growth = null
	_shell = null
	_cue = null
	target = null
	role = -1
	phase = Phase.PURSUIT


func defeated(run, actor: Node3D) -> void:
	if not is_instance_valid(target) or target != actor:
		return
	var title: String = ROLES[role][0]
	_disarm()
	var bonus := 100 * _wave
	run.score += bonus
	run._show_feedback("%s yenildi  ·  +%d puan" % [title, bonus])
