extends Node3D

signal foot_planted(world_position: Vector3)

const HEIGHTS := {"hero": 2.45, "walker": 2.14, "officer": 2.40}
const GAIT_LENGTHS := {"hero": 1.72, "walker": 1.14, "officer": 1.34}
const TURN_HYSTERESIS := 0.05
const TURN_SPEED := 28.0
const MAX_WALK_STEP := 0.42
const FOOTSTEP_MIN_TRAVEL := 0.14
const SHOTGUN_MUZZLES := [
	Vector2(0.947, 0.195), Vector2(0.600, 0.375), Vector2(0.081, 0.201), Vector2(0.630, 0.033),
]
const RIFLE_MUZZLES := [
	Vector2(0.936, 0.214), Vector2(0.609, 0.381), Vector2(0.089, 0.207), Vector2(0.656, 0.043),
]

class Frame extends RefCounted:
	var region: Rect2
	var pivot: Vector2
	var muzzle: Vector2
	var head: Vector2
	var boot: Vector2

class Sheet extends RefCounted:
	var texture: Texture2D
	var frames: Array[Frame] = []
	var directions := 4
	var poses := 1
	var contacts: Array[int] = [0]
	var idle := -1
	var scale_height := 0.0

static var _sheets: Dictionary = {}

var _actor: Node3D
var _camera: Camera3D
var _sprite: Sprite3D
var _sheet: Sheet
var _role: String
var _facing := -1
var _view_angle := 0.0
var _frame := -1
var _phase := 0.0
var _gait_length := 1.0
var _walking := false
var _backpedaling := false
var _rest_pose := 0
var _settle_remaining := 0.0
var _idle_delay := 0.0
var _travel_since_footstep := 0.0
var _last_step_position := Vector3.ZERO
var _last_visual_origin := Vector3.ZERO
var _movement_direction := Vector3.ZERO
var _stance := -1
var _planted_foot := Vector3.ZERO
var _foot_shift := Vector3.ZERO
var _hit_time := 0.0
var _recoil_time := 0.0


static func attach(actor: Node3D, role: String, camera: Camera3D) -> Node3D:
	if not HEIGHTS.has(role):
		return null
	var sheet := _load_role(role)
	if sheet == null:
		return null
	var art := new()
	art.name = "Actor Art"
	art._actor = actor
	art._camera = camera
	art._role = role
	art._last_step_position = actor.global_position
	art._last_visual_origin = actor.global_position
	art.top_level = true
	actor.add_child(art)
	art._make_sprite()
	art._set_sheet(sheet)
	return art


static func _load_role(role: String) -> Sheet:
	if _sheets.has(role):
		return _sheets[role]
	var sheet := _load_sheet("res://game/art/motion/" + role, role, true)
	if sheet == null:
		sheet = _load_sheet("res://game/art/" + role, role, false)
	_sheets[role] = sheet
	return sheet


