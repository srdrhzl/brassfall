extends Node3D

const WALKER_PATH := "res://game/art/zombie_mocap.glb"
const OFFICER_PATH := "res://game/art/officer_mocap.glb"
const MODEL_SCALE := 1.24
# Median backward movement of the supporting ankle or hand in each in-place clip.
const MOVEMENT_SPEEDS := {&"walk": 0.187, &"chase": 0.448, &"crawl": 0.167}

var model: Node3D
var animation: AnimationPlayer
var skeleton: Skeleton3D
var hands := PackedInt32Array()
var head_parts: Node3D
var _head_center: Node3D
var _neck_stump: Node3D
var _hips_index := -1
var _neck_index := -1
var clip: StringName = &"idle"
var dead := false
var collapse_left := 0.0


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
	head_parts = model.find_child("HeadParts", true, false) as Node3D
	_head_center = model.find_child("HeadCenter", true, false) as Node3D
	_neck_stump = model.find_child("NeckStump", true, false) as Node3D
	_hips_index = skeleton.find_bone("Hips")
	_neck_index = skeleton.find_bone("Neck")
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
		animation.advance(delta)
		return
	if not animation.has_animation(state):
		state = &"chase"
	var pace := 1.0
	if MOVEMENT_SPEEDS.has(state):
		pace = speed / ground_speed(state, 1.0)
	if state != clip:
		clip = state
		animation.play(state, 0.11 if state == &"crawl" else 0.20)
	animation.speed_scale = pace
	animation.advance(delta)


func enter_crawl() -> void:
	clip = &"walk_to_crawl"
	animation.speed_scale = 1.36
	animation.play(clip, 0.07)
	collapse_left = minf(2.35, animation.get_animation(clip).length) / animation.speed_scale
	animation.advance(0.0)


func begin_attack(crawling: bool) -> float:
	clip = &"crawl_melee" if crawling else &"melee"
	# Older imported sets can use the final forward pull of the crawl cycle.
	if not animation.has_animation(clip):
		clip = &"crawl"
	animation.speed_scale = 1.0
	animation.play(clip, 0.05)
	animation.seek(0.0, true)
	return animation.get_animation(clip).length


func advance_attack(delta: float) -> void:
	animation.advance(delta)


func hand_positions() -> PackedVector3Array:
	var positions := PackedVector3Array()
	for hand in hands:
		if hand >= 0:
			positions.append(skeleton.to_global(skeleton.get_bone_global_pose(hand).origin))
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
