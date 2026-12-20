extends Node3D

signal foot_planted(at: Vector3)

const MODEL_PATH := "res://game/art/Rifle.scn"
const MODEL_SCALE := 1.33
const Fall42 := preload("res://game/hero_fall42.gd")
const DEATH_DURATION42 := Fall42.DURATION
var _fall42: Fall42
# Backward ankle speed during the stable support phases of the in-place clips.
const WALK_CLIP_SPEED := 1.16
const JOG_CLIP_SPEED := 2.85
const MIN_AUDIBLE_STEP_SPEED := 0.32
const TURN_L := &"W2_Stand_Aim_Turn_In_Place_L_Loop"
const TURN_R := &"W2_Stand_Aim_Turn_In_Place_R_Loop"
const LOCOMOTION := [TURN_L, TURN_R,&"idle", &"walk", &"jog", &"W2_Crouch_Aim_Idle_v2", &"W2_CrouchWalk_Aim_F_Loop"]

var reads_player_input := true
var weapon_mount: Node3D
var weapon_attachment: BoneAttachment3D
var rifle: Node3D
var rifle_muzzle: Node3D
var skeleton: Skeleton3D
var animation: AnimationTree
var playback: AnimationNodeStateMachinePlayback
var clip: StringName = &"idle"
var spine := -1
var spine_rotation := Quaternion.IDENTITY
var spine_twisted := false
var upper_spine := -1
var upper_spine_rotation := Quaternion.IDENTITY
var upper_spine_aimed := false
var weapon_mount_rest: Basis
var head_index := -1
var head_bind := Basis.IDENTITY
var head_original := Quaternion.IDENTITY
var head_adjusted := false
var breath_phase := 0.0
var head_inertia := 0.0
var gait_load := 0.0
# World-space balance. The actor root and its foot contacts stay on the authored path.
var _carried_velocity := Vector3.ZERO
var _lean := Vector3.ZERO
var _lean_rate := Vector3.ZERO
var _stance_shift := 0.0
## The neck above the chest: it takes NECK_SHARE of the head-levelling turn, so the jaw and chin
## skin (bound partly to the neck) turn with the face instead of being dragged into a long snout.
var neck_index := -1
var neck_original := Quaternion.IDENTITY
const NECK_SHARE := 0.85
var feet := PackedInt32Array()
var foot_down := PackedByteArray([0, 0])
var backpedaling := false
var turn_step := false
var reload_left := 0.0
var reload_duration := 1.0
var kick := 0.0
var left_arm := -1
var left_elbow := -1
var arm_rest := Quaternion.IDENTITY
var elbow_rest := Quaternion.IDENTITY
var reload_applied := false
var held_mag: MeshInstance3D
# The RPG-7 rides on the right shoulder, aimed with the upper body; both hands reach its grips.
var launcher: Node3D
var launcher_basis := Basis.IDENTITY
var arm_bones := PackedInt32Array()
var arm_saved: Array[Quaternion] = []
var arms_posed := false
## The dual pistols [right, left], held out at arm's length (see hold_dual).
var dual_guns: Array = []
var dual_basis := Basis.IDENTITY
var grip_turn := Basis.IDENTITY
var _cut_saved: Array[Quaternion] = []
## How far out the wrists go, as a share of the arm's length: nearly straight arms.
const DUAL_REACH := 0.9
const LAUNCHER_REST := Vector3(0.0, 0.0, 0.10)
const SHOULDER_LIFT := 0.10
const SHOULDER_SIDE := 0.035


