extends Node3D

signal foot_planted(at: Vector3)

const MODEL_PATH := "res://game/art/hero_mocap.glb"
const MODEL_SCALE := 1.33
# Backward ankle speed during the stable support phases of the in-place clips.
const WALK_CLIP_SPEED := 1.16
const JOG_CLIP_SPEED := 2.85
const MIN_AUDIBLE_STEP_SPEED := 0.32
const LOCOMOTION := [&"idle", &"walk", &"jog"]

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
var feet := PackedInt32Array()
var foot_down := PackedByteArray([0, 0])
var backpedaling := false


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
	hero._build_animation(source)
	return hero


func _build_animation(source: AnimationPlayer) -> void:
	var locomotion := AnimationNodeStateMachine.new()
	for name in LOCOMOTION:
		var clip_node := AnimationNodeAnimation.new()
		clip_node.animation = name
		source.get_animation(name).loop_mode = Animation.LOOP_LINEAR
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
	_sync_weapon_mount()
	_step_contacts(0.0)


func _is_torso_track(bone_name: String) -> bool:
	var bone := skeleton.find_bone(bone_name)
	while bone >= 0:
		if bone == spine:
			return true
		bone = skeleton.get_bone_parent(bone)
	return false


func move(step: Vector3, jogging: bool, delta: float) -> void:
	var distance := step.length()
	var speed := distance / delta
	var moving := distance > 0.0001
	var next_clip: StringName = (&"jog" if jogging else &"walk") if moving else &"idle"
	var pace := 1.0
	rotation.y = 0.0
	if moving:
		var heading := step / distance
		var parent_heading := -get_parent_node_3d().global_basis.z.normalized()
		backpedaling = heading.dot(parent_heading) < (-0.04 if backpedaling else -0.12)
		var gait_heading := -heading if backpedaling else heading
		var local_heading := get_parent_node_3d().global_basis.inverse() * gait_heading
		rotation.y = atan2(-local_heading.x, -local_heading.z) if spine >= 0 else 0.0
		var authored_speed := JOG_CLIP_SPEED if jogging else WALK_CLIP_SPEED
		pace = speed / (authored_speed * MODEL_SCALE)
		if backpedaling:
			pace = -pace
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
	animation.advance(delta)
	if spine >= 0 and not is_zero_approx(rotation.y):
		_twist_torso()
	_sync_weapon_mount()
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
	var pose := skeleton.get_bone_global_pose(upper_spine)
	var skeleton_axes := skeleton.global_basis.orthonormalized()
	pose.basis = skeleton_axes.transposed() * swing * skeleton_axes * pose.basis
	skeleton.set_bone_global_pose(upper_spine, pose)
	_sync_weapon_mount()


func _twist_torso() -> void:
	spine_rotation = skeleton.get_bone_pose_rotation(spine)
	var torso := skeleton.get_bone_global_pose(spine)
	var local_up := (skeleton.global_basis.inverse() * Vector3.UP).normalized()
	torso.basis = Basis(local_up, -rotation.y) * torso.basis
	skeleton.set_bone_global_pose(spine, torso)
	spine_twisted = true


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


func equip_rifle(enabled: bool) -> void:
	rifle.visible = enabled


func play_shot(automatic: bool) -> void:
	# Shorten recovery so a new shot still has a visible impact at automatic cadence.
	animation.set("parameters/RecoilPace/scale", 5.5 if automatic else 2.0)
	animation.set("parameters/Shot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
