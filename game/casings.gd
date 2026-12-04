extends Node3D

signal casing_contact(at: Vector3, rifle: bool, strength: float)

const FLOOR_LAYER := 1 << 16
const FLOOR_HEIGHT := 0.008
const RIFLE_LIMIT := 72
const SHOTGUN_LIMIT := 24
const LIFETIME := 38.0
const MAX_AWAKE_TIME := 3.4
const SIDES := 12

class Casing:
	var body: RigidBody3D
	var shadow: MeshInstance3D
	var age := LIFETIME
	var contact_age := -1.0
	var downward_speed := 0.0

var random := RandomNumberGenerator.new()
var rifle_pool: Array[Casing] = []
var shotgun_pool: Array[Casing] = []
var rifle_mesh: ArrayMesh
var shotgun_mesh: ArrayMesh
var rifle_shape: ConvexPolygonShape3D
var shotgun_shape: ConvexPolygonShape3D
var shadow_mesh: PlaneMesh
var brass_physics: PhysicsMaterial
var hull_physics: PhysicsMaterial


func _ready() -> void:
	random.randomize()
	# The photographed stages have no scene collider. A separate layer gives all
	# stages the same casing contact plane without putting casings in the combat simulation.
	var floor := StaticBody3D.new()
	floor.name = "Casing Floor"
	floor.collision_layer = FLOOR_LAYER
	floor.collision_mask = 0
	var collider := CollisionShape3D.new()
	var boundary := WorldBoundaryShape3D.new()
	boundary.plane = Plane(Vector3.UP, FLOOR_HEIGHT)
	collider.shape = boundary
	floor.add_child(collider)
	add_child(floor)

	brass_physics = _physics_material(0.48, 0.44)
	hull_physics = _physics_material(0.42, 0.63)
	_build_models()
	_build_shadow()


func eject(port: Transform3D, rifle: bool, carrier_velocity: Vector3) -> void:
	var slot := _acquire(rifle)
	var body := slot.body
	var mount := port.basis.orthonormalized()
	var rotation := Quaternion.from_euler(Vector3(
		random.randf_range(-1.15, -0.62), random.randf_range(-0.48, 0.48), random.randf_range(-0.74, 0.74)))
	body.global_transform = Transform3D(mount * Basis(rotation), port.origin)
	body.show()
	body.freeze = false
	body.sleeping = false
	body.linear_velocity = (mount.x * random.randf_range(2.3, 3.2)
		+ Vector3.UP * random.randf_range(1.35, 2.15)
		+ mount.z * random.randf_range(-0.22, 0.88)
		+ carrier_velocity * 0.72)
	body.angular_velocity = mount * Vector3(
		random.randf_range(16.0, 33.0), random.randf_range(-20.0, 20.0), random.randf_range(-25.0, 25.0))
	slot.age = 0.0
	slot.contact_age = -1.0
	slot.downward_speed = 0.0
	_update_shadow(slot)
	slot.shadow.show()


func _acquire(rifle: bool) -> Casing:
	var pool := rifle_pool if rifle else shotgun_pool
	var oldest: Casing
	for slot in pool:
		if slot.age >= LIFETIME:
			return slot
		if oldest == null or slot.age > oldest.age:
			oldest = slot
	if pool.size() >= (RIFLE_LIMIT if rifle else SHOTGUN_LIMIT):
		oldest.body.freeze = true
		return oldest
	var slot := Casing.new()
	var body := RigidBody3D.new()
	body.name = "Brass Casing" if rifle else "Shotgun Hull"
	body.collision_layer = 0
	body.collision_mask = FLOOR_LAYER
	body.freeze = true
	body.continuous_cd = true
	body.contact_monitor = true
	body.max_contacts_reported = 2
	body.mass = 0.05 if rifle else 0.085
	body.linear_damp = 0.2
	body.angular_damp = 1.3 if rifle else 1.8
	body.physics_material_override = brass_physics if rifle else hull_physics
	var collider := CollisionShape3D.new()
	collider.shape = rifle_shape if rifle else shotgun_shape
	body.add_child(collider)
	var model := MeshInstance3D.new()
	model.mesh = rifle_mesh if rifle else shotgun_mesh
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(model)
	add_child(body)
	slot.body = body
	body.body_entered.connect(_on_floor_contact.bind(slot, rifle))
	var shadow := MeshInstance3D.new()
	shadow.mesh = shadow_mesh
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.scale = Vector3(0.83, 1.0, 0.83) if rifle else Vector3.ONE
	add_child(shadow)
	slot.shadow = shadow
	pool.append(slot)
	return slot


func _physics_process(delta: float) -> void:
	_update_pool(rifle_pool, delta)
	_update_pool(shotgun_pool, delta)


func _update_pool(pool: Array[Casing], delta: float) -> void:
	for slot in pool:
		if slot.age >= LIFETIME:
			continue
		slot.age += delta
		if slot.age >= LIFETIME:
			slot.body.freeze = true
			slot.body.hide()
			slot.shadow.hide()
		elif not slot.body.freeze:
			_update_shadow(slot)
			var still_on_floor := slot.body.get_contact_count() > 0 and absf(slot.body.linear_velocity.y) < 0.3
			if slot.body.sleeping or (slot.age >= MAX_AWAKE_TIME and still_on_floor):
				slot.body.freeze = true
			slot.downward_speed = maxf(slot.downward_speed, -slot.body.linear_velocity.y)