static func attach(actor: Node3D) -> Node3D:
	if not ResourceLoader.exists(MODEL_PATH, "PackedScene"):
		return null
	var packed := load(MODEL_PATH) as PackedScene
	if packed == null:
		return null
	var model := packed.instantiate() as Node3D
	if model == null:
		return null
	var players := model.find_children("*", "AnimationPlayer", true, false)
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	var mount := model.find_child("WeaponMount", true, false) as Node3D
	var rifle_node := model.find_child("Rifle", true, false) as Node3D
	var muzzle := model.find_child("Muzzle", true, false) as Node3D
	if players.is_empty() or rigs.is_empty() or mount == null or rifle_node == null or muzzle == null:
		model.free()
		return null
	var source := players[0] as AnimationPlayer
	for name in [&"idle", &"walk", &"jog", &"fire"]:
		if not source.has_animation(name):
			model.free()
			return null

	model.rotation.y = PI
	var hero := new()
	hero.name = "Mocap Hero"
	hero.scale = Vector3.ONE * MODEL_SCALE
	hero.weapon_mount = mount
	hero.weapon_attachment = mount.get_parent() as BoneAttachment3D
	hero.weapon_mount_rest = mount.basis
	hero.rifle = rifle_node
	hero.rifle_muzzle = muzzle
	hero.skeleton = rigs[0] as Skeleton3D
	hero.add_child(model)
	actor.add_child(hero)
	var outfit := preload("res://game/wardrobe.gd").dress(hero.skeleton, 3)
	if outfit==null:
		hero.free()
		return null
	hero.head_index = outfit.skin.get_bind_bone(5)
	hero.head_bind = outfit.skin.get_bind_pose(5).basis
	if hero.head_index >= 0:
		hero.neck_index = hero.skeleton.get_bone_parent(hero.head_index)
	hero._build_animation(source)
	hero.left_arm = hero.skeleton.find_bone("LeftArm")
	hero.left_elbow = hero.skeleton.find_bone("LeftForeArm")
	var hand := BoneAttachment3D.new()
	hero.skeleton.add_child(hand)
	hand.bone_name = "LeftHand"
	hero.held_mag = MeshInstance3D.new()
	var mag := BoxMesh.new()
	mag.size = Vector3(0.043,0.14,0.067)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("#333a3a")
	steel.metallic = 0.65
	mag.material = steel
	hero.held_mag.mesh = mag
	hand.add_child(hero.held_mag)
	hero.held_mag.hide()
	return hero


func _build_animation(source: AnimationPlayer) -> void:
	var locomotion := AnimationNodeStateMachine.new()
	for name in LOCOMOTION:
		var clip_node := AnimationNodeAnimation.new()
		clip_node.animation = name if source.has_animation(name) else (&"walk" if name==&"W2_CrouchWalk_Aim_F_Loop" else &"idle")
		source.get_animation(clip_node.animation).loop_mode = Animation.LOOP_LINEAR
		locomotion.add_node(name, clip_node)
	for from in LOCOMOTION:
		for to in LOCOMOTION:
			if from == to:
				continue
			var transition := AnimationNodeStateMachineTransition.new()
			transition.xfade_time = 0.12
			locomotion.add_transition(from, to, transition)

	var graph := AnimationNodeBlendTree.new()
	graph.add_node(&"Locomotion", locomotion)
	graph.add_node(&"Pace", AnimationNodeTimeScale.new())
	graph.connect_node(&"Pace", 0, &"Locomotion")

	var fire := AnimationNodeAnimation.new()
	fire.animation = &"fire"
	source.get_animation(&"fire").loop_mode = Animation.LOOP_NONE
	graph.add_node(&"FireClip", fire)
	graph.add_node(&"RecoilPace", AnimationNodeTimeScale.new())
	graph.connect_node(&"RecoilPace", 0, &"FireClip")
	var shot := AnimationNodeOneShot.new()
	shot.fadein_time = 0.03
	shot.fadeout_time = 0.10
	spine = skeleton.find_bone("Spine")
	upper_spine = skeleton.find_bone("Spine2")
	if spine >= 0:
		shot.filter_enabled = true
		var fire_clip := source.get_animation(&"fire")
		for index in fire_clip.get_track_count():
			var path := fire_clip.track_get_path(index)
			if path.get_subname_count() > 0 and _is_torso_track(str(path.get_subname(0))):
				shot.set_filter_path(path, true)
	graph.add_node(&"Shot", shot)
	graph.connect_node(&"Shot", 0, &"Pace")
	graph.connect_node(&"Shot", 1, &"RecoilPace")
	graph.connect_node(&"output", 0, &"Shot")

	animation = AnimationTree.new()
	animation.name = "Hero Motion"
	add_child(animation)
	animation.anim_player = animation.get_path_to(source)
	animation.tree_root = graph
	animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	animation.active = true
	playback = animation.get("parameters/Locomotion/playback") as AnimationNodeStateMachinePlayback
	playback.start(clip)
	feet = PackedInt32Array([skeleton.find_bone("LeftFoot"), skeleton.find_bone("RightFoot")])
	animation.advance(0.0)
	_level_head()
	_sync_weapon_mount()
	_step_contacts(0.0)