static func _load_sheet(path: String, role: String, motion: bool) -> Sheet:
	if not ResourceLoader.exists(path + ".png", "Texture2D"):
		return null
	var texture := load(path + ".png") as Texture2D
	if texture == null:
		return null
	var pixels := texture.get_image()
	if pixels == null or pixels.is_empty():
		return null
	if pixels.is_compressed() and pixels.decompress() != OK:
		return null
	if not pixels.detect_alpha():
		return null
	pixels.convert(Image.FORMAT_RGBA8)

	var metadata := _read_metadata(path + ".json") if motion else {}
	var sheet := Sheet.new()
	sheet.texture = texture
	if motion:
		sheet.directions = 8
		var poses := _whole_number(metadata.get("poses"), 4, 16)
		sheet.poses = poses if poses > 0 else 4
		sheet.idle = _whole_number(metadata.get("idle"), sheet.poses, sheet.poses)
		sheet.contacts = _contact_rows(metadata.get("contacts"), sheet.poses)
	var grid := Vector2i(sheet.directions, maxi(sheet.poses, sheet.idle + 1)) if motion else Vector2i(2, 2)
	var atlas_size := pixels.get_size()
	if atlas_size.x % grid.x != 0 or atlas_size.y % grid.y != 0:
		return null
	var cell_size := Vector2i(Vector2(atlas_size) / Vector2(grid))
	if cell_size.x < 2 or cell_size.y < 2:
		return null

	var anchor := _normalized_point(metadata.get("anchor"), Vector2(-1.0, -1.0))
	var muzzles: Variant = metadata.get("muzzles")
	var feet: Variant = metadata.get("feet")
	var classic_muzzles := RIFLE_MUZZLES if role == "hero_rifle" else SHOTGUN_MUZZLES
	var contact_heights: Array[float] = []
	for index in grid.x * grid.y:
		var origin := Vector2i(index % grid.x, floori(index / float(grid.x))) * cell_size
		var frame_pixels := pixels.get_region(Rect2i(origin, cell_size))
		var bounds := _silhouette_bounds(frame_pixels)
		if not bounds.has_area():
			return null
		var frame := Frame.new()
		frame.region = Rect2(origin + bounds.position, bounds.size)
		if not role.begins_with("hero"):
			var band_height := maxi(1, roundi(bounds.size.y * 0.15))
			var band := Rect2i(bounds.position, Vector2i(bounds.size.x, band_height))
			var crown := _silhouette_bounds(frame_pixels.get_region(band))
			frame.head = Vector2(origin + bounds.position) + Vector2(crown.position.x + crown.size.x * 0.5, bounds.size.y * 0.12)
		if motion:
			var pivot := anchor * Vector2(cell_size)
			if anchor.x < 0.0:
				pivot = Vector2(cell_size.x * 0.5, bounds.end.y)
			frame.pivot = Vector2(origin) + pivot
			var foot := _estimate_foot(frame_pixels, bounds)
			if feet is Array and index < feet.size():
				foot = _normalized_point(feet[index], foot / Vector2(cell_size)) * Vector2(cell_size)
			frame.boot = Vector2(origin) + foot
			if sheet.contacts.has(floori(index / float(grid.x))):
				contact_heights.append(maxf(1.0, pivot.y - bounds.position.y))
			if role.begins_with("hero"):
				var point := _estimate_muzzle(bounds, index % grid.x, Vector2(cell_size))
				if muzzles is Array and index < muzzles.size():
					point = _normalized_point(muzzles[index], point, 0.05)
				frame.muzzle = Vector2(origin) + point * Vector2(cell_size)
		else:
			var boots := bounds
			boots.size.y = maxi(1, roundi(bounds.size.y * 0.26))
			boots.position.y = bounds.end.y - boots.size.y
			var footprint := _silhouette_bounds(frame_pixels.get_region(boots))
			var center := float(footprint.position.x) + footprint.size.x * 0.5
			frame.pivot = Vector2(origin + bounds.position) + Vector2(center, bounds.size.y)
			frame.muzzle = Vector2(origin) + classic_muzzles[index] * Vector2(cell_size)
		sheet.frames.append(frame)

	if motion:
		contact_heights.sort()
		sheet.scale_height = contact_heights[floori(contact_heights.size() * 0.5)]
		var requested_height: Variant = metadata.get("scale_height")
		if _normalized_component(requested_height) and float(requested_height) >= 0.25:
			sheet.scale_height = float(requested_height) * cell_size.y
	return sheet


