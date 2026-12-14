extends RefCounted
## Short environmental passes. No world lighting, time, control or collision changes.
## One reusable particle draw, one voice and, in the harbor, one projected cargo silhouette.
const PASS_TIME := 4.8
const TRAIL_TIME := 1.1
const SPAN := 23.0
# particle count, billboard dimensions, color, height, vertical drift
const GUSTS := {
	"grove": [56, Vector2(0.10, 0.055), Color(1.0, 0.94, 0.64, 0.68), 1.5, 0.08],
	"frost": [94, Vector2(0.21, 0.06), Color(0.91, 0.96, 1.0, 0.72), 2.4, -0.80],
	"classic": [48, Vector2(0.19, 0.085), Color(0.88, 0.81, 0.60, 0.67), 1.5, -0.30],
	"harbor": [14, Vector2(2.6, 0.8), Color(0.78, 0.74, 0.65, 0.15), 0.38, 0.1],
	"dust": [29, Vector2(4.2, 1.6), Color(0.94, 0.75, 0.46, 0.19), 0.78, 0.22],
	"canyon": [33, Vector2(4.6, 1.4), Color(0.98, 0.51, 0.28, 0.21), 0.88, 0.24],
	"snow": [160, Vector2(0.36, 0.08), Color(0.90, 0.96, 1.00, 0.92), 2.5, -0.85],
	"forest": [66, Vector2(0.19, 0.08), Color(1.00, 0.40, 0.09, 0.96), 1.1, 0.88],
	"olive": [64, Vector2(0.21, 0.09), Color(0.86, 0.87, 0.46, 0.92), 1.8, 0.08],
}

var rig: Node3D
var gust: GPUParticles3D
var motor: AudioStreamPlayer
var shadow: MultiMeshInstance3D
var shadow_ink: StandardMaterial3D
var rng := RandomNumberGenerator.new()
var wait := 0.0
var elapsed := -1.0
var center := Vector3.ZERO
var across := Vector3.RIGHT
static var _loops := {}


func setup(run, enabled := true) -> void:
	if is_instance_valid(rig):
		motor.stop()
		rig.hide()
		rig.queue_free()
	rig = null
	gust = null
	motor = null
	shadow = null
	shadow_ink = null
	elapsed = -1.0
	if not enabled or run.mode != "survival" or not GUSTS.has(run.map_id):
		return
	var id: String = run.map_id
	# Own random stream, so enabling weather cannot change loot, terrain or spawns.
	rng.seed = hash([id, run.world.seed_value if run.world != null else 0, 913])
	wait = rng.randf_range(8.0, 13.0)
	rig = Node3D.new()
	rig.name = "Field event"
	rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	rig.hide()
	run.add_child(rig)
	gust = _gust(id)
	rig.add_child(gust)
	if id == "harbor":
		shadow = _cargo()
		rig.add_child(shadow)
	motor = AudioStreamPlayer.new()
	motor.stream = _sound(id == "harbor")
	motor.volume_db = -65.0
	rig.add_child(motor)


func advance(run, delta: float) -> void:
	if not is_instance_valid(rig):
		return
	if run.ended:
		if elapsed >= 0.0:
			clear()
		return
	if elapsed < 0.0:
		wait -= delta
		if wait > 0.0:
			return
		delta = -wait
		elapsed = 0.0
		center = run.player.global_position
		center.y = 0.0
		across = run.camera.global_basis.x.slide(Vector3.UP).normalized()
		rig.global_position = center - across * SPAN
		rig.rotation.y = atan2(-across.z, across.x)
		rig.show()
		gust.emitting = true
		gust.restart()
		motor.volume_db = -65.0
		motor.play()
	elapsed += delta
	if elapsed >= PASS_TIME:
		clear()
		return
	var progress := elapsed / PASS_TIME
	rig.global_position = center + across * lerpf(-SPAN, SPAN, progress)
	if shadow != null:
		shadow.rotation.y = 0.55 + sin(elapsed * 2.7) * 0.085
		shadow_ink.albedo_color.a = 0.33 * smoothstep(0.0, 0.18, progress) * (1.0 - smoothstep(0.82, 1.0, progress))
	if elapsed >= PASS_TIME - TRAIL_TIME and gust.emitting:
		gust.emitting = false
	var level := smoothstep(0.0, 0.35, progress) * (1.0 - smoothstep(0.57, 1.0, progress))
	motor.volume_db = (-15.0 if shadow != null else -17.0) + linear_to_db(maxf(level, 0.001))
	motor.pitch_scale = 1.12 - progress * 0.27


