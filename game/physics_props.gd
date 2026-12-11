extends Node3D
# Loose physics props for a reactive arena: bullets shove them, bodies bump them,
# explosions throw them, and red barrels burst after a few hits.
# Rigid bodies run on Jolt and are physics interpolated, so they move smoothly at any frame rate.
const ProjectileSurfaces := preload("res://game/projectile_surfaces.gd")
const FLOOR_Y := preload("res://game/ground_plane.gd").SURFACE
const FLOOR_LAYER := 1 << 5
const BARREL_FUSE := 0.55
const ModelKit := preload("res://game/model_kit.gd")
# Scanned models (game/models): the red drum with the explosive mark, a blue steel drum and a
# wooden crate, scaled so they match their collision shapes.
const MODELS := ["barrel_red", "drum", "crate"]
const MODEL_SCALE := [1.02, 0.965, 0.85]

enum Kind { BARREL, DRUM, CRATE }

var props: Array[RigidBody3D] = []
var random := RandomNumberGenerator.new()
# Called with (center, radius) when an explosive barrel goes off.
var exploded: Callable
## Called with the drum when a shot punctures it and its fuse starts.
var fuse_lit: Callable
var _shapes := {}
var _meshes := {}
var _materials := {}


func _ready() -> void:
	random.randomize()
	var ground := StaticBody3D.new()
	ground.name = "PropFloor"
	ground.collision_layer = FLOOR_LAYER
	ground.collision_mask = 0
	var plane := CollisionShape3D.new()
	plane.shape = WorldBoundaryShape3D.new()
	ground.add_child(plane)
	add_child(ground)
	ground.position.y = FLOOR_Y