func _is_torso_track(bone_name: String) -> bool:
	var bone := skeleton.find_bone(bone_name)
	while bone >= 0:
		if bone == spine:
			return true
		bone = skeleton.get_bone_parent(bone)
	return false


func play_death42(elapsed: float, direction: Vector3) -> void:
	if _fall42 == null:
		_fall42 = Fall42.new()
		_fall42.begin(self,direction)
	_fall42.sample(self,elapsed)


func reset_death42() -> void:
	if _fall42 == null: return
	_fall42.restore(self)
	_fall42 = null


func move(step: Vector3, jogging: bool, delta: float, yaw_rate := 0.0) -> void:
	reset_death42()
	release_cut()
	_release_arms()
	if reload_applied:
		skeleton.set_bone_pose_rotation(left_arm,arm_rest)
		skeleton.set_bone_pose_rotation(left_elbow,elbow_rest)
		reload_applied = false
	kick *= exp(-delta*10.5)
	var distance := step.length()
	var speed := distance / maxf(delta, 0.00001)
	gait_load = lerpf(gait_load,clampf(speed/3.6,0.,1.),1.-exp(-6.*delta))
	breath_phase = fmod(breath_phase + delta*(1.66+1.49*gait_load),TAU)
	head_inertia = lerpf(head_inertia,clampf(yaw_rate*.022,-.083,.083),1.-exp(-9.*delta))
	var moving := distance > 0.0001
	var next_clip: StringName = (&"jog" if jogging else &"walk") if moving else &"idle"
	var crouching := reads_player_input and Input.is_action_pressed("crouch")
	_balance(step, delta, yaw_rate, crouching)
	if crouching:
		next_clip = &"W2_CrouchWalk_Aim_F_Loop" if moving else &"W2_Crouch_Aim_Idle_v2"
	var pace := 1.0
	turn_step = not moving and absf(yaw_rate)>0.05
	if turn_step:
		next_clip = TURN_L if yaw_rate>0 else TURN_R
		pace = clampf(absf(yaw_rate)/1.8,0.7,1.9)
	var gait_yaw := 0.0
	if moving:
		var heading := step / distance
		var parent_heading := -get_parent_node_3d().global_basis.z.normalized()
		backpedaling = heading.dot(parent_heading) < (-0.04 if backpedaling else -0.12)
		var gait_heading := -heading if backpedaling else heading
		var local_heading := get_parent_node_3d().global_basis.inverse() * gait_heading
		gait_yaw = clampf(atan2(-local_heading.x,-local_heading.z),-0.59,0.59)
		var authored_speed := 0.75 if crouching else (JOG_CLIP_SPEED if jogging else WALK_CLIP_SPEED)
		pace = speed / (authored_speed * MODEL_SCALE)
		if backpedaling:
			pace = -pace
	rotation.y = rotate_toward(rotation.y,gait_yaw,delta*4.8)
	if next_clip != clip:
		playback.travel(next_clip)
		clip = next_clip
	animation.set("parameters/Pace/scale", pace)
	if upper_spine_aimed:
		skeleton.set_bone_pose_rotation(upper_spine, upper_spine_rotation)
		upper_spine_aimed = false
	elif upper_spine < 0:
		weapon_mount.basis = weapon_mount_rest
	if spine_twisted:
		skeleton.set_bone_pose_rotation(spine, spine_rotation)
		spine_twisted = false
	_restore_head()
	animation.advance(delta)
	if spine >= 0 and (not is_zero_approx(rotation.y) or _lean.length_squared() > 0.0000001):
		_twist_torso()
	_level_head()
	_sync_weapon_mount()
	_hold_launcher()
	_hold_dual()
	_step_contacts(speed)


