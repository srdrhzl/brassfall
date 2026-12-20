extends Node3D

signal body_settled(at: Vector3, axis: Vector3)

signal piece_landed(point: Vector3, velocity: Vector3, force: float, surface: StringName)

enum Part { LEFT_ARM = 3, RIGHT_ARM = 5, LEFT_LEG = 7, RIGHT_LEG = 9 }

const WALKER_ART := preload("res://game/art/death/walker.tres")
const OFFICER_ART := preload("res://game/art/death/officer.tres")
const CELL := Vector2(192, 204)
const ANCHOR_SPAN := 120.0
# Atlas anchors lie at y=36 and y=156. Frontal segments precede rear segments.
const WIDTHS := [0.76, 0.37, 0.30, 0.25, 0.30, 0.25, 0.35, 0.33, 0.35, 0.33]
const PART_JOINTS := [
	Vector2i(0, 1), Vector2i(2, 3),
	Vector2i(4, 5), Vector2i(5, 6), Vector2i(7, 8), Vector2i(8, 9),
	Vector2i(10, 11), Vector2i(11, 12), Vector2i(13, 14), Vector2i(14, 15),
]
const POSE_TIMES := [0.0, 0.22, 0.47, 0.68, 0.86]
const REPLACE_TIME := 0.07
const DETACH_TIME := 0.13
const HEAD_PART := 1
const BURST_LIFETIME := 1.54
const SHADOW_CODE := """
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_disabled;

uniform float opacity = 1.0;

void fragment() {
	float radius = length(UV * 2.0 - 1.0);
	ALBEDO = vec3(0.052, 0.037, 0.030);
	ALPHA = opacity * 0.48 * (1.0 - smoothstep(0.30, 1.0, radius));
}
"""

class BurstPiece:
	var mesh: MeshInstance3D
	var drift: Vector3
	var spin: Vector3
	var radius: float

var reported_contact := false
var landed := false
var head_destroyed := false
var burst_debris: Node3D
var loose_limb: Node3D

static var _shadow_shader: Shader
static var _shadow_material: ShaderMaterial
static var _shadow_plane: PlaneMesh
static var _fragment_mesh: PrismMesh
static var _fragment_materials: Array[StandardMaterial3D] = []

var _burst_age := 0.0
var _burst_touched_ground := false
var _burst_pieces: Array[BurstPiece] = []

var _actor: Node3D
var _peer_actor := false
var _rig: Node3D
var _native_motion: Node3D
var _shadow_locked:=false
var _camera: Camera3D
var _origin: Vector3
var _fall_axis: Vector3
var _side_axis: Vector3
var _impact: Vector3
var _poses: Array[PackedVector3Array] = []
var _parts: Array[Sprite3D] = []
var _shadow: MeshInstance3D
var _limb_shadow: MeshInstance3D
var _scale := 1.0
var _elapsed := 0.0
var _lifetime := 0.0
var _mirror := 1.0
var _rear_at_rest := false
var _view_offset := 0
var _severed := -1
var _loose_center: Vector3
var _loose_velocity: Vector3
var _loose_axis: Vector3
var _loose_span := 0.0
var _loose_spin := 0.0
var _loose_landed := false
var _missing_part := -1
var _native_death_time := 0.0
var burned_out := false
var _limb_only := false
var _loose_initial_axis: Vector3
var _ember42

func follow_embers42(patch:RefCounted)->void:
	_ember42=patch
	if is_instance_valid(_native_motion):_update_native_shadow(1.)
	if reported_contact and is_instance_valid(_shadow):
		_ember42.settle(_shadow.global_position,_fall_axis)


