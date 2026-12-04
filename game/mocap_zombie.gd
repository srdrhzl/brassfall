extends Node3D

signal foot_planted(at: Vector3)

const WALKER_PATH := "res://game/art/zombie_mocap.glb"
const OFFICER_PATH := "res://game/art/officer_mocap.glb"
const MODEL_SCALE := 1.24
# Median backward movement of the supporting ankle or hand in each in-place clip.
const MOVEMENT_SPEEDS := {&"walk": 0.187, &"chase": 0.448, &"crawl": 0.167}
const HIT_REACTION_DURATION := 0.32
# The strike ends on frame 72 of the 30 fps crawl loop.
const CRAWL_STRIKE_END_IN_LOOP := 71.0 / 30.0
# Measured ankle heights above the ground in the walk and chase clips.
const FOOT_PLANT_HEIGHT := 0.205
const FOOT_LIFT_HEIGHT := 0.238

var model: Node3D
var animation: AnimationPlayer
var skeleton: Skeleton3D
var hands := PackedInt32Array()
var _feet := PackedInt32Array()
var _foot_lifted := PackedByteArray([0, 0])
var head_parts: Node3D
var _head_center: Node3D
var _neck_stump: Node3D
var _hips_index := -1
var _neck_index := -1
var _spine_index := -1
var _reaction_axis := Vector3.ZERO
var _reaction_time := 0.0
var _reaction_strength := 0.0
var _unmodified_spine := Quaternion.IDENTITY
var _reaction_applied := false
var clip: StringName = &"idle"
var dead := false
var collapse_left := 0.0
var has_crawl_strike := false


static func attach(actor: Node3D, officer: bool) -> Node3D:
	var path := OFFICER_PATH if officer else WALKER_PATH
	if not ResourceLoader.exists(path, "PackedScene"):
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var instance := scene.instantiate() as Node3D
	if instance == null:
		return null
	var players := instance.find_children("*", "AnimationPlayer", true, false)
	var rigs := instance.find_children("*", "Skeleton3D", true, false)
	if players.is_empty() or rigs.is_empty():
		instance.free()
		return null
	var source := players[0] as AnimationPlayer
	for name in [&"idle", &"walk", &"chase", &"melee", &"crawl", &"walk_to_crawl", &"death_back"]:
		if not source.has_animation(name):
			instance.free()
			return null

	var rig := new()
	rig.name = "Mocap Infected"
	rig.model = instance
	rig.animation = source
	rig.skeleton = rigs[0] as Skeleton3D
	rig.scale = Vector3.ONE * MODEL_SCALE
	rig.add_child(instance)
	actor.add_child(rig)
	rig._initialize_clips()
	return rig


func _initialize_clips() -> void:
	for name in [&"idle", &"walk", &"chase", &"crawl"]:
		if animation.has_animation(name):
			animation.get_animation(name).loop_mode = Animation.LOOP_LINEAR
	for name in [&"melee", &"crawl_melee", &"walk_to_crawl", &"death_back", &"death_hit_back", &"crawl_death"]:
		if animation.has_animation(name):
			animation.get_animation(name).loop_mode = Animation.LOOP_NONE
	var left := _find_bone([&"LeftHandMiddle3", &"LeftHandMiddle2", &"LeftHand"])
	var right := _find_bone([&"RightHandMiddle3", &"RightHandMiddle2", &"RightHand"])
	hands = PackedInt32Array([left, right])
	_feet = PackedInt32Array([skeleton.find_bone("LeftFoot"), skeleton.find_bone("RightFoot")])
	head_parts = model.find_child("HeadParts", true, false) as Node3D
	_head_center = model.find_child("HeadCenter", true, false) as Node3D
	_neck_stump = model.find_child("NeckStump", true, false) as Node3D
	_hips_index = skeleton.find_bone("Hips")
	_neck_index = skeleton.find_bone("Neck")
	_spine_index = skeleton.find_bone("Spine")
	has_crawl_strike = animation.has_animation(&"crawl_melee")
	if _neck_stump != null:
		_neck_stump.hide()
	for name in ["LeftStump", "RightStump", "LeftArmStump", "RightArmStump"]:
		var stump := model.find_child(name, true, false) as Node3D
		if stump != null:
			stump.hide()
	animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	animation.play(clip)
	animation.advance(0.0)
	set_process(false)