func aim_pivot() -> Vector3:
	if upper_spine >= 0:
		return skeleton.to_global(skeleton.get_bone_global_pose(upper_spine).origin)
	return weapon_mount.global_position


func rotate_upper_body(swing: Basis) -> void:
	if upper_spine < 0:
		weapon_mount.global_basis = swing * weapon_mount.global_basis
		return
	# Retarget the shoulders with the gun so both hands stay in their authored grips.
	if not upper_spine_aimed:
		upper_spine_rotation = skeleton.get_bone_pose_rotation(upper_spine)
		upper_spine_aimed = true
	var skeleton_axes := skeleton.global_basis.orthonormalized()
	var shoulder_axis := -get_parent_node_3d().global_basis.x.normalized()
	var cycle := clampf(1.0-reload_left/maxf(reload_duration,0.01),0.0,1.0)
	var reach := pow(sin(PI*cycle),2.0) if reload_left>0.0 else 0.0
	var tilt := Basis(shoulder_axis,0.30*reach-kick)
	var delta_rotation := (skeleton_axes.transposed() * tilt * swing * skeleton_axes).get_rotation_quaternion()
	_rotate_bone(upper_spine, delta_rotation)
	if is_instance_valid(held_mag):
		held_mag.visible = rifle.visible and reach>0.18
	if reach>0.0 and not reload_applied and left_arm>=0 and left_elbow>=0 and not _carrying() and not _dual_held():
		arm_rest = skeleton.get_bone_pose_rotation(left_arm)
		elbow_rest = skeleton.get_bone_pose_rotation(left_elbow)
		var across := (skeleton_axes.inverse()*shoulder_axis).normalized()
		_rotate_bone(left_arm,Quaternion(across,reach*0.68))
		_rotate_bone(left_elbow,Quaternion(across,-reach*0.40))
		reload_applied = true
	_level_head()
	_sync_weapon_mount()
	_hold_launcher(reach)
	_hold_dual()


# Left wrist contact for the survival two-handed model. Solve in rig space
# after upper-body retargeting and leave the authored wrist rotation intact.
func support_pose(holder: Node3D, slide: float) -> void:
	if arm_bones.size()!=7 or arm_bones.has(-1) or _carrying() or _dual_held() or reload_left > 0. or reload_applied:
		return
	_release_arms()
	arm_saved.clear()
	for index in arm_bones:
		arm_saved.append(skeleton.get_bone_pose_rotation(index))
	arms_posed=true
	var palm := arm_bones[5]
	var authored := skeleton.get_bone_global_pose(palm).basis.orthonormalized()
	var frame := skeleton.global_transform.affine_inverse()*holder.global_transform
	var target := frame * Vector3(-.088,-.065,-.312+slide)
	var pole := skeleton.get_bone_global_pose(left_elbow).origin + frame.basis*Vector3(-.035,-.083,.036)
	_reach(left_arm,left_elbow,palm,target,pole)
	var solved := skeleton.get_bone_global_pose(palm).basis.orthonormalized()
	_rotate_bone(palm,(authored*solved.transposed()).get_rotation_quaternion())


func _restore_head() -> void:
	if head_adjusted:
		skeleton.set_bone_pose_rotation(head_index, head_original)
		if neck_index >= 0:
			skeleton.set_bone_pose_rotation(neck_index, neck_original)
		head_adjusted = false