static func spawn(parent: Node3D, actor: Node3D, camera: Camera3D, officer: bool, direction: Vector3, hit_point: Vector3, severed: int, random: RandomNumberGenerator, missing_leg := 0, motion: Node3D = null, head_center := Vector3.INF, peer := false, burned := false) -> Node3D:
	var death := new()
	death.burned_out = burned
	death.name = "Death Visual"
	death._actor = actor
	death._camera = camera
	death._origin = actor.global_position
	death._impact = Vector3(direction.x, 0.0, direction.z).normalized()
	var forward := -actor.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	if death._impact.is_zero_approx():
		death._impact = -forward
	var side := Vector3.UP.cross(death._impact)
	var hit_side := (hit_point - death._origin).dot(side) if hit_point.is_finite() else 0.0
	death._mirror = signf(hit_side) if absf(hit_side) > 0.12 else (-1.0 if random.randf() < 0.5 else 1.0)
	death._fall_axis = (death._impact + side * death._mirror * random.randf_range(0.23, 0.65)).normalized()
	death._side_axis = Vector3.UP.cross(death._fall_axis)
	death._rear_at_rest = forward.dot(death._fall_axis) > 0.12
	death._view_offset = 10 if death._rear_at_rest else 0
	death._scale = 1.12 if officer else 1.0
	death._lifetime = random.randf_range(7.0, 8.6)
	death.head_destroyed = head_center.is_finite()
	death._severed = -1 if death.head_destroyed else severed
	if missing_leg != 0:
		death._missing_part = Part.LEFT_LEG if missing_leg < 0 else Part.RIGHT_LEG
		if death._missing_part == death._severed:
			death._severed = -1
	death._loose_spin = death._mirror * random.randf_range(4.0, 6.5)
	# The collapse is animated every frame, not every physics tick.
	death.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(death)
	# The actor stays in the scene tree. Avoid detaching the whole rig,
	# its equipment and its animation player just to change owners.
	death._peer_actor = peer and actor.get_parent() == parent
	if death._peer_actor:
		actor.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	else:
		actor.reparent(death)
	var native_available := is_instance_valid(motion) and motion.has_method("play_death")
	if death.head_destroyed:
		death._spawn_head_burst(head_center, officer, random)
		native_available = native_available and motion.has_method("set_head_lost") and motion.call("set_head_lost") == true
	if native_available:
		if burned:
			death._native_death_time = float(motion.call("play_death", direction, missing_leg != 0, true))
		else:
			death._native_death_time = float(motion.call("play_death", direction, missing_leg != 0))
	if death._native_death_time > 0.0:
		death._native_motion = motion
		death._detach_native_hit(actor, motion, officer)
		for child in actor.get_children():
			if child is Label3D:
				child.hide()
		death._shadow = death._make_shadow()
		return death
	death._rig = Node3D.new()
	death._rig.name = "Collapse Rig"
	death.add_child(death._rig)
	death._rig.visible = false
	death._make_poses()
	if missing_leg != 0:
		death._elapsed = POSE_TIMES[2]
	elif death.head_destroyed:
		death._elapsed = REPLACE_TIME
	death._make_parts(OFFICER_ART if officer else WALKER_ART)
	death._shadow = death._make_shadow()
	if death.head_destroyed:
		death._process(0.0)
	return death


func _detach_native_hit(actor: Node3D, motion: Node3D, officer: bool) -> void:
	if _severed < 0 or not motion.has_method("limb_segment"):
		return
	var left := _severed in [Part.LEFT_ARM, Part.LEFT_LEG]
	var arm := _severed in [Part.LEFT_ARM, Part.RIGHT_ARM]
	var side := -1.0 if left else 1.0
	var name_prefix := "left" if left else "right"
	var part := StringName(name_prefix + ("_arm" if arm else "_leg"))
	var joints: PackedVector3Array = motion.call("limb_segment", part)
	if joints.size() != 2:
		return
	var source: MeshInstance3D = motion.call("limb_mesh", part)
	var detached := spawn_lost_limb(self, _camera, _origin.y, officer, _severed, actor.global_basis.x * side, joints, _impact, source)
	loose_limb = detached.get("loose_limb")
	detached.connect("piece_landed", piece_landed.emit)
	motion.call("set_limb_lost", part)