static func _read_metadata(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 16384:
		return {}
	var metadata: Variant = JSON.parse_string(file.get_as_text())
	return metadata if metadata is Dictionary else {}


static func _whole_number(value: Variant, minimum: int, maximum: int) -> int:
	if value is float or value is int:
		var number := float(value)
		if number >= minimum and number <= maximum and number == floor(number):
			return int(number)
	return -1


static func _contact_rows(value: Variant, poses: int) -> Array[int]:
	if value is Array and value.size() == 2:
		var first := _whole_number(value[0], 0, poses - 2)
		var second := _whole_number(value[1], first + 1, poses - 1)
		if first >= 0 and second > first:
			return [first, second]
	return [0, floori(poses * 0.5)]


static func _normalized_component(value: Variant, padding := 0.0) -> bool:
	return (value is float or value is int) and float(value) >= -padding and float(value) <= 1.0 + padding


static func _normalized_point(point: Variant, fallback: Vector2, padding := 0.0) -> Vector2:
	if point is Array and point.size() == 2 and _normalized_component(point[0], padding) and _normalized_component(point[1], padding):
		return Vector2(point[0], point[1])
	return fallback


static func _estimate_muzzle(bounds: Rect2i, facing: int, cell_size: Vector2) -> Vector2:
	# Metadata uses exact barrel tips. Keep effects in front of the body even
	# when an alternate atlas has no barrel coordinates.
	var angles := [
		Vector2(0.99, 0.18), Vector2(0.89, 0.31), Vector2(0.62, 0.37), Vector2(0.12, 0.31),
		Vector2(0.01, 0.18), Vector2(0.14, 0.09), Vector2(0.67, 0.03), Vector2(0.86, 0.09),
	]
	return (Vector2(bounds.position) + angles[facing] * Vector2(bounds.size)) / cell_size


static func _estimate_foot(frame: Image, bounds: Rect2i) -> Vector2:
	var sole_height := maxi(1, roundi(bounds.size.y * 0.055))
	var band := Rect2i(bounds.position.x, bounds.end.y - sole_height, bounds.size.x, sole_height)
	var silhouette := _silhouette_bounds(frame.get_region(band))
	return Vector2(band.position.x + silhouette.position.x + silhouette.size.x * 0.5, bounds.end.y)


static func _silhouette_bounds(pixels: Image) -> Rect2i:
	# Discard low alpha matte outside the antialiased silhouette.
	var mask := pixels.get_data()
	var size := pixels.get_size()
	var left := size.x
	var top := size.y
	var right := 0
	var bottom := 0
	for y in size.y:
		var row := y * size.x * 4 + 3
		for x in size.x:
			if mask[row + x * 4] < 16:
				continue
			left = mini(left, x)
			right = maxi(right, x + 1)
			top = mini(top, y)
			bottom = y + 1
	return Rect2i(left, top, maxi(0, right - left), maxi(0, bottom - top))


func _make_sprite() -> void:
	_sprite = Sprite3D.new()
	_sprite.name = "Facing Sprite"
	_sprite.region_enabled = true
	_sprite.transparent = true
	_sprite.shaded = false
	_sprite.double_sided = false
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Sheet frames change every rendered frame.
	_sprite.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_sprite)


func _set_sheet(sheet: Sheet) -> void:
	_sheet = sheet
	_gait_length = _fitted_gait_length()
	_sprite.texture = sheet.texture
	_facing = -1
	_frame = -1
	_stance = -1
	_update_sprite()


func _fitted_gait_length() -> float:
	var nominal := float(GAIT_LENGTHS[_role])
	if _sheet.poses < 2:
		return nominal
	# In the profile facings the foot's visual shift has no pitch foreshortening.
	var spans: Array[float] = []
	for direction in [0, floori(_sheet.directions * 0.5)]:
		for contact_index in _sheet.contacts.size():
			var contact_row := _sheet.contacts[contact_index]
			var next_row := _sheet.contacts[(contact_index + 1) % _sheet.contacts.size()]
			var difference := posmod(next_row - contact_row, _sheet.poses)
			var sample_distance := maxi(1, floori(difference * 0.5))
			var passing_row := (contact_row + sample_distance) % _sheet.poses
			var contact := _sheet.frames[contact_row * _sheet.directions + direction]
			var passing := _sheet.frames[passing_row * _sheet.directions + direction]
			var span := absf((contact.boot.x - contact.pivot.x) - (passing.boot.x - passing.pivot.x))
			spans.append(span / sample_distance)
	spans.sort()
	var stride_length := (spans[1] + spans[2]) * 0.5 * _sheet.poses * float(HEIGHTS[_role]) / _sheet.scale_height
	return clampf(stride_length, nominal * 0.80, nominal * 1.25)


func set_rifle_equipped(equipped: bool) -> bool:
	if _role != "hero":
		return false
	var sheet := _load_role("hero_rifle" if equipped else "hero")
	if sheet == null:
		return false
	if sheet != _sheet:
		_set_sheet(sheet)
	return true