func _level_head() -> void:
	if head_index < 0:
		return
	_restore_head()
	head_original = skeleton.get_bone_pose_rotation(head_index)
	if neck_index >= 0:
		neck_original = skeleton.get_bone_pose_rotation(neck_index)
	var up := (skeleton.get_bone_global_pose(head_index).basis * head_bind).y.normalized()
	var vertical := (skeleton.global_basis.inverse() * Vector3.UP).normalized()
	var turn := Quaternion.IDENTITY.slerp(Quaternion(up, vertical), 0.78)
	if neck_index >= 0:
		var neck_turn := Quaternion.IDENTITY.slerp(turn, NECK_SHARE)
		_rotate_bone(neck_index, neck_turn)
		turn = turn * neck_turn.inverse()
	var nod := .012*sin(breath_phase)+gait_load*.017*sin(3.0*breath_phase)
	var local_x := (skeleton.global_basis.inverse()*global_basis.x).normalized()
	_rotate_bone(head_index, Quaternion(vertical,-head_inertia)*Quaternion(local_x,nod)*turn)
	head_adjusted = true


func _balance(step: Vector3, delta: float, yaw_rate: float, crouching: bool) -> void:
	if delta <= 0.0:
		return
	# Acceleration banks the trunk into a new direction. Braking reverses the
	# bias, without carrying the pose across teleports or a suspended frame.
	var velocity := Vector3(step.x, 0.0, step.z) / delta
	if delta > 0.25 or velocity.length_squared() > 144.0:
		_carried_velocity = Vector3.ZERO
		_lean = Vector3.ZERO
		_lean_rate = Vector3.ZERO
		_stance_shift = 0.0
		return
	var drive := velocity - _carried_velocity
	_carried_velocity = _carried_velocity.lerp(velocity, 1.0 - exp(-6.5 * delta))
	var right := get_parent_node_3d().global_basis.x.normalized()
	var inside := clampf(-yaw_rate * 0.014, -0.05, 0.05) * gait_load
	var goal := velocity * 0.016 + drive * 0.054 + right * (_stance_shift + inside)
	goal = goal.limit_length(0.195) * (0.56 if crouching else 1.0)
	# Closed-form critically damped spring for a constant target over this tick.
	var offset := _lean - goal
	var slope := _lean_rate + offset * 24.0
	var falloff := exp(-24.0 * delta)
	_lean = goal + (offset + slope * delta) * falloff
	_lean_rate = (_lean_rate - slope * (24.0 * delta)) * falloff


func _twist_torso() -> void:
	spine_rotation = skeleton.get_bone_pose_rotation(spine)
	var to_rig := skeleton.global_basis.orthonormalized().transposed()
	var local_up := to_rig * Vector3.UP
	var balance := Quaternion(local_up, (to_rig * (Vector3.UP + _lean)).normalized())
	_rotate_bone(spine, balance * Quaternion(local_up, -rotation.y))
	spine_twisted = true


func _rotate_bone(index: int, delta_rotation: Quaternion) -> void:
	var parent := skeleton.get_bone_parent(index)
	var parent_rotation := Quaternion.IDENTITY
	if parent >= 0:
		parent_rotation = skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	var local_delta := parent_rotation.inverse() * delta_rotation * parent_rotation
	var rotation_now := skeleton.get_bone_pose_rotation(index)
	skeleton.set_bone_pose_rotation(index, (local_delta * rotation_now).normalized())


func _sync_weapon_mount() -> void:
	if weapon_attachment != null and weapon_attachment.get_bone_idx() >= 0:
		# The rendering update is deferred, but shots are resolved in this physics tick.
		weapon_attachment.transform = skeleton.get_bone_global_pose(weapon_attachment.get_bone_idx())