func _find_bone(candidates: Array) -> int:
	for name: StringName in candidates:
		var index := skeleton.find_bone(name)
		if index >= 0:
			return index
	return -1


static func ground_speed(state: StringName, playback_rate: float) -> float:
	return float(MOVEMENT_SPEEDS[state]) * MODEL_SCALE * playback_rate


func locomote(state: StringName, speed: float, delta: float) -> void:
	if collapse_left > 0.0:
		collapse_left = maxf(0.0, collapse_left - delta)
		_advance_pose(delta)
		return
	if not animation.has_animation(state):
		state = &"chase"
	var pace := 1.0
	if MOVEMENT_SPEEDS.has(state):
		pace = speed / ground_speed(state, 1.0)
	var was_upright := clip == &"walk" or clip == &"chase"
	# Keep blend time running when the locomotion clip is stopped.
	animation.speed_scale = 1.0
	if state != clip:
		var resumes_crawl := state == &"crawl" and clip == &"crawl_melee"
		clip = state
		animation.play(state, 0.11 if state == &"crawl" else 0.20, pace)
		if resumes_crawl:
			animation.seek(CRAWL_STRIKE_END_IN_LOOP)
	elif not is_equal_approx(animation.get_playing_speed(), pace):
		animation.play(state, -1.0, pace)
	_advance_pose(delta)
	if speed > 0.004 and (state == &"walk" or state == &"chase"):
		_step_contacts(was_upright)


func _step_contacts(continued: bool) -> void:
	var floor_height := global_position.y
	for i in _feet.size():
		if _feet[i] < 0:
			continue
		var at := skeleton.to_global(skeleton.get_bone_global_pose(_feet[i]).origin)
		var was_lifted := continued and _foot_lifted[i] == 1
		var threshold := FOOT_PLANT_HEIGHT if was_lifted else FOOT_LIFT_HEIGHT
		var lifted := at.y - floor_height > threshold
		if was_lifted and not lifted:
			at.y = floor_height
			foot_planted.emit(at)
		_foot_lifted[i] = int(lifted)


func enter_crawl() -> void:
	clip = &"walk_to_crawl"
	animation.speed_scale = 1.36
	animation.play(clip, 0.07)
	collapse_left = minf(2.35, animation.get_animation(clip).length) / animation.speed_scale
	_advance_pose(0.0)


func begin_attack(crawling: bool) -> float:
	clip = &"melee"
	if crawling:
		clip = &"crawl_melee" if has_crawl_strike else &"crawl"
	animation.speed_scale = 1.0
	if crawling and not has_crawl_strike:
		animation.play(clip)
		animation.seek(0.0)
	else:
		animation.play(clip, 0.10)
	_advance_pose(0.0)
	return animation.get_animation(clip).length


func advance_attack(delta: float) -> void:
	_advance_pose(delta)


func react_to_hit(direction: Vector3, strength: float) -> void:
	var axis := Vector3.UP.cross(direction)
	if _spine_index < 0 or axis.is_zero_approx() or collapse_left > 0.0:
		return
	_reaction_axis = axis.normalized()
	_reaction_strength = strength * (0.65 if clip in [&"crawl", &"crawl_melee"] else 1.0)
	_reaction_time = HIT_REACTION_DURATION


func _clear_hit_pose() -> void:
	if _reaction_applied:
		skeleton.set_bone_pose_rotation(_spine_index, _unmodified_spine)
		_reaction_applied = false


func _advance_pose(delta: float) -> void:
	_clear_hit_pose()
	animation.advance(delta)
	if _reaction_time <= 0.0:
		return
	_reaction_time = maxf(0.0, _reaction_time - delta)
	var phase := 1.0 - _reaction_time / HIT_REACTION_DURATION
	var weight := smoothstep(0.0, 0.16, phase) * (1.0 - smoothstep(0.16, 1.0, phase))
	var spine_world := skeleton.global_basis * skeleton.get_bone_global_pose(_spine_index).basis
	var local_axis := (spine_world.inverse() * _reaction_axis).normalized()
	_unmodified_spine = skeleton.get_bone_pose_rotation(_spine_index)
	skeleton.set_bone_pose_rotation(_spine_index, _unmodified_spine * Quaternion(local_axis, weight * _reaction_strength))
	_reaction_applied = true


