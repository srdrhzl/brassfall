extends RefCounted

# A throw has a short-lived moving ring of individual pellets. The blast has
# already resolved before this ring starts. No homing, ricochets or piercing.
const COUNT := 48
const MAX_TRAILS := COUNT * 4
const FADE := 0.055
const MIN_SPEED := 26.
const MAX_SPEED := 52.
const JITTER := 0.22
const WALKER_PAD := 0.62
const CRAWLER_PAD := 1.45
const MIN_FLAT := 0.975 # Smaller than the horizontal component at the steepest pitch.
const Avenue := preload("res://game/avenue37.gd")
const Tower := preload("res://game/tower28.gd")

class Shard:
	var axis: Vector3
	var stop: float
	var speed: float
	var distance := 0.0
	var fade := FADE
	var contact: Dictionary
	var candidates := []

class Burst:
	var payload
	var radius: float
	var phase: float
	var shards: Array[Shard] = []
	var by_slot: Array[Shard] = []
	var sparks := 7
	var clock := 0.0

var bursts: Array[Burst] = []
var trails := MultiMesh.new()
var _sequence := -1
var _probes := []
var _clear_radius := 0.

func setup(parent: Node3D) -> void:
	# The central junction is clear of buildings, cars and the map boundary.
	# Use a conservative inscribed circle derived from the scenery itself.
	_clear_radius = minf(Avenue.END, Avenue.EDGE * sqrt(2.))
	var car_radius := Vector2(Avenue.WIDTH, Avenue.LENGTH).length()
	for data in Avenue.CARS:
		var at: Vector3 = data[0]
		_clear_radius = minf(_clear_radius, at.length() - car_radius)
	# One shared draw, included in the existing projectile warm-up.
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
varying float strength;
void vertex() { strength = INSTANCE_CUSTOM.r; }
void fragment() {
	float u = 1.0 - UV.y;
	float x = abs(UV.x * 2.0 - 1.0);
	float tip = smoothstep(0.84, 0.985, u);
	float core = 1.0 - smoothstep(0.03, 0.10 + u * 0.15 + tip * 0.19, x);
	float halo = pow(1.0 - x, 2.0);
	ALBEDO = vec3(1.5, 0.38, 0.055) * halo + vec3(1.9, 1.55, 0.88) * core * (1.0 + tip);
	ALPHA = strength * u * smoothstep(0.0, 0.015, 1.0 - u);
}"""
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = 4
	trails.transform_format = MultiMesh.TRANSFORM_3D
	trails.use_custom_data = true
	trails.mesh = QuadMesh.new()
	trails.instance_count = MAX_TRAILS
	trails.visible_instance_count = 0
	var batch := MultiMeshInstance3D.new()
	batch.name = "GrenadeFragments"
	batch.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.multimesh = trails
	batch.material_override = material
	parent.add_child(batch)

func burst(run, center: Vector3, radius: float, payload) -> void:
	var wave := Burst.new()
	_sequence -= 1 # Separate from the positive salvo IDs assigned to guns.
	payload.salvo = _sequence
	payload.shot_position = center + Vector3.UP * 0.18
	wave.payload = payload
	wave.radius = radius
	var rng := RandomNumberGenerator.new()
	rng.seed = 38173 - _sequence
	wave.phase = rng.randf() * TAU
	var open_city: bool = run.city and center.length() + radius * 3.0 < _clear_radius
	for i in COUNT:
		var shard := Shard.new()
		var yaw := wave.phase + (i + rng.randf_range(-JITTER, JITTER)) * TAU / COUNT
		shard.axis = Vector3(cos(yaw), rng.randf_range(0.073, 0.22), sin(yaw)).normalized()
		# Stratify arrival times across the full ring. A dense crowd at one
		# radius should not make all the expensive impacts land on one tick.
		var arrival := ((i * 19) % COUNT + rng.randf()) / COUNT
		shard.speed = 1.0 / lerpf(1.0 / MAX_SPEED, 1.0 / MIN_SPEED, arrival)
		shard.stop = radius * rng.randf_range(2.60, 3.0)
		if not open_city: _clip(run, payload.shot_position, shard)
		wave.shards.append(shard)
		wave.by_slot.append(shard)
	bursts.append(wave)

func _clip(run, start: Vector3, shard: Shard) -> void:
	# The city uses car footprints for blast cover. Clip at the same footprint
	# even when a rising streak would otherwise just skim over the hood.
	var end := start + shard.axis * shard.stop
	if run.city:
		var cover := Avenue.contact(start, Vector3(end.x, start.y, end.z))
		if not cover.is_empty():
			shard.stop = start.distance_to(cover.position) / shard.axis.slide(Vector3.UP).length()
			shard.contact = cover
			return
	elif run.tower and not Tower.clear(start, end):
		var lo := 0.0
		var hi := shard.stop
		for i in 12:
			var mid := (lo + hi) * 0.5
			if Tower.clear(start, start + shard.axis * mid): lo = mid
			else: hi = mid
		shard.stop = lo
		shard.contact = {"normal": -shard.axis, "surface": &"stone"}
		return
	else:
		shard.contact = run._surface_contact(start, shard.axis, shard.stop)
		if not shard.contact.is_empty():
			shard.stop = clampf((shard.contact.position - start).dot(shard.axis), 0., shard.stop)

func advance(run, delta: float) -> void:
	var shown := 0
	var forward: Vector3 = run.camera.global_basis.z
	var dt: float = delta * run.power_ups.projectile_time(40., false)
	for index in range(bursts.size() - 1, -1, -1):
		var wave := bursts[index]
		var origin: Vector3 = wave.payload.shot_position
		# Broad phase once per ring. Only test animated hit volumes for shards
		# whose swept segment reaches an actor during this tick.
		var back := (MIN_SPEED * MIN_FLAT) * wave.clock
		var front := MAX_SPEED * (wave.clock + dt)
		for enemy in run.enemies:
			var offset: Vector3 = (enemy.global_position - origin).slide(Vector3.UP)
			var d := offset.length()
			var pad: float = (CRAWLER_PAD if enemy.crawling else WALKER_PAD) * enemy.bulk
			if d + pad >= back and d - pad <= front:
				# Only the angular span of this body can be hit. Include the
				# entire jitter margin on both sides, wrapping at the seam.
				var slot := (atan2(offset.z, offset.x) - wave.phase) * COUNT / TAU
				var half_width := asin(pad / d) * COUNT / TAU + JITTER if d > pad else COUNT * 0.5
				var first := ceili(slot - half_width)
				for j in range(first, mini(first + COUNT, floori(slot + half_width) + 1)):
					var ray := wave.by_slot[posmod(j, COUNT)]
					# This sector can be blocked or already past the actor.
					if ray.distance >= ray.stop or d + pad < ray.distance * MIN_FLAT: continue
					if d - pad <= minf(ray.stop, ray.distance + ray.speed * dt):
						ray.candidates.append(enemy)
		wave.clock += dt
		for i in range(wave.shards.size() - 1, -1, -1):
			var shard := wave.shards[i]
			if shard.distance < shard.stop:
				_sweep(run, wave, shard, dt)
				shard.candidates.clear()
			else:
				shard.fade -= dt
			if shard.fade <= 0.0 or shard.stop <= 0.001:
				wave.shards.remove_at(i)
				continue
			if shown >= MAX_TRAILS: continue # Never discard gameplay for a VFX cap.
			var weight := shard.fade / FADE
			var length := minf(shard.distance, shard.speed * 0.054 * weight)
			var right := shard.axis.cross(forward).normalized()
			var axes := Basis(right * 0.145, shard.axis * length, right.cross(shard.axis))
			var midpoint := origin + shard.axis * (shard.distance - length * 0.5)
			trails.set_instance_transform(shown, Transform3D(axes, midpoint))
			trails.set_instance_custom_data(shown, Color(weight, 0., 0.))
			shown += 1
		for rig in _probes:
			if is_instance_valid(rig): rig.probing = false
		_probes.clear()
		if wave.shards.is_empty(): bursts.remove_at(index)
	trails.visible_instance_count = shown

func _sweep(run, wave: Burst, shard: Shard, dt: float) -> void:
	var shot = wave.payload
	var axis := shard.axis
	var start: Vector3 = shot.shot_position + axis * shard.distance
	var next := minf(shard.stop, shard.distance + shard.speed * dt)
	var step := next - shard.distance
	var target
	var region := 0
	for enemy in shard.candidates:
		# A previous pellet in this batch may have removed the target.
		if not is_instance_valid(enemy) or enemy.hp <= 0 or enemy.is_queued_for_deletion(): continue
		var offset: Vector3 = enemy.global_position - start
		var pad: float = (CRAWLER_PAD if enemy.crawling else WALKER_PAD) * enemy.bulk
		var along := clampf((offset.x * axis.x + offset.z * axis.z) / (1.0 - axis.y * axis.y), 0., step)
		if (offset - axis * along).slide(Vector3.UP).length_squared() > pad * pad: continue
		# Only sample rigs that actually intersect this tick's swept segment.
		# Reuse the animated joints if several fragments cross the same body.
		var rig = enemy.zombie_rig
		if is_instance_valid(rig) and not rig.probing:
			rig.begin_probe()
			_probes.append(rig)
		var hit: Vector3 = run._shot_interval(start, axis, enemy)
		if hit.x < step:
			target = enemy
			step = hit.x
			region = int(hit.z)
	var beast: Dictionary = run.creatures.ray_hit(start, axis, step) if run.creatures.alive_count() > 0 else {}
	if target == null and beast.is_empty():
		shard.distance = next
		if next >= shard.stop and not shard.contact.is_empty() and wave.sparks > 0:
			wave.sparks -= 1
			run.projectile_fx.surface_impact(start + axis * step, shard.contact.normal, shard.contact.surface, false, run.frost or run.tower or run.glacier or run.city or run.map_id == "citadel")
		return
	shard.distance += step if beast.is_empty() else float(beast.t)
	shard.stop = shard.distance
	shot.direction = axis
	shot.position = shot.shot_position + axis * shard.distance
	shot.power = lerpf(0.84, 0.31, clampf((shard.distance / wave.radius - 1.) * 0.5, 0., 1.))
	if not beast.is_empty():
		run._creature_shot(shot, beast)
	elif run.enemies.has(target):
		# A boss standing inside the core already paid the blast damage once.
		if target == run.boss19.target and (target.global_position - shot.shot_position).slide(Vector3.UP).length() <= wave.radius:
			return
		run._projectile_impact(shot, target, shot.position, region)