func _step_contacts(speed: float) -> void:
	for i in feet.size():
		if feet[i] < 0:
			continue
		var at := skeleton.to_global(skeleton.get_bone_global_pose(feet[i]).origin)
		var lift := at.y - global_position.y
		var contact := lift < (0.25 if foot_down[i] == 1 else 0.213)
		if speed >= MIN_AUDIBLE_STEP_SPEED and contact and foot_down[i] == 0:
			foot_planted.emit(at)
		foot_down[i] = 1 if contact else 0
	# Bias the next pose over the supporting leg, not an independent sine clock.
	_stance_shift = (int(foot_down[1]) - int(foot_down[0])) * 0.043 * gait_load


## Takes the launcher off the weapon mount and onto the shoulder. Its heading relative to the
## upper body is the one it had in the mount, so aiming still swings it with the chest.
func carry_launcher(node: Node3D) -> void:
	launcher = node
	if node == null or upper_spine < 0:
		return
	var chest := skeleton.get_bone_global_pose(upper_spine).basis.orthonormalized()
	var held := (skeleton.global_transform.affine_inverse() * node.global_transform).basis.orthonormalized()
	launcher_basis = chest.inverse() * held
	node.reparent(skeleton, false)
	if arm_bones.is_empty():
		for name in ["RightArm", "RightForeArm", "RightHand", "LeftArm", "LeftForeArm", "LeftHand", "RightShoulder"]:
			arm_bones.append(skeleton.find_bone(name))
	_hold_launcher()


## Dual pistols: both guns ride the chest like the launcher does, aimed with the upper body, and
## both arms reach out almost straight to them. `right` and `left` are frames whose origin is the
## wrist; pass null to put them away.
func hold_dual(right: Node3D, left: Node3D) -> void:
	if right == null or left == null:
		if not dual_guns.is_empty():
			_release_arms()
		dual_guns.clear()
		return
	if arm_bones.is_empty():
		for name in ["RightArm", "RightForeArm", "RightHand", "LeftArm", "LeftForeArm", "LeftHand", "RightShoulder"]:
			arm_bones.append(skeleton.find_bone(name))
	if dual_guns.is_empty() or dual_guns[0] != right:
		var chest := _chest_basis()
		var held := (skeleton.global_transform.affine_inverse() * weapon_mount.global_transform).basis.orthonormalized()
		dual_basis = chest.inverse() * held
		# The hand's turn relative to the gun, as the right hand holds the rifle.
		grip_turn = (held.inverse() * skeleton.get_bone_global_pose(arm_bones[2]).basis.orthonormalized()).orthonormalized()
	for gun in [right, left]:
		if gun.get_parent() != skeleton:
			gun.reparent(skeleton, false)
	dual_guns = [right, left]
	_hold_dual()


func _dual_held() -> bool:
	return dual_guns.size() == 2 and is_instance_valid(dual_guns[0]) and dual_guns[0].visible and arm_bones.size() == 7 and not arm_bones.has(-1)


func _chest_basis() -> Basis:
	if upper_spine >= 0:
		return skeleton.get_bone_global_pose(upper_spine).basis.orthonormalized()
	return Basis.IDENTITY


# Each wrist goes out in front of its shoulder at DUAL_REACH of the arm's length, a little low and
# a little toward the middle; the gun's frame sits on the wrist and the elbow points down and out.
func _hold_dual() -> void:
	if not _dual_held() or _carrying():
		return
	_release_arms()
	arm_saved.clear()
	for bone in arm_bones:
		arm_saved.append(skeleton.get_bone_pose_rotation(bone))
	arms_posed = true
	var axes := (_chest_basis() * dual_basis).orthonormalized()
	var forward := -axes.z
	var down := -axes.y
	var mirror := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
	for side in 2:
		var upper: int = arm_bones[0 + side * 3]
		var lower: int = arm_bones[1 + side * 3]
		var hand: int = arm_bones[2 + side * 3]
		var shoulder := skeleton.get_bone_global_pose(upper).origin
		var other := skeleton.get_bone_global_pose(arm_bones[3 - side * 3]).origin
		var inward := (other - shoulder).normalized()
		var elbow_at := skeleton.get_bone_global_pose(lower).origin
		var length := shoulder.distance_to(elbow_at) + elbow_at.distance_to(skeleton.get_bone_global_pose(hand).origin)
		var wrist := shoulder + forward * length * DUAL_REACH + down * length * 0.14 + inward * length * 0.10
		var gun: Node3D = dual_guns[side]
		gun.transform = Transform3D(axes, wrist)
		_reach(upper, lower, hand, wrist, shoulder - inward * length * 0.35 + down * length * 0.6)
		# Close the hand on the grip: the right hand as on the rifle, the left one mirrored.
		var wanted := axes * grip_turn
		if side == 1:
			wanted = (axes * mirror * axes.inverse()) * wanted * mirror
		var now := skeleton.get_bone_global_pose(hand).basis.orthonormalized()
		_rotate_bone(hand, (wanted.orthonormalized() * now.inverse()).get_rotation_quaternion())