func clear() -> void:
	if not is_instance_valid(rig):
		return
	elapsed = -1.0
	wait = rng.randf_range(31.0, 52.0)
	rig.hide()
	gust.emitting = false
	motor.stop()


func _gust(id: String) -> GPUParticles3D:
	var spec: Array = GUSTS[id]
	var particles := GPUParticles3D.new()
	particles.emitting = false
	particles.amount = int(spec[0])
	particles.lifetime = TRAIL_TIME
	particles.fixed_fps = 30
	particles.local_coords = false
	particles.visibility_aabb = AABB(Vector3(-24, -5, -22), Vector3(48, 12, 44))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.position.y = float(spec[3])
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = Vector3(2.8, minf(float(spec[3]) * 0.75, 1.4), 15.0)
	motion.direction = Vector3.RIGHT
	motion.gravity = Vector3(0, float(spec[4]) * 2.0, 0)
	motion.spread = 8.0
	motion.initial_velocity_min = 4.0
	motion.initial_velocity_max = 8.5
	motion.scale_min = 0.55
	motion.scale_max = 1.5
	if id == "olive" or id == "classic":
		motion.angular_velocity_min = -240.0
		motion.angular_velocity_max = 240.0
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0, 0.2, 0.55, 1])
	fade.colors = PackedColorArray([Color(1,1,1,0), Color.WHITE, Color.WHITE, Color(1,1,1,0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	motion.color_ramp = ramp
	particles.process_material = motion
	var surface := StandardMaterial3D.new()
	surface.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	surface.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	surface.vertex_color_use_as_albedo = true
	surface.albedo_color = spec[2]
	surface.albedo_texture = _edge(false)
	if id == "forest":
		surface.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var quad := QuadMesh.new()
	quad.size = spec[1]
	quad.material = surface
	particles.draw_pass_1 = quad
	return particles


func _edge(square: bool) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.83 if square else 0.18, 1.0])
	gradient.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1,1,1,0)])
	var ramp := GradientTexture2D.new()
	ramp.gradient = gradient
	ramp.width = 64
	ramp.height = 64
	ramp.fill = GradientTexture2D.FILL_SQUARE if square else GradientTexture2D.FILL_RADIAL
	ramp.fill_from = Vector2(0.5, 0.5)
	ramp.fill_to = Vector2(1, 0.5)
	return ramp


func _cargo() -> MultiMeshInstance3D:
	var ink := StandardMaterial3D.new()
	shadow_ink = ink
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.albedo_color = Color(0.035, 0.05, 0.065, 0.33)
	ink.albedo_texture = _edge(true)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.material = ink
	var assembly := MultiMesh.new()
	assembly.transform_format = MultiMesh.TRANSFORM_3D
	assembly.mesh = plane
	assembly.instance_count = 3
	assembly.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3(8.6, 1, 3.45)), Vector3.ZERO))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var cable := Basis(Vector3.UP, -side * 0.47).scaled_local(Vector3(0.115, 1.0, 6.6))
		assembly.set_instance_transform(1 + i, Transform3D(cable, Vector3(1.7 * side, 0, 4.2)))
	var draw := MultiMeshInstance3D.new()
	draw.multimesh = assembly
	draw.position.y = 0.036
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return draw


static func _sound(hoist: bool) -> AudioStreamWAV:
	if _loops.has(hoist):
		return _loops[hoist]
	const RATE := 12000
	var noise := RandomNumberGenerator.new()
	noise.seed = 134
	var data := PackedByteArray()
	data.resize(RATE * 2)
	var low := 0.0
	var deep := 0.0
	for i in RATE:
		var p := float(i) / RATE
		low = lerpf(low, noise.randf_range(-1, 1), 0.17)
		deep = lerpf(deep, low, 0.04)
		var sample := low * 0.6 + deep * 2.1
		if hoist:
			sample = deep + sin(TAU * 83 * p) * 0.22 + sin(TAU * 249 * p) * 0.06
			sample += 0.2 * low * pow(0.5 + 0.5 * sin(TAU * 7 * p), 4.0)
		sample *= minf(1.0, minf(p, 1.0 - p) * 120.0)
		data.encode_s16(i * 2, clampi(roundi(sample * 24000), -32767, 32767))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
	clip.loop_end = RATE
	clip.data = data
	_loops[hoist] = clip
	return clip