func spawn(kind: int, at: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = ["Barrel", "Drum", "Crate"][kind]
	# Bullets find props on the projectile layer; props rest on their own floor.
	body.collision_layer = ProjectileSurfaces.LAYER
	body.collision_mask = ProjectileSurfaces.LAYER | FLOOR_LAYER
	body.mass = [38.0, 30.0, 22.0][kind]
	body.linear_damp = 0.6
	body.angular_damp = 1.2
	body.continuous_cd = true
	body.physics_material_override = _surface()
	body.set_meta(&"projectile_surface", ProjectileSurfaces.METAL if kind != Kind.CRATE else ProjectileSurfaces.EARTH)
	body.set_meta(&"prop_kind", kind)
	body.set_meta(&"hits", 0)
	var shape := CollisionShape3D.new()
	shape.shape = _shape(kind)
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var model := ModelKit.mesh(MODELS[kind])
	if model != null:
		mesh.mesh = model
		mesh.material_override = ModelKit.material(MODELS[kind])
		mesh.scale = Vector3.ONE * MODEL_SCALE[kind]
		mesh.position.y = -_half_height(kind)
	else:
		mesh.mesh = _mesh(kind)
		mesh.material_override = _material(kind)
	body.add_child(mesh)
	if kind == Kind.BARREL and model == null:
		# A pale hazard band around the red barrel.
		var band := MeshInstance3D.new()
		var ring := CylinderMesh.new()
		ring.top_radius = 0.315
		ring.bottom_radius = 0.315
		ring.height = 0.12
		ring.radial_segments = 14
		band.mesh = ring
		band.material_override = _material(99)
		band.position.y = 0.12
		body.add_child(band)
	add_child(body)
	body.position = Vector3(at.x, FLOOR_Y + _half_height(kind) + 0.02, at.z)
	body.rotation.y = random.randf_range(0.0, TAU)
	body.reset_physics_interpolation()
	props.append(body)
	return body


# Endless maps: drop props the player has left far behind.
func prune_far(center: Vector3, radius: float) -> void:
	for body: RigidBody3D in props.duplicate():
		if not is_instance_valid(body):
			props.erase(body)
		elif body.global_position.distance_squared_to(center) > radius * radius:
			props.erase(body)
			body.queue_free()


func owns(collider: Object) -> bool:
	return collider is RigidBody3D and (collider as Node).get_parent() == self


# A bullet strike: momentum transfer at the hit point; returns true if it set off a barrel.
func shot(body: RigidBody3D, point: Vector3, direction: Vector3, force: float) -> bool:
	body.apply_impulse(direction * force, point - body.global_position)
	var kind: int = body.get_meta(&"prop_kind")
	if kind != Kind.BARREL:
		return false
	var hits: int = body.get_meta(&"hits") + 1
	body.set_meta(&"hits", hits)
	if hits == 3:
		_light_fuse(body)
	return hits >= 3


func _light_fuse(body: RigidBody3D) -> void:
	# A short hiss and wobble before it bursts, so the player can read it coming.
	body.apply_torque_impulse(Vector3(random.randf_range(-6.0, 6.0), 0.0, random.randf_range(-6.0, 6.0)))
	var timer := get_tree().create_timer(BARREL_FUSE, false, true)
	timer.timeout.connect(_burst.bind(body))
	if fuse_lit.is_valid():
		fuse_lit.call(body, BARREL_FUSE)


func _burst(body: RigidBody3D) -> void:
	if not is_instance_valid(body):
		return
	var center := body.global_position
	props.erase(body)
	body.queue_free()
	if exploded.is_valid():
		exploded.call(center, 3.4)


# Throw every prop in reach away from a blast; barrels caught in it go off too.
func blast(center: Vector3, radius: float) -> void:
	for body: RigidBody3D in props.duplicate():
		var away := body.global_position - center
		var distance := away.length()
		if distance > radius * 1.6:
			continue
		var strength := (1.0 - distance / (radius * 1.6)) * body.mass * 9.0
		body.apply_impulse((away.normalized() + Vector3.UP * 0.9).normalized() * strength, Vector3(random.randf_range(-0.1, 0.1), 0.2, 0.0))
		if int(body.get_meta(&"prop_kind")) == Kind.BARREL and distance < radius and int(body.get_meta(&"hits")) < 3:
			body.set_meta(&"hits", 3)
			_light_fuse(body)


const CELL := 2.0
const REACH_LIMIT := 1.3
var _cells := {}
var _spots := PackedVector3Array()
var _radii := PackedFloat32Array()


# Once per tick: file each prop under every 2 m cell its bump reach touches,
# so a walker far from all props costs a single lookup.
func index_props() -> void:
	_cells.clear()
	_spots.resize(props.size())
	_radii.resize(props.size())
	for index in props.size():
		var body := props[index]
		var at := body.global_position
		_spots[index] = at
		_radii[index] = _radius(int(body.get_meta(&"prop_kind")))
		var low := Vector2i(floori((at.x - REACH_LIMIT) / CELL), floori((at.z - REACH_LIMIT) / CELL))
		var high := Vector2i(floori((at.x + REACH_LIMIT) / CELL), floori((at.z + REACH_LIMIT) / CELL))
		for x in range(low.x, high.x + 1):
			for z in range(low.y, high.y + 1):
				var cell := Vector2i(x, z)
				if _cells.has(cell):
					var list: PackedInt32Array = _cells[cell]
					list.append(index)
					_cells[cell] = list
				else:
					_cells[cell] = PackedInt32Array([index])


# Walkers bump loose props out of their way instead of passing through them.
func bump(at: Vector3, velocity: Vector3, reach: float) -> void:
	var nearby: Variant = _cells.get(Vector2i(floori(at.x / CELL), floori(at.z / CELL)))
	if nearby == null:
		return
	for index: int in nearby:
		var offset := _spots[index] - at
		offset.y = 0.0
		var limit := minf(reach, REACH_LIMIT - 0.42) + _radii[index]
		if offset.length_squared() > limit * limit:
			continue
		var body := props[index]
		var distance := offset.length()
		var push := offset / maxf(distance, 0.01)
		var speed_along := velocity.dot(push)
		body.apply_central_impulse(push * (maxf(speed_along, 0.0) * 0.5 + (limit - distance) * 6.0) * body.mass * 0.1)


# Ground point is free of props within the given clearance.
func clear_at(point: Vector3, clearance: float) -> bool:
	for body in props:
		var offset := body.global_position - point
		if Vector2(offset.x, offset.z).length() < clearance:
			return false
	return true


var _friction: PhysicsMaterial

func _surface() -> PhysicsMaterial:
	if _friction == null:
		_friction = PhysicsMaterial.new()
		_friction.friction = 0.55
		_friction.bounce = 0.15
	return _friction


func _half_height(kind: int) -> float:
	if kind == Kind.CRATE:
		return _crate_size().y * 0.5
	return 0.45


# The scanned crate is a long wooden chest; the box primitive is its fallback.
func _crate_size() -> Vector3:
	if ModelKit.mesh(MODELS[Kind.CRATE]) != null:
		return ModelKit.size(MODELS[Kind.CRATE]) * MODEL_SCALE[Kind.CRATE]
	return Vector3(0.76, 0.76, 0.76)


func _radius(kind: int) -> float:
	return 0.31 if kind != Kind.CRATE else 0.42


func _shape(kind: int) -> Shape3D:
	if _shapes.has(kind):
		return _shapes[kind]
	var shape: Shape3D
	if kind == Kind.CRATE:
		var box := BoxShape3D.new()
		box.size = _crate_size()
		shape = box
	else:
		var cylinder := CylinderShape3D.new()
		cylinder.radius = 0.3
		cylinder.height = 0.9
		shape = cylinder
	_shapes[kind] = shape
	return shape


func _mesh(kind: int) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var mesh: Mesh
	if kind == Kind.CRATE:
		var box := BoxMesh.new()
		box.size = Vector3(0.76, 0.76, 0.76)
		mesh = box
	else:
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.3
		cylinder.bottom_radius = 0.3
		cylinder.height = 0.9
		cylinder.radial_segments = 14
		mesh = cylinder
	_meshes[kind] = mesh
	return mesh


func _material(kind: int) -> StandardMaterial3D:
	if _materials.has(kind):
		return _materials[kind]
	var material := StandardMaterial3D.new()
	match kind:
		Kind.BARREL:
			material.albedo_color = Color("#9c2a1d")
			material.metallic = 0.35
			material.roughness = 0.55
		Kind.DRUM:
			material.albedo_color = Color("#4d5a5e")
			material.metallic = 0.5
			material.roughness = 0.5
		Kind.CRATE:
			material.albedo_color = Color("#7a5a36")
			material.roughness = 0.9
		_:
			material.albedo_color = Color("#d9c9a0")
			material.roughness = 0.7
	_materials[kind] = material
	return material