func _carrying() -> bool:
	return launcher != null and launcher.visible and arm_bones.size() == 7 and not arm_bones.has(-1)


func _release_arms() -> void:
	if not arms_posed:
		return
	for i in arm_saved.size():
		skeleton.set_bone_pose_rotation(arm_bones[i], arm_saved[i])
	arms_posed = false


# Seat the tube on the shoulder and put both hands on it: the right on the trigger grip, the
# left on the forward grip, sliding a fresh round into the muzzle while reloading.
func _hold_launcher(reach := 0.0) -> void:
	if not _carrying():
		return
	_release_arms()
	arm_saved.clear()
	for bone in arm_bones:
		arm_saved.append(skeleton.get_bone_pose_rotation(bone))
	arms_posed = true
	var chest := skeleton.get_bone_global_pose(upper_spine).basis.orthonormalized()
	var axes := chest * launcher_basis
	var shoulder := skeleton.get_bone_global_pose(arm_bones[0]).origin
	launcher.transform = Transform3D(axes, shoulder + axes.y * SHOULDER_LIFT + axes.x * SHOULDER_SIDE - axes * LAUNCHER_REST)
	var right_target := launcher.transform * (launcher.get_node(^"RightGrip") as Node3D).position
	var left_grip := launcher.transform * (launcher.get_node(^"LeftGrip") as Node3D).position
	var loading := launcher.transform * (launcher.get_node(^"Loading") as Node3D).position
	var left_target := left_grip.lerp(loading, clampf(reach * 1.4, 0.0, 1.0))
	var down := -axes.y
	_reach(arm_bones[0], arm_bones[1], arm_bones[2], right_target, shoulder + axes.x * 0.45 + down * 0.25)
	var left_shoulder := skeleton.get_bone_global_pose(arm_bones[3]).origin
	_reach(arm_bones[3], arm_bones[4], arm_bones[5], left_target, left_shoulder - axes.x * 0.25 + down * 0.45)


# Two-bone reach in skeleton space: bend the elbow toward `pole` so the wrist lands on `target`.
func _reach(upper: int, lower: int, hand: int, target: Vector3, pole: Vector3) -> void:
	var a := skeleton.get_bone_global_pose(upper).origin
	var b := skeleton.get_bone_global_pose(lower).origin
	var c := skeleton.get_bone_global_pose(hand).origin
	var first := a.distance_to(b)
	var second := b.distance_to(c)
	var span := clampf(a.distance_to(target), 0.02, first + second - 0.002)
	var toward := a.direction_to(target)
	var bend := (pole - a) - toward * (pole - a).dot(toward)
	if bend.length_squared() < 1e-8:
		return
	bend = bend.normalized()
	var cosine := clampf((first * first + span * span - second * second) / (2.0 * first * span), -1.0, 1.0)
	var elbow := a + toward * first * cosine + bend * first * sqrt(1.0 - cosine * cosine)
	_rotate_bone(upper, Quaternion((b - a).normalized(), (elbow - a).normalized()))
	b = skeleton.get_bone_global_pose(lower).origin
	c = skeleton.get_bone_global_pose(hand).origin
	_rotate_bone(lower, Quaternion((c - b).normalized(), (target - b).normalized()))