static func spawn_lost_limb(parent: Node3D, camera: Camera3D, floor_y: float, officer: bool, part_index: int, side_axis: Vector3, segment: PackedVector3Array, direction: Vector3, source: MeshInstance3D) -> Node3D:
	var limb := new()
	limb.name = "Detached Limb"
	limb._limb_only = true
	# Both the skinned part and its flat fallback use these endpoints. An invalid
	# segment must never be used to stretch a sprite across the arena.
	if segment.size() != 2 or not segment[0].is_finite() or not segment[1].is_finite() or segment[0].distance_squared_to(segment[1]) > 9.0:
		parent.add_child(limb)
		limb.set_process(false)
		limb.queue_free()
		return limb
	limb._severed = part_index
	limb._camera = camera
	limb._origin = Vector3(segment[0].x, floor_y, segment[0].z)
	limb._scale = 1.12 if officer else 1.0
	limb._lifetime = 7.5
	limb._side_axis = side_axis.normalized()
	limb._impact = direction.slide(Vector3.UP).normalized()
	limb._fall_axis = limb._impact if not limb._impact.is_zero_approx() else limb._side_axis.cross(Vector3.UP).normalized()
	limb._loose_spin = 5.4
	limb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(limb, true)
	limb._rig = Node3D.new()
	limb.add_child(limb._rig)
	var pivot := (segment[0] + segment[1]) * 0.5
	var part := limb._bake_limb(source, pivot)
	if part == null:
		part = limb._make_part(OFFICER_ART if officer else WALKER_ART, part_index, 0)
		limb._rig.add_child(part)
	limb._separate(part, segment[0], segment[1])
	limb._loose_velocity = limb._impact * 0.65 + side_axis * 2.9 + Vector3.UP * 1.42
	limb._advance_limb(0.0, 1.0)
	return limb


func _bake_limb(source: MeshInstance3D, pivot: Vector3) -> Node3D:
	if not is_instance_valid(source) or source.skin == null or DisplayServer.get_name() == "headless":
		return null
	var source_world := source.global_transform
	if not source_world.is_finite() or not pivot.is_finite():
		return null
	var baked := source.bake_mesh_from_current_skeleton_pose()
	if baked == null or baked.get_surface_count() == 0:
		return null
	# Source assets have different units. Check the posed box in world space
	# around the joint midpoint, before placing it under the rotating holder.
	var bounds := source_world * baked.get_aabb()
	if not bounds.position.is_finite() or not bounds.size.is_finite() or bounds.size.length_squared() <= 0.000001:
		return null
	var farthest := (bounds.get_center() - pivot).abs() + bounds.size * 0.5
	if not farthest.is_finite() or farthest.length_squared() > 2.5 * 2.5:
		return null
	var holder := Node3D.new()
	_rig.add_child(holder)
	holder.global_position = pivot
	var part := MeshInstance3D.new()
	part.mesh = baked
	for surface in baked.get_surface_count():
		part.set_surface_override_material(surface, source.get_active_material(surface))
	holder.add_child(part)
	part.global_transform = source_world
	return holder


func _spawn_head_burst(center: Vector3, officer: bool, random: RandomNumberGenerator) -> void:
	if _fragment_mesh == null:
		_fragment_mesh = PrismMesh.new()
		_fragment_mesh.left_to_right = 0.38
		for color in [Color("#792327"), Color("#9d3635"), Color("#bb7e65"), Color("#3a4540")]:
			var material := StandardMaterial3D.new()
			material.albedo_color = color
			material.roughness = 0.87
			_fragment_materials.append(material)
	burst_debris = Node3D.new()
	burst_debris.name = "Head Burst"
	add_child(burst_debris)
	for index in 8:
		var piece := BurstPiece.new()
		piece.mesh = MeshInstance3D.new()
		piece.mesh.mesh = _fragment_mesh
		var color_index := (3 if officer else 2) if index < 2 else index % 3
		piece.mesh.material_override = _fragment_materials[color_index]
		piece.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		burst_debris.add_child(piece.mesh)
		piece.radius = random.randf_range(0.068, 0.114)
		piece.mesh.scale = Vector3(1.0, 0.58, random.randf_range(0.94, 1.46)) * piece.radius
		var angle := TAU * index / 8.0 + random.randf_range(-0.20, 0.20)
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		piece.mesh.global_position = center + outward * 0.055
		piece.mesh.rotation = Vector3(index * 0.6, angle, index * 1.3)
		piece.drift = outward * random.randf_range(0.98, 2.7) + _impact * 1.42 + Vector3.UP * random.randf_range(0.5, 2.65)
		piece.spin = Vector3(random.randf_range(-7.0, 7.0), random.randf_range(-8.0, 8.0), random.randf_range(-6.0, 6.0))
		_burst_pieces.append(piece)