func muzzle_position() -> Vector3:
	_update_sprite(0.0, true)
	var frame := _sheet.frames[_frame]
	var local := (frame.muzzle - frame.pivot) * _sprite.pixel_size
	return global_transform * Vector3(local.x, -local.y, 0.13)


func head_target() -> Transform3D:
	var frame := _sheet.frames[_frame]
	var local := (frame.head - frame.pivot) * _sprite.pixel_size
	var visible_head := to_global(Vector3(local.x, -local.y, 0.0))
	var view := _camera.global_basis.z.normalized()
	var ground_view := view.slide(Vector3.UP).normalized()
	# Keep the painted head at its screen position while putting its hit volume at actor depth.
	var depth := (_actor.global_position - visible_head).dot(ground_view) / maxf(0.05, view.dot(ground_view))
	return Transform3D(global_basis.orthonormalized(), visible_head + view * depth)


func play_hit() -> void:
	_hit_time = 0.14


func play_recoil() -> void:
	_recoil_time = 0.085


func set_motion(_stride: float, _gait: float) -> void:
	var position_now := _actor.global_position
	var movement := position_now - _last_step_position
	_last_step_position = position_now
	movement.y = 0.0
	var distance := movement.length()
	var was_walking := _walking
	_walking = distance > 0.001 and distance < MAX_WALK_STEP
	if distance >= MAX_WALK_STEP:
		_stance = -1
		_foot_shift = Vector3.ZERO
		_travel_since_footstep = 0.0
		_settle_remaining = 0.0
		_idle_delay = 0.0
	if _walking:
		_settle_remaining = 0.0
		_idle_delay = 0.0
		_travel_since_footstep += distance
		_movement_direction = movement / distance
		var forward := -_actor.global_basis.z
		forward.y = 0.0
		var alignment := forward.normalized().dot(_movement_direction)
		_backpedaling = alignment < (-0.25 if _backpedaling else -0.45)
		var signed_distance := -distance if _backpedaling else distance
		var end_phase := _phase + signed_distance / _gait_length
		if _travel_since_footstep >= FOOTSTEP_MIN_TRAVEL and _sheet.poses > 1:
			_emit_crossed_contacts(_phase, end_phase)
		_phase = fposmod(end_phase, 1.0)
	elif was_walking and distance < MAX_WALK_STEP:
		_begin_rest()


func _begin_rest() -> void:
	_travel_since_footstep = 0.0
	var nearest := 1.0
	for row in _sheet.contacts:
		var distance := wrapf(float(row) / _sheet.poses - _phase, -0.5, 0.5)
		if absf(distance) < absf(nearest):
			nearest = distance
			_rest_pose = row
	_settle_remaining = nearest if _sheet.poses > 1 else 0.0
	_idle_delay = 0.045


func _settle_to_rest(delta: float) -> void:
	if not is_zero_approx(_settle_remaining):
		var change := clampf(_settle_remaining, -2.7 * delta, 2.7 * delta)
		_settle_remaining -= change
		_phase = fposmod(_phase + change, 1.0)
		if is_zero_approx(_settle_remaining):
			_phase = float(_rest_pose) / _sheet.poses
	else:
		_idle_delay = maxf(0.0, _idle_delay - delta)


func _emit_crossed_contacts(start: float, finish: float) -> void:
	for row in _sheet.contacts:
		var contact := float(row) / _sheet.poses
		if finish < start:
			contact += ceilf(start - contact) - 1.0
			if contact < finish:
				continue
		else:
			contact += floorf(start - contact) + 1.0
			if contact > finish:
				continue
		foot_planted.emit(_boot_on_floor(row))
		_travel_since_footstep = 0.0


func _boot_on_floor(row: int) -> Vector3:
	var frame := _sheet.frames[row * _sheet.directions + maxi(0, _facing)]
	var boot := (frame.boot - frame.pivot) * (float(HEIGHTS[_role]) / _sheet.scale_height)
	var axes := _camera.global_basis
	var actor_origin := _actor.global_position
	var visible_boot := actor_origin + axes.x * boot.x - axes.y * boot.y + _foot_shift
	var screen := _camera.unproject_position(visible_boot)
	var ray_origin := _camera.project_ray_origin(screen)
	var ray := _camera.project_ray_normal(screen)
	var ground: Variant = Plane(Vector3.UP, actor_origin.y).intersects_ray(ray_origin, ray)
	return ground if ground is Vector3 else actor_origin


