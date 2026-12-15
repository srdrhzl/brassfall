extends RefCounted

static func segment_interval(origin: Vector3, direction: Vector3, joints: PackedVector3Array, width: float, depth: float, margin: float, across_hint := Vector3.RIGHT) -> Vector2:
	if joints.size() != 2:
		return Vector2(INF, INF)
	var segment := joints[1] - joints[0]
	var length := segment.length()
	if length < 0.12:
		return Vector2(INF, INF)
	# Bound the ellipsoid by a sphere. Test the entire line, preserving
	# inside hits and non-unit directions, before building the local frame.
	var middle := (joints[0] + joints[1]) * 0.5
	var bound := maxf(maxf(width,depth), length * 0.5 + margin) + 0.002
	if (origin-middle).cross(direction).length_squared() > bound*bound*direction.length_squared():
		return Vector2(INF,INF)
	var vertical := segment / length
	var perpendicular := Vector3.FORWARD if absf(vertical.dot(across_hint)) > 0.85 else across_hint
	if absf(vertical.dot(perpendicular)) > 0.85:
		perpendicular = Vector3.RIGHT
	var across := perpendicular.slide(vertical).normalized()
	var axes := Basis(across, vertical, across.cross(vertical)).transposed()
	return ellipsoid_interval(axes * (origin - middle), axes * direction, Vector3(width, length * 0.5 + margin, depth))


static func ellipsoid_interval(offset_world: Vector3, direction: Vector3, radii: Vector3) -> Vector2:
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