func _advance_head_burst(delta: float) -> void:
	_burst_age += delta
	if _burst_age >= BURST_LIFETIME:
		burst_debris.queue_free()
		burst_debris = null
		_burst_pieces.clear()
		return
	for piece in _burst_pieces:
		piece.drift.y -= delta * 13.6
		var position_next := piece.mesh.global_position + piece.drift * delta
		var floor_height := _origin.y + piece.radius * 0.27
		if position_next.y <= floor_height:
			position_next.y = floor_height
			if not _burst_touched_ground:
				_burst_touched_ground = true
				piece_landed.emit(position_next, piece.drift, 0.78, &"head")
			piece.drift.y = -piece.drift.y * 0.16 if piece.drift.y < -1.1 else 0.0
			piece.drift.x *= exp(-delta * 18.0)
			piece.drift.z *= exp(-delta * 18.0)
			piece.spin *= exp(-delta * 14.0)
		piece.mesh.global_position = position_next
		piece.mesh.rotation += piece.spin * delta
		if _burst_age > BURST_LIFETIME - 0.30:
			piece.mesh.scale *= maxf(0.0, 1.0 - delta * 8.0)


func _make_poses() -> void:
	# Shoulder and hip are shared by the trunk and limbs. The two boot
	# contacts persist through the buckle before the limbs slide or fold.
	var size := 1.05 if _rear_at_rest else 0.96
	var reach := 0.10 if _rear_at_rest else -0.54
	_poses.append(_pose(
		Vector3(0, 1.08, 0), Vector3(0, 1.82, -0.11), Vector3(0, 2.23, -0.16),
		Vector3(0.43, 1.59, reach * 0.45), Vector3(0.47, 1.40, reach),
		Vector3(-0.36, 1.59, reach * 0.32), Vector3(-0.41, 1.35, reach * 0.83),
		Vector3(0.23, 0.62, 0.06), Vector3(0.24, 0.14, -0.16),
		Vector3(-0.25, 0.58, 0.15), Vector3(-0.24, 0.14, 0.20)))
	_poses.append(_pose(
		Vector3(0.03, 0.73, 0.12), Vector3(0.08, 1.44, 0.31), Vector3(0.11, 1.80, 0.46),
		Vector3(0.60, 1.08, 0.24), Vector3(0.72, 0.81, 0.29),
		Vector3(-0.59, 1.19, 0.20), Vector3(-0.74, 1.02, 0.37),
		Vector3(0.29, 0.27, -0.33 * size), Vector3(0.24, 0.13, -0.16),
		Vector3(-0.29, 0.35, -0.16 * size), Vector3(-0.24, 0.13, 0.20)))
	_poses.append(_pose(
		Vector3(0.11, 0.32, 0.36), Vector3(0.20, 0.68, 0.98 * size), Vector3(0.30, 0.90, 1.32 * size),
		Vector3(0.60, 0.26, 0.89), Vector3(0.78, 0.12, 1.15),
		Vector3(-0.49, 0.30, 0.94), Vector3(-0.67, 0.15, 1.18),
		Vector3(0.30, 0.15, -0.24), Vector3(0.45, 0.12, -0.71),
		Vector3(-0.33, 0.31, -0.06), Vector3(-0.27, 0.12, -0.52)))
	_poses.append(_pose(
		Vector3(0.13, 0.18, 0.39), Vector3(0.26, 0.19, 1.06 * size), Vector3(0.37, 0.21, 1.47 * size),
		Vector3(0.63, 0.12, 0.73), Vector3(0.85, 0.11, 0.96),
		Vector3(-0.39, 0.12, 1.02), Vector3(-0.57, 0.10, 1.31),
		Vector3(0.36, 0.12, -0.20), Vector3(0.53, 0.12, -0.68),
		Vector3(-0.39, 0.14, -0.05), Vector3(-0.45, 0.11, -0.48)))
	_poses.append(_pose(
		Vector3(0.14, 0.17, 0.40), Vector3(0.26, 0.18, 1.07 * size), Vector3(0.39, 0.15, 1.47 * size),
		Vector3(0.67, 0.11, 0.71), Vector3(0.87, 0.10, 0.97),
		Vector3(-0.42, 0.11, 1.02), Vector3(-0.62, 0.09, 1.26),
		Vector3(0.37, 0.11, -0.21), Vector3(0.55, 0.11, -0.67),
		Vector3(-0.39, 0.13, -0.08), Vector3(-0.48, 0.10, -0.50)))


