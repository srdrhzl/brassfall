extends Node3D


signal floor_splash(at: Vector3)

const GROUND_SHADER := preload("res://game/blood_ground.gdshader")
const MAX_DROPLETS := 180
const MAX_STAINS := 128
const MAX_WOUNDS := 30
const FLOOR_Y := 0.022
const GRAVITY := 16.8
const SPLASH_COOLDOWN := 0.09
const FALL_ACCELERATION := Vector3.DOWN * GRAVITY
const STREAK_PATH := "res://addons/pd_gun_vfx/textures/XG_Streak.png"
const STREAK_SOURCE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D streak_mask : hint_default_white, filter_linear, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
	ALBEDO = tint.rgb * 1.65;
	ALPHA = texture(streak_mask, UV).r * tint.a;
}
"""


class Tracer extends Node3D:
	var glow: MeshInstance3D
	var core: MeshInstance3D
	var tip: MeshInstance3D
	var streak: MeshInstance3D
	var view: Camera3D
	var width: float

	func draw_segment(tail: Vector3, head: Vector3) -> void:
		var length := tail.distance_to(head)
		global_position = head
		if streak != null:
			streak.visible = length > 0.01
			if streak.visible:
				_draw_streak(tail, head, length)
			return
		glow.visible = length > 0.01
		core.visible = glow.visible
		if length <= 0.01:
			return
		var direction := (tail - head) / length
		var up := Vector3.FORWARD if absf(direction.y) > 0.985 else Vector3.UP
		look_at(tail, up)
		glow.position.z = -length * 0.5
		glow.scale = Vector3(width * 2.2, width * 2.2, length)
		core.position.z = -length * 0.5
		core.scale = Vector3(width, width, length)

	func _draw_streak(tail: Vector3, head: Vector3, length: float) -> void:
		# The bright end of XG_Streak is at the top of the quad.
		var axis := (head - tail) / length
		var view_normal := view.global_basis.z if is_instance_valid(view) else Vector3.BACK
		var lateral := axis.cross(view_normal)
		if lateral.length_squared() < 0.0001:
			var across := view.global_basis.x if is_instance_valid(view) else Vector3.RIGHT
			lateral = across.slide(axis)
		lateral = lateral.normalized()
		var basis := Basis(lateral * width, axis * length, lateral.cross(axis))
		streak.global_transform = Transform3D(basis, (tail + head) * 0.5)


class Droplet:
	var position: Vector3
	var velocity: Vector3
	var radius: float
	var color: Color
	var life := 2.3
	var leaves_stain: bool
	var primary: bool


class Stain:
	var pose: Transform3D
	var opacity: float
	var age := 0.0
	var life: float
	var seed: float
	var hardness: float
	var momentum: float


class Wound:
	var host: Node3D
	var mesh: MeshInstance3D
	var local_point: Vector3
	var time := 0.51


var random := RandomNumberGenerator.new()
var box := BoxMesh.new()
var bead := SphereMesh.new()
var streak_quad := QuadMesh.new()
var trail_glow: StandardMaterial3D
var trail_core: StandardMaterial3D
var pellet_core: StandardMaterial3D
var streak_core: ShaderMaterial
var streak_pellet: ShaderMaterial
var wound_material: StandardMaterial3D
var camera: Camera3D
var ground_surface: StringName = &"earth"
var droplets: Array[Droplet] = []
var stains: Array[Stain] = []
var wounds: Array[Wound] = []
var droplet_batch: MultiMesh
var stain_batch: MultiMesh
var floor_audio_delay := 0.0


func _ready() -> void:
	random.randomize()
	bead.radial_segments = 8
	bead.rings = 4
	trail_glow = _color(Color(1.0, 0.46, 0.17, 0.16))
	trail_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	trail_core = _color(Color("#fff0bd"))
	pellet_core = _color(Color(0.92, 0.55, 0.24, 0.67))
	pellet_core.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if ResourceLoader.exists(STREAK_PATH, "Texture2D"):
		var texture := load(STREAK_PATH) as Texture2D
		if texture != null:
			var shader := Shader.new()
			shader.code = STREAK_SOURCE
			streak_quad.size = Vector2.ONE
			streak_core = _streak_material(shader, texture, Color(1.0, 0.78, 0.41, 0.95))
			streak_pellet = _streak_material(shader, texture, Color(1.0, 0.58, 0.28, 0.64))
	wound_material = _color(Color("#761b21"))
	var liquid := StandardMaterial3D.new()
	liquid.vertex_color_use_as_albedo = true
	liquid.roughness = 0.36
	liquid.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	droplet_batch = _create_batch(bead, liquid, MAX_DROPLETS, false, "Blood Droplets")
	var ground := PlaneMesh.new()
	ground.size = Vector2(2.0, 2.0)
	var wet := ShaderMaterial.new()
	wet.shader = GROUND_SHADER
	stain_batch = _create_batch(ground, wet, MAX_STAINS, true, "Blood Stains")


func add_tracer(at: Vector3, rifle: bool, primary: bool) -> Tracer:
	var tracer := Tracer.new()
	add_child(tracer)
	if streak_core != null:
		tracer.width = 0.16 if rifle else (0.108 if primary else 0.075)
		tracer.view = camera
		tracer.streak = _mesh(tracer, streak_quad, streak_core if primary else streak_pellet)
	else:
		tracer.width = 0.041 if rifle else (0.024 if primary else 0.018)
		tracer.glow = _mesh(tracer, box, trail_glow)
		var material := trail_core if primary else pellet_core
		tracer.core = _mesh(tracer, box, material)
		tracer.tip = _mesh(tracer, bead, material)
		tracer.tip.scale = Vector3.ONE * (0.086 if rifle else (0.055 if primary else 0.038))
	tracer.draw_segment(at, at)
	return tracer


func blood_spray(point: Vector3, direction: Vector3, count: int, force := 1.0, surface: StringName = &"flesh") -> void:
	var spread_axis := _horizontal_direction(direction)
	var strength := clampf(force, 0.32, 2.45)
	var heavy_surface := surface in [&"head", &"bone"]
	var place := point
	place.y = maxf(place.y, FLOOR_Y + 0.012)
	for index in mini(count, MAX_DROPLETS - droplets.size()):
		var primary := index == 0
		var heavy := primary or random.randf() < (0.52 if heavy_surface else 0.34)
		var radius := random.randf_range(0.032, 0.071) if heavy else random.randf_range(0.014, 0.032)
		radius *= sqrt(strength) * (1.12 if heavy_surface else 1.0)
		var angle := random.randf_range(-0.91, 0.91)
		var outward := spread_axis.rotated(Vector3.UP, angle)
		var speed := random.randf_range(1.1, 3.6) * sqrt(strength)
		if index % 4 == 1:
			outward = -outward
			speed *= 0.60
		var velocity := outward * speed
		velocity.y = random.randf_range(-0.66, 1.84) * sqrt(strength) + clampf(direction.y, -0.9, 0.9) * 0.54
		var tint := Color("#b23941").lerp(Color("#69151e"), random.randf())
		_add_droplet(place, velocity, radius, tint, heavy, primary)


func ground_splash(point: Vector3, velocity: Vector3, force := 1.0, surface: StringName = &"ground") -> void:
	var strength := clampf(force, 0.32, 2.45)
	var radius := 0.085 * sqrt(strength)
	_deposit(point, velocity, radius, _hardness(surface), true)


func _add_droplet(point: Vector3, velocity: Vector3, radius: float, tint: Color, leaves_stain: bool, primary: bool) -> void:
	if droplets.size() >= MAX_DROPLETS:
		return
	var drop := Droplet.new()
	drop.position = point
	drop.velocity = velocity
	drop.radius = radius
	drop.color = tint
	drop.leaves_stain = leaves_stain
	drop.primary = primary
	droplets.append(drop)


func mark_entry(host: Node3D, point: Vector3) -> void:
	if wounds.size() >= MAX_WOUNDS:
		wounds.pop_front().mesh.queue_free()
	var wound := Wound.new()
	wound.host = host
	wound.local_point = host.to_local(point)
	wound.mesh = _mesh(self, bead, wound_material)
	_place_wound(wound)
	wounds.append(wound)


func advance(delta: float) -> void:
	floor_audio_delay = maxf(0.0, floor_audio_delay - delta)
	_advance_wounds(delta)
	_advance_stains(delta)
	_advance_droplets(delta)
	_draw_blood()


func _advance_wounds(delta: float) -> void:
	for i in range(wounds.size() - 1, -1, -1):
		var wound := wounds[i]
		wound.time -= delta
		if wound.time <= 0.0 or not is_instance_valid(wound.host):
			wound.mesh.queue_free()
			wounds.remove_at(i)
		else:
			_place_wound(wound)


func _advance_droplets(delta: float) -> void:
	for i in range(droplets.size() - 1, -1, -1):
		var drop := droplets[i]
		drop.life -= delta
		var finish := drop.position + drop.velocity * delta + FALL_ACCELERATION * (0.5 * delta * delta)
		if finish.y <= FLOOR_Y:
			# Solve the floor crossing within the tick so elongated splashes begin at the real landing point.
			var above := maxf(0.0, drop.position.y - FLOOR_Y)
			var landing_time := (drop.velocity.y + sqrt(drop.velocity.y * drop.velocity.y + 2.0 * GRAVITY * above)) / GRAVITY
			var at := drop.position + drop.velocity * clampf(landing_time, 0.0, delta)
			var velocity := drop.velocity + FALL_ACCELERATION * landing_time
			droplets.remove_at(i)
			if drop.leaves_stain:
				_deposit(at, velocity, drop.radius, _hardness(ground_surface), drop.primary)
		elif drop.life <= 0.0:
			droplets.remove_at(i)
		else:
			drop.position = finish
			drop.velocity += FALL_ACCELERATION * delta


func _advance_stains(delta: float) -> void:
	for i in range(stains.size() - 1, -1, -1):
		var stain := stains[i]
		stain.age += delta
		if stain.age >= stain.life:
			stains.remove_at(i)


func _place_wound(wound: Wound) -> void:
	var view := camera.global_basis.orthonormalized()
	var entry := wound.host.to_global(wound.local_point)
	# Bias depth toward the camera while preserving the projected entry point.
	wound.mesh.global_transform = Transform3D(view, entry + view.z * 0.67)
	wound.mesh.scale = Vector3(0.20, 0.13, 0.024) * minf(1.0, wound.time * 9.0)


func _deposit(at: Vector3, velocity: Vector3, radius: float, hardness: float, primary: bool) -> void:
	at.y = FLOOR_Y
	var tangent := velocity.slide(Vector3.UP)
	var momentum := clampf(tangent.length() / maxf(absf(velocity.y) + 0.5, 1.0), 0.0, 1.0)
	var forward := _horizontal_direction(velocity)
	var width := clampf(radius * lerpf(3.1, 4.2, hardness) + absf(velocity.y) * 0.010, 0.05, 0.60)
	var length := width * lerpf(1.08, 2.08, momentum)
	var opacity := clampf(0.58 + radius * 2.6 + absf(velocity.y) * 0.026, 0.64, 0.97)
	_add_stain(at, forward, width, length, hardness, momentum, opacity)
	if not primary:
		return
	if floor_audio_delay <= 0.0:
		floor_audio_delay = SPLASH_COOLDOWN
		floor_splash.emit(at)
	# The initial footprint is wet; a small crown arcs out and adds separated flecks.
	var count := 3 if radius > 0.075 else 2
	for index in count:
		var angle := random.randf_range(-1.18, 1.18) + (0.30 if index % 2 == 0 else -0.30)
		var spread := forward.rotated(Vector3.UP, angle)
		var kick := spread * random.randf_range(0.75, 1.75) * (0.76 + hardness * 0.50 + momentum * 0.50)
		kick.y = random.randf_range(0.63, 1.14)
		var drop := minf(0.034, radius * random.randf_range(0.34, 0.49))
		_add_droplet(at + spread * (width * 0.34) + Vector3.UP * 0.013, kick, drop, Color("#891c28"), true, false)


func _add_stain(at: Vector3, forward: Vector3, width: float, length: float, hardness: float, momentum: float, opacity: float) -> void:
	if stains.size() >= MAX_STAINS:
		stains.pop_front()
	var stain := Stain.new()
	var spin := forward.rotated(Vector3.UP, random.randf_range(-0.26, 0.26))
	var basis := Basis.looking_at(spin, Vector3.UP).scaled_local(Vector3(width, 1.0, length))
	stain.pose = Transform3D(basis, at + Vector3.UP * random.randf_range(0.0, 0.003))
	stain.opacity = opacity
	stain.life = random.randf_range(17.0, 25.0) * (0.90 + hardness * 0.21)
	stain.seed = random.randf()
	stain.hardness = hardness
	stain.momentum = momentum
	stains.append(stain)


func _draw_blood() -> void:
	var to_local_fx := global_transform.affine_inverse()
	droplet_batch.visible_instance_count = droplets.size()
	for i in droplets.size():
		var drop := droplets[i]
		var forward := drop.velocity.normalized()
		if forward.is_zero_approx():
			forward = Vector3.FORWARD
		var up := Vector3.FORWARD if absf(forward.y) >= 0.973 else Vector3.UP
		var elongation := minf(0.52, drop.velocity.length() * 0.065)
		var shape := Vector3(1.0 - elongation * 0.15, 0.83, 1.03 + elongation) * drop.radius * 2.0
		var basis := Basis.looking_at(forward, up).scaled_local(shape)
		droplet_batch.set_instance_transform(i, to_local_fx * Transform3D(basis, drop.position))
		droplet_batch.set_instance_color(i, drop.color)
	stain_batch.visible_instance_count = stains.size()
	for i in stains.size():
		var stain := stains[i]
		var dry := smoothstep(0.12, 7.0 + 3.1 * stain.hardness, stain.age)
		var fade := 1.0 - smoothstep(stain.life - 6.1, stain.life, stain.age)
		var opacity := stain.opacity * fade * (1.0 - dry * 0.19)
		stain_batch.set_instance_transform(i, to_local_fx * stain.pose)
		stain_batch.set_instance_color(i, Color(1.0, 1.0, 1.0, opacity))
		stain_batch.set_instance_custom_data(i, Color(dry, stain.seed, stain.hardness, stain.momentum))


func _create_batch(geometry: Mesh, material: Material, capacity: int, custom: bool, label: String) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = custom
	batch.mesh = geometry
	batch.instance_count = capacity
	batch.visible_instance_count = 0
	batch.custom_aabb = AABB(Vector3(-42.0, -3.0, -42.0), Vector3(84.0, 18.0, 84.0))
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = batch
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	return batch


func _horizontal_direction(direction: Vector3) -> Vector3:
	var horizontal := direction.slide(Vector3.UP).normalized()
	return Vector3.FORWARD if horizontal.is_zero_approx() else horizontal


func _hardness(surface: StringName) -> float:
	match surface:
		&"metal":
			return 0.94
		&"stone", &"concrete", &"ground":
			return 0.68
		_:
			return 0.34


func _mesh(parent: Node3D, geometry: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = geometry
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func _streak_material(shader: Shader, texture: Texture2D, tint: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("streak_mask", texture)
	material.set_shader_parameter("tint", tint)
	return material


func _color(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material