func _process(delta: float) -> void:
	_hit_time = maxf(0.0, _hit_time - delta)
	_recoil_time = maxf(0.0, _recoil_time - delta)
	_sprite.modulate = Color.WHITE.lerp(Color(1.22, 0.62, 0.54), _hit_time / 0.14)
	if not _walking:
		_settle_to_rest(delta)
	_update_sprite(delta)


func _update_sprite(delta := 0.0, instant_turn := false) -> void:
	var camera_axes := _camera.global_basis.orthonormalized()
	var direction := -_actor.global_basis.z
	direction.y = 0.0
	var origin := _actor.global_position
	var projected := _camera.unproject_position(origin + direction) - _camera.unproject_position(origin)
	var angle := projected.angle()
	if _facing < 0 or instant_turn:
		_view_angle = angle
	else:
		_view_angle = rotate_toward(_view_angle, angle, delta * TURN_SPEED)
	var arc := TAU / _sheet.directions
	if _facing < 0 or instant_turn or absf(wrapf(_view_angle - _facing * arc, -PI, PI)) > arc * 0.5 + TURN_HYSTERESIS:
		_facing = posmod(roundi(_view_angle / arc), _sheet.directions)

	var pose := floori(_phase * _sheet.poses)
	if not _walking and is_zero_approx(_settle_remaining) and _idle_delay <= 0.0:
		pose = _sheet.idle if _sheet.idle >= 0 else _rest_pose
	var frame_index := pose * _sheet.directions + _facing
	if frame_index != _frame:
		_apply_frame(frame_index)

	var rock := _actor.rotation.z - projected.normalized().x * (_recoil_time / 0.085) * 0.047
	_update_foot_plant(pose, camera_axes, origin, delta)
	global_transform = Transform3D(camera_axes * Basis(Vector3.BACK, rock), origin + _foot_shift)


func _update_foot_plant(pose: int, camera_axes: Basis, origin: Vector3, delta: float) -> void:
	var target := Vector3.ZERO
	if _walking and _sheet.poses > 1 and absf(_actor.rotation.z) < 0.08:
		var frame := _sheet.frames[_frame]
		var pixels := (frame.boot - frame.pivot) * _sprite.pixel_size
		var foot := origin + camera_axes.x * pixels.x - camera_axes.y * pixels.y
		var second_foot := int(pose >= _sheet.contacts[1] or pose < _sheet.contacts[0])
		var stance := _facing * _sheet.contacts.size() + second_foot
		if stance != _stance:
			_stance = stance
			_planted_foot = foot
		var drift := _planted_foot - foot
		# Ease a small correction over each stance. Full compensation would
		# hold the entire image in place until it jumped to the next pose.
		target = camera_axes.x * clampf(drift.dot(camera_axes.x) * 0.65, -0.13, 0.13)
		target += camera_axes.y * clampf(drift.dot(camera_axes.y) * 0.65, -0.045, 0.045)
	else:
		_stance = -1
	if delta <= 0.0:
		return
	var shift := _foot_shift.lerp(target, 1.0 - exp(-22.0 * delta))
	if _walking:
		var projected_movement := _movement_direction - camera_axes.z * _movement_direction.dot(camera_axes.z)
		var screen_forward := projected_movement.normalized()
		var moved := maxf(0.0, (origin - _last_visual_origin).dot(screen_forward))
		var correction := (shift - _foot_shift).dot(screen_forward)
		# Never let the stance correction pull the visible body backwards.
		shift += screen_forward * maxf(0.0, -moved * 0.72 - correction)
	_foot_shift = shift
	_last_visual_origin = origin


func _apply_frame(index: int) -> void:
	_frame = index
	var frame := _sheet.frames[index]
	var height := _sheet.scale_height if _sheet.poses > 1 else frame.region.size.y
	_sprite.region_rect = frame.region
	_sprite.pixel_size = float(HEIGHTS[_role]) / height
	var offset := frame.pivot - frame.region.get_center()
	_sprite.offset = Vector2(-offset.x, offset.y)