func _pose(hip: Vector3, chest: Vector3, crown: Vector3,
		elbow_a: Vector3, palm_a: Vector3, elbow_b: Vector3, palm_b: Vector3,
		knee_a: Vector3, foot_a: Vector3, knee_b: Vector3, foot_b: Vector3) -> PackedVector3Array:
	var spine := (chest - hip).normalized()
	var neck := chest.lerp(crown, 0.18)
	var shoulder := chest - spine * 0.10
	var shoulder_side := Vector3(0.27, 0.0, -spine.x * 0.12)
	var hips_side := Vector3(0.16, 0, 0.0)
	return PackedVector3Array([
		chest, hip, crown, neck,
		shoulder + shoulder_side, elbow_a, palm_a,
		shoulder - shoulder_side, elbow_b, palm_b,
		hip + hips_side, knee_a, foot_a, hip - hips_side, knee_b, foot_b,
	])


func _make_parts(atlas: Texture2D) -> void:
	for index in PART_JOINTS.size():
		var part := _make_part(atlas, index, _view_offset)
		part.visible = index != _missing_part and not (head_destroyed and index == HEAD_PART)
		_rig.add_child(part)
		_parts.append(part)


func _make_part(atlas: Texture2D, index: int, view_offset: int) -> Sprite3D:
	var part := Sprite3D.new()
	part.name = "Body Part %d" % index
	part.texture = atlas
	part.region_enabled = true
	var cell := index + view_offset
	part.region_rect = Rect2(Vector2(cell % 5, floori(cell / 5.0)) * CELL, CELL)
	part.pixel_size = 1.0 / ANCHOR_SPAN
	part.offset.y = -6.0
	part.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	part.double_sided = false
	part.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part


func _make_shadow() -> MeshInstance3D:
	if _shadow_shader == null:
		_shadow_shader = Shader.new()
		_shadow_shader.code = SHADOW_CODE
		_shadow_plane = PlaneMesh.new()
		_shadow_plane.size = Vector2.ONE
		_shadow_material = ShaderMaterial.new()
		_shadow_material.shader = _shadow_shader
	var shadow := MeshInstance3D.new()
	shadow.name = "Ground Contact"
	shadow.mesh = _shadow_plane
	shadow.material_override = _shadow_material
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _rig == null: add_child(shadow)
	else: _rig.add_child(shadow)
	return shadow


