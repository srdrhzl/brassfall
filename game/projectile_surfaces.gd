extends RefCounted

const LAYER := 1 << 2
const EARTH := &"earth"
const CONCRETE := &"concrete"
const STONE := &"stone"
const METAL := &"metal"
# Each point gives the painted face's normalized image position and approximate height.
const COASTAL_ROCKS := [
	[Vector3(0.675, 0.972, 0.34), Vector3(0.726, 0.884, 0.92), Vector3(0.766, 0.889, 0.87), Vector3(0.800, 0.935, 0.56), Vector3(0.765, 0.994, 0.05), Vector3(0.683, 0.996, 0.04)],
	[Vector3(0.830, 0.912, 0.38), Vector3(0.858, 0.852, 0.95), Vector3(0.928, 0.824, 1.13), Vector3(0.982, 0.806, 1.20), Vector3(0.986, 0.902, 0.31), Vector3(0.876, 0.954, 0.06)],
	[Vector3(0.897, 0.160, 0.34), Vector3(0.925, 0.055, 1.00), Vector3(0.959, 0.023, 1.14), Vector3(0.998, 0.039, 1.10), Vector3(0.988, 0.151, 0.41), Vector3(0.933, 0.204, 0.06)],
]

var shore_z := -INF
# An endless map answers floor and footstep questions itself.
var world: Object = null
var layout: int
var camera: Camera3D
var plate_size: Vector2
var hard_floor := PackedVector2Array()


func _init(stage_layout: int, stage_camera: Camera3D, matte_size: Vector2) -> void:
	layout = stage_layout
	camera = stage_camera
	plate_size = matte_size
	# Matte coordinates follow the visible slab or roadway, including its dirt edges.
	match layout:
		2:
			hard_floor = PackedVector2Array([Vector2(0.00, 0.46), Vector2(0.96, 0.22), Vector2(1.0, 0.59), Vector2(0.82, 0.91), Vector2(0.51, 1.0), Vector2(0.16, 0.89), Vector2(0.0, 0.71)])
		3:
			hard_floor = PackedVector2Array([Vector2(0.02, 0.48), Vector2(0.45, 0.19), Vector2(0.97, 0.34), Vector2(0.93, 0.65), Vector2(0.70, 0.93), Vector2(0.22, 0.94)])
		10:
			hard_floor = PackedVector2Array([Vector2(0.08, 0.23), Vector2(0.35, 0.13), Vector2(0.96, 0.47), Vector2(0.94, 1.0), Vector2(0.51, 1.0), Vector2(0.06, 0.58)])
		12:
			hard_floor = PackedVector2Array([Vector2(0.00, 0.49), Vector2(0.48, 0.25), Vector2(0.88, 0.36), Vector2(1.0, 0.66), Vector2(0.80, 0.94), Vector2(0.20, 1.0), Vector2(0.04, 0.73)])
		19:
			hard_floor = PackedVector2Array([Vector2(0.02, 0.45), Vector2(0.62, 0.16), Vector2(0.98, 0.32), Vector2(0.98, 0.61), Vector2(0.68, 0.93), Vector2(0.26, 1.0), Vector2(0.05, 0.76)])


func step_at(point: Vector3) -> StringName:
	point.y = 0.0
	if world != null:
		return world.step_at(point)
	if layout == 0 and plate_size != Vector2.ZERO:
		var cover := _plate_rect()
		var uv := (camera.unproject_position(point) - cover.position) / cover.size
		for face in COASTAL_ROCKS:
			var shape := PackedVector2Array()
			for v: Vector3 in face:
				shape.append(Vector2(v.x, v.y))
			if Geometry2D.is_point_in_polygon(uv, shape):
				return &"stone"
		if absf(uv.y - (0.7 - 0.43 * uv.x)) < 0.22:
			return &"gravel"
	return &"earth" if floor_at(point) == EARTH else &"stone"

func floor_at(point: Vector3) -> StringName:
	if point.z < shore_z: return &"water"
	if world != null:
		return world.floor_at(point)
	if plate_size != Vector2.ZERO:
		if hard_floor.is_empty():
			return EARTH
		var cover := _plate_rect()
		var uv := (camera.unproject_position(point) - cover.position) / cover.size
		return CONCRETE if Geometry2D.is_point_in_polygon(uv, hard_floor) else EARTH
	if layout >= 5 and layout < 15:
		# The generated landscape shader uses the same centerline for its asphalt strip.
		var route := float(layout % 5) - 1.5
		var road := point.z - 0.24 * point.x - sin(point.x * 0.18 + route) * 1.05 + route * 0.38
		if absf(road) <= 2.35:
			return CONCRETE
	return EARTH


func add_coastal_rocks(parent: Node3D) -> void:
	var cover := _plate_rect()
	for face in COASTAL_ROCKS:
		var vertices := PackedVector3Array()
		for vertex: Vector3 in face:
			var pixel := cover.position + Vector2(vertex.x, vertex.y) * cover.size
			var ray := camera.project_ray_normal(pixel)
			var start := camera.project_ray_origin(pixel)
			for height: float in [vertex.z, -0.14]:
				vertices.append(parent.to_local(start + ray * ((height - start.y) / ray.y)))
		var shape := ConvexPolygonShape3D.new()
		shape.points = vertices
		add_collider(parent, shape, Vector3.ZERO, STONE)


func _plate_rect() -> Rect2:
	var viewport_size := camera.get_viewport().get_visible_rect().size
	var cover_scale := maxf(viewport_size.x / plate_size.x, viewport_size.y / plate_size.y)
	var cover_size := plate_size * cover_scale
	return Rect2((viewport_size - cover_size) * 0.5, cover_size)


static func add_collider(parent: Node3D, shape: Shape3D, center: Vector3, surface: StringName, orientation := Basis.IDENTITY) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = LAYER
	body.collision_mask = 0
	body.transform = Transform3D(orientation, center)
	body.set_meta(&"projectile_surface", surface)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)


static func add_box(parent: Node3D, center: Vector3, size: Vector3, surface: StringName) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	add_collider(parent, shape, center, surface)