func release_cut() -> void:
	if _cut_saved.is_empty(): return
	for i in 6:
		skeleton.set_bone_pose_rotation(arm_bones[i], _cut_saved[i])
	skeleton.set_bone_pose_rotation(spine, _cut_saved[6])
	skeleton.set_bone_pose_rotation(upper_spine, _cut_saved[7])
	_cut_saved.clear()
	_sync_weapon_mount()


# The foot cycle keeps running underneath the cut. The two wrists are
# solved after the torso turn so the knife follows the actual hand.
func cut_pose(forward: Vector3, arc: Vector3, drive: float, turn: float, lift: float, edge: Basis) -> Vector3:
	release_cut()
	_release_arms()
	if arm_bones.is_empty():
		for key in ["RightArm", "RightForeArm", "RightHand", "LeftArm", "LeftForeArm", "LeftHand", "RightShoulder"]:
			arm_bones.append(skeleton.find_bone(key))
	if arm_bones.has(-1) or spine < 0 or upper_spine < 0: return weapon_mount.global_position
	for i in 6:
		_cut_saved.append(skeleton.get_bone_pose_rotation(arm_bones[i]))
	_cut_saved.append(skeleton.get_bone_pose_rotation(spine))
	_cut_saved.append(skeleton.get_bone_pose_rotation(upper_spine))
	var right := forward.cross(Vector3.UP)
	var inv := skeleton.global_transform.affine_inverse()
	var rot := inv.basis.orthonormalized()
	var up := rot * Vector3.UP
	var across := rot * right
	var lowered := .72 if clip in [&"W2_CrouchWalk_Aim_F_Loop",&"W2_Crouch_Aim_Idle_v2"] else 1.
	_rotate_bone(spine, Quaternion(across,-.90*drive*lowered)*Quaternion(up,.56*turn))
	_rotate_bone(upper_spine, Quaternion(across,-.21*drive*lowered)*Quaternion(up,.44*turn))
	var guard := skeleton.get_bone_global_pose(arm_bones[3]).origin
	var shoulder := skeleton.get_bone_global_pose(arm_bones[0]).origin
	var retreat := guard + rot * (-right*.18 + forward*(.24-.36*drive) - Vector3.UP*.30)
	_reach(arm_bones[3],arm_bones[4],arm_bones[5],retreat,guard-rot*(right*.36+forward*.28+Vector3.UP*.30))
	var thrust := arc*(.39 + .41*drive) - right*.17*drive + Vector3.UP*lift
	var reach := shoulder + inv.basis*thrust
	_reach(arm_bones[0],arm_bones[1],arm_bones[2],reach,shoulder+rot*(right*.52-Vector3.UP*.34-forward*.14))
	var hand := skeleton.get_bone_global_pose(arm_bones[2])
	var wanted := (rot*edge*Basis(Vector3.BACK, Vector3.RIGHT, Vector3.UP)).orthonormalized()
	_rotate_bone(arm_bones[2],(wanted*hand.basis.orthonormalized().transposed()).get_rotation_quaternion())
	return skeleton.to_global(hand.origin)


func equip_rifle(enabled: bool) -> void:
	rifle.visible = enabled


func play_shot(automatic: bool) -> void:
	kick = minf(kick + (0.13 if automatic else 0.24),0.28)
	# Shorten recovery so a new shot still has a visible impact at automatic cadence.
	var node := (animation.tree_root as AnimationNodeBlendTree).get_node(&"FireClip") as AnimationNodeAnimation
	node.animation = &"W2_Crouch_Fire_Single" if reads_player_input and Input.is_action_pressed("crouch") and (animation.get_node(animation.anim_player) as AnimationPlayer).has_animation(&"W2_Crouch_Fire_Single") else &"fire"
	animation.set("parameters/RecoilPace/scale", 5.5 if automatic else 2.0)
	animation.set("parameters/Shot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