func _on_floor_contact(_floor: Node, slot: Casing, rifle: bool) -> void:
	if slot.age >= LIFETIME or slot.body.freeze:
		return
	var downward_speed := slot.downward_speed
	slot.downward_speed = 0.0
	if slot.contact_age >= 0.0 and (slot.age - slot.contact_age < 0.12 or downward_speed < 1.25):
		return
	slot.contact_age = slot.age
	var strength := clampf(downward_speed / 6.5, 0.12, 1.0)
	var at := slot.body.global_position
	at.y = FLOOR_HEIGHT
	casing_contact.emit(at, rifle, strength)


func _update_shadow(slot: Casing) -> void:
	var at := slot.body.global_position
	var height := maxf(0.0, at.y - FLOOR_HEIGHT)
	slot.shadow.global_position = Vector3(at.x + height * 0.14, FLOOR_HEIGHT, at.z + height * 0.10)
	slot.shadow.set_instance_shader_parameter(&"opacity", lerpf(0.51, 0.06, clampf(height * 0.85, 0.0, 1.0)))


func _build_models() -> void:
	# Each pair is radius and axial height. The throat and primer have their own
	# contours so a rotating case reads differently from either end.
	var brass := Color("#e9aa52")
	var gilt := Color("#ffd784")
	var dark := Color("#704323")
	var rifle_profile := PackedVector2Array([
		Vector2(0.0, -0.085), Vector2(0.008, -0.085), Vector2(0.010, -0.087),
		Vector2(0.021, -0.087), Vector2(0.024, -0.084), Vector2(0.024, -0.077),
		Vector2(0.020, -0.073), Vector2(0.020, -0.065), Vector2(0.023, -0.061),
		Vector2(0.022, 0.038), Vector2(0.015, 0.053), Vector2(0.014, 0.086),
		Vector2(0.012, 0.087), Vector2(0.010, 0.084), Vector2(0.010, 0.056), Vector2(0.0, 0.056),
	])
	var rifle_bands := PackedColorArray([
		Color("#d99a69"), dark, brass, gilt, brass, dark, dark, gilt, brass,
		gilt, brass, gilt, gilt, dark, Color("#392419"),
	])
	var red := Color("#c34e35")
	var bright_red := Color("#df6b4a")
	var shotgun_profile := PackedVector2Array([
		Vector2(0.0, -0.108), Vector2(0.010, -0.108), Vector2(0.013, -0.111),
		Vector2(0.034, -0.111), Vector2(0.037, -0.107), Vector2(0.037, -0.095),
		Vector2(0.033, -0.091), Vector2(0.033, -0.055), Vector2(0.032, -0.051),
		Vector2(0.032, 0.094), Vector2(0.029, 0.107), Vector2(0.024, 0.103),
		Vector2(0.024, 0.074), Vector2(0.0, 0.074),
	])
	var shotgun_bands := PackedColorArray([
		Color("#e8b784"), dark, brass, gilt, brass, gilt, brass, gilt, red,
		bright_red, bright_red, Color("#763527"), Color("#4f2b21"),
	])
	rifle_mesh = _lathe(rifle_profile, rifle_bands, 0.50, 0.32)
	shotgun_mesh = _lathe(shotgun_profile, shotgun_bands, 0.20, 0.49)
	rifle_shape = _hull(rifle_profile)
	shotgun_shape = _hull(shotgun_profile)


func _lathe(profile: PackedVector2Array, bands: PackedColorArray, metal: float, roughness: float) -> ArrayMesh:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.metallic = metal
	material.roughness = roughness
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_material(material)
	for ring in range(profile.size() - 1):
		var start := profile[ring]
		var finish := profile[ring + 1]
		for side in SIDES:
			var first := TAU * float(side) / SIDES
			var second := TAU * float(side + 1) / SIDES
			var color := bands[ring].darkened(0.07 * (side % 2))
			mesh.set_color(color)
			_ring_vertex(mesh, start, finish - start, first)
			_ring_vertex(mesh, start, finish - start, second)
			_ring_vertex(mesh, finish, finish - start, first)
			_ring_vertex(mesh, start, finish - start, second)
			_ring_vertex(mesh, finish, finish - start, second)
			_ring_vertex(mesh, finish, finish - start, first)
	return mesh.commit()


func _ring_vertex(mesh: SurfaceTool, ring: Vector2, slope: Vector2, angle: float) -> void:
	var radial := Vector3(cos(angle), 0.0, sin(angle))
	mesh.set_normal((radial * slope.y - Vector3.UP * slope.x).normalized())
	mesh.add_vertex(radial * ring.x + Vector3.UP * ring.y)


func _hull(profile: PackedVector2Array) -> ConvexPolygonShape3D:
	var points := PackedVector3Array()
	for ring in profile:
		for side in SIDES:
			var angle := TAU * float(side) / SIDES
			points.append(Vector3(cos(angle) * ring.x, ring.y, sin(angle) * ring.x))
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	return hull


func _physics_material(bounce: float, friction: float) -> PhysicsMaterial:
	var material := PhysicsMaterial.new()
	material.bounce = bounce
	material.friction = friction
	return material


func _build_shadow() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
instance uniform float opacity = 0.5;

void fragment() {
	ALBEDO = vec3(0.08, 0.05, 0.03);
	ALPHA = opacity * (1.0 - smoothstep(0.05, 0.49, distance(UV, vec2(0.5))));
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	shadow_mesh = PlaneMesh.new()
	shadow_mesh.size = Vector2(0.30, 0.30)
	shadow_mesh.material = material