func _process(delta: float) -> void:
	_elapsed += delta
	if landed and not reported_contact and not _limb_only and is_instance_valid(_shadow):
		reported_contact = true
		body_settled.emit(_shadow.global_position, _fall_axis)
	if is_instance_valid(burst_debris):
		_advance_head_burst(delta)
	if _elapsed >= _lifetime:
		retire()
		return
	var opacity := 1.0
	if _limb_only:
		_advance_limb(delta, opacity)
		landed = _loose_landed
		return
	if _native_death_time > 0.0:
		landed = _elapsed >= _native_death_time
		if not _shadow_locked:
			_update_native_shadow(opacity)
			if landed and _elapsed > _native_death_time + .08 and _native_motion is Node3D:
				var player:=_native_motion.get("animation") as AnimationPlayer
				_shadow_locked=is_instance_valid(player) and not player.is_playing()
		return
	if _elapsed < REPLACE_TIME:
		return
	if not _rig.visible:
		_actor.hide()
		_actor.queue_free()
		_rig.visible = true
	if landed and (_severed < 0 or (_loose_landed and _loose_velocity.length_squared() < 0.002)) and _elapsed < _lifetime - 0.70:
		return
	landed = _elapsed >= POSE_TIMES[-1]
	var stage := 0
	while stage < POSE_TIMES.size() - 2 and _elapsed >= POSE_TIMES[stage + 1]:
		stage += 1
	var progress := inverse_lerp(POSE_TIMES[stage], POSE_TIMES[stage + 1], _elapsed)
	progress = smoothstep(0.0, 1.0, progress)
	var loss := _severed >= 0 and _elapsed >= DETACH_TIME
	for index in _parts.size():
		var joints: Vector2i = PART_JOINTS[index]
		var start := _joint(joints.x, stage, progress)
		var finish := _joint(joints.y, stage, progress)
		var part := _parts[index]
		if loss and index == _severed:
			if not is_instance_valid(loose_limb):
				_separate(part, start, finish)
			_advance_limb(delta, opacity)
		else:
			_place_part(part, start, finish, WIDTHS[index] * _scale, opacity, _layer(index))
	_update_shadow(stage, progress, opacity)


func retire() -> void:
	if is_queued_for_deletion(): return
	if _ember42!=null:_ember42.archived=true
	if not _limb_only and not reported_contact and is_instance_valid(_shadow):
		reported_contact=true
		body_settled.emit(_shadow.global_position,_fall_axis)
	if is_instance_valid(_native_motion) and get_parent().has_method("archive_body"):
		var animator: AnimationPlayer=_native_motion.get("animation")
		if animator.is_playing():
			animator.seek(animator.current_animation_length,true)
		# Early retirement under crowd pressure may fast-forward a fall.
		# Pin the fire to the exact pose passed to the static mesh baker.
		if _ember42!=null:_update_native_shadow(1.)
		get_parent().call("archive_body",_native_motion)
	if _peer_actor and is_instance_valid(_actor):
		_actor.queue_free()
	queue_free()

func _joint(index: int, stage: int, progress: float) -> Vector3:
	var local: Vector3 = _poses[stage][index].lerp(_poses[stage + 1][index], progress)
	return _origin + (_fall_axis * local.z + _side_axis * local.x * _mirror + Vector3.UP * local.y) * _scale


func _layer(index: int) -> float:
	# At intersecting joints, keep sleeves above the torso only on the near side.
	if index == 1:
		return 0.018
	if index < 2:
		return 0.0
	var near_side := _side_axis.dot(_camera.global_basis.z) * _mirror > 0.0
	var first_side := index in [2, 3, 6, 7]
	var is_near := first_side == near_side
	var distal := (index % 2) == 1
	return (0.034 if is_near else -0.034) + (0.006 if distal else 0.0)


func _place_part(part: Sprite3D, start: Vector3, finish: Vector3, width: float, opacity: float, layer: float) -> void:
	var normal := _camera.global_basis.z
	var axis := start - finish
	var projected := axis.slide(normal)
	var span := maxf(projected.length(), axis.length() * 0.21)
	var up := projected.normalized() if not projected.is_zero_approx() else _camera.global_basis.y
	var across := up.cross(normal)
	var part_basis := Basis(across * (width * ANCHOR_SPAN / 124.0), up * span, normal)
	part.global_transform = Transform3D(part_basis, (start + finish) * 0.5 + normal * layer)
	part.modulate = Color(0.96, 0.92, 0.89, opacity)