func hand_positions() -> PackedVector3Array:
	var positions := PackedVector3Array()
	for hand in hands:
		var point := Vector3.INF
		if hand >= 0:
			point = skeleton.to_global(skeleton.get_bone_global_pose(hand).origin)
		positions.append(point)
	return positions


func torso_segment() -> PackedVector3Array:
	if _hips_index < 0 or _neck_index < 0:
		return PackedVector3Array()
	return PackedVector3Array([
		skeleton.to_global(skeleton.get_bone_global_pose(_hips_index).origin),
		skeleton.to_global(skeleton.get_bone_global_pose(_neck_index).origin),
	])


func head_target() -> Transform3D:
	if is_instance_valid(_head_center):
		return _head_center.global_transform.orthonormalized()
	var torso := torso_segment()
	var axes := global_basis.orthonormalized()
	if torso.size() == 2:
		var up := (torso[1] - torso[0]).normalized()
		var across := axes.x
		return Transform3D(Basis(across, up, across.cross(up)).orthonormalized(), torso[1] + up * 0.14)
	return Transform3D(axes, global_position + Vector3.UP * 2.07)


func set_head_lost() -> bool:
	if not is_instance_valid(head_parts):
		return false
	head_parts.hide()
	if is_instance_valid(_neck_stump):
		_neck_stump.show()
	return true


func set_limb_lost(part: StringName) -> void:
	var mesh := limb_mesh(part)
	if mesh != null:
		mesh.hide()
	var side := "Left" if part.begins_with("left") else "Right"
	var name := side + ("ArmStump" if part.ends_with("arm") else "Stump")
	var stump := model.find_child(name, true, false) as Node3D
	if stump != null:
		stump.show()


func limb_mesh(part: StringName) -> MeshInstance3D:
	var side := "Left" if part.begins_with("left") else "Right"
	var name := "Lower" + side + ("Arm" if part.ends_with("arm") else "Leg")
	return model.find_child(name, true, false) as MeshInstance3D


func limb_segment(part: StringName) -> PackedVector3Array:
	var side := "Left" if part.begins_with("left") else "Right"
	var joint_name := "Leg"
	var tip_name := "Foot"
	if part.ends_with("upper_arm"):
		joint_name = "Arm"
		tip_name = "ForeArm"
	elif part.ends_with("arm"):
		joint_name = "ForeArm"
		tip_name = "Hand"
	elif part.ends_with("thigh"):
		joint_name = "UpLeg"
		tip_name = "Leg"
	var joint := skeleton.find_bone(side + joint_name)
	var tip := skeleton.find_bone(side + tip_name)
	if joint < 0 or tip < 0:
		return PackedVector3Array()
	return PackedVector3Array([
		skeleton.to_global(skeleton.get_bone_global_pose(joint).origin),
		skeleton.to_global(skeleton.get_bone_global_pose(tip).origin),
	])


func play_death(direction: Vector3, crawling: bool) -> float:
	_clear_hit_pose()
	_reaction_time = 0.0
	dead = true
	var low_pose := clip in [&"crawl", &"crawl_melee"] or (clip == &"walk_to_crawl" and animation.current_animation_position >= 1.4)
	if crawling and low_pose:
		if not animation.has_animation(&"crawl_death"):
			animation.pause()
			var settle := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			var side := 1.0 if direction.dot(global_basis.x) >= 0.0 else -1.0
			settle.tween_property(self, "rotation:z", side * 0.17, 0.38)
			settle.tween_property(self, "position:y", position.y - 0.075, 0.38)
			return 0.38
		clip = &"crawl_death"
	else:
		clip = &"death_hit_back" if direction.dot(-global_basis.z) < -0.2 and animation.has_animation(&"death_hit_back") else &"death_back"
	animation.speed_scale = 1.0
	animation.play(clip, 0.10)
	animation.advance(0.0)
	set_process(true)
	return animation.get_animation(clip).length


func _process(delta: float) -> void:
	if dead and animation.is_playing():
		animation.advance(delta)