func _separate(part: Node3D, start: Vector3, finish: Vector3) -> void:
	loose_limb = part
	part.name = "Detached Leg" if _severed >= 7 else "Detached Arm"
	_loose_center = (start + finish) * 0.5
	_loose_axis = (start - finish).normalized()
	_loose_initial_axis = _loose_axis
	_loose_span = start.distance_to(finish)
	var throw_side := 1.0 if _severed in [3, 7] else -1.0
	_loose_velocity = _impact * 1.05 + _side_axis * _mirror * throw_side * 3.25 + Vector3.UP * 1.55
	_limb_shadow = _make_shadow()


func _advance_limb(delta: float, opacity: float) -> void:
	if not _loose_landed:
		_loose_velocity.y -= delta * 10.4
		_loose_center += _loose_velocity * delta
		_loose_axis = _loose_axis.rotated(_fall_axis, _loose_spin * delta).normalized()
		var floor_height := _origin.y + 0.11 + absf(_loose_axis.y) * _loose_span * 0.5
		if _loose_velocity.y <= 0.0 and _loose_center.y <= floor_height:
			_loose_landed = true
			_loose_center.y = floor_height
			piece_landed.emit(Vector3(_loose_center.x, _origin.y, _loose_center.z), _loose_velocity, 0.84, &"bone")
	else:
		var flat := _loose_axis.slide(Vector3.UP).normalized()
		if flat.is_zero_approx():
			flat = _side_axis
		_loose_axis = _loose_axis.lerp(flat, 1.0 - exp(-delta * 15.0)).normalized()
		_loose_center.y = _origin.y + 0.11 + absf(_loose_axis.y) * _loose_span * 0.5
		_loose_velocity.y = 0.0
		_loose_center += _loose_velocity * delta
		_loose_velocity *= exp(-delta * 13.0)
	var extent := _loose_axis * _loose_span * 0.5
	if loose_limb is Sprite3D:
		_place_part(loose_limb as Sprite3D, _loose_center + extent, _loose_center - extent, WIDTHS[_severed] * _scale, opacity, 0.04)
	else:
		var rotation_from_start := Basis(Quaternion(_loose_initial_axis, _loose_axis))
		loose_limb.global_transform = Transform3D(rotation_from_start, _loose_center)
	_limb_shadow.global_position = Vector3(_loose_center.x, _origin.y + 0.023, _loose_center.z)
	_limb_shadow.rotation.y = atan2(_loose_axis.x, _loose_axis.z)
	_limb_shadow.scale = Vector3(WIDTHS[_severed] * 1.55, 1.0, _loose_span * 1.60) * _scale


func _update_native_shadow(opacity: float) -> void:
	if _native_motion.has_method("torso_segment"):
		var torso: PackedVector3Array = _native_motion.call("torso_segment")
		if torso.size() == 2:
			var contact := torso[0].lerp(torso[1], 0.48)
			var spine := (torso[1] - torso[0]).slide(Vector3.UP)
			if spine.length_squared() > 0.04:
				_fall_axis = spine.normalized()
			var extension := 1.0 - smoothstep(0.29, 0.96, contact.y - _origin.y)
			_place_shadow(contact, extension, opacity)
			return
	var extension := smoothstep(0.13, minf(1.15, _native_death_time), _elapsed)
	_place_shadow(_origin + _fall_axis * extension * 0.47, extension, opacity)


func _update_shadow(stage: int, progress: float, opacity: float) -> void:
	var contact := _joint(1, stage, progress).lerp(_joint(0, stage, progress), 0.23)
	var extension := smoothstep(0.13, 0.70, _elapsed)
	_place_shadow(contact, extension, opacity)


func _place_shadow(contact: Vector3, extension: float, opacity: float) -> void:
	if _ember42!=null:_ember42.trace(contact,_fall_axis)
	_shadow.global_position = Vector3(contact.x, _origin.y + 0.019, contact.z)
	_shadow.rotation.y = atan2(_fall_axis.x, _fall_axis.z)
	_shadow.scale = Vector3(lerpf(1.10, 1.43, extension), 1.0, lerpf(0.91, 2.92, extension)) * _scale
