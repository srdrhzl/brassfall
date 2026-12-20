extends RefCounted

# The two character scenes share the same articulated skeleton. Sample the
# original clips (not the simplified enemy animation library) by joint name.
const ACTORS := preload("res://game/art/Zombie.scn")
const DURATION := 1.80
const IMPACT := .92
var clip: Animation
var bones := PackedInt32Array()
var tracks := PackedInt32Array()
var rotations: Array[Quaternion] = []
var hips := -1
var pelvis_track := -1
var start := Vector3.ZERO
var drift := Vector3.ZERO
var yaw := 0.
var side := 1.
var quick := false
var crouch := false
var weapons: Array[Node3D] = []
var held: Array[Transform3D] = []
var release: Array[Transform3D] = []
var floor_origin: Vector3
var frame: Basis
var landing: Basis
var landing_point: Vector3
var mag_visible := false
var last_time := -1.

static func _motion(name: StringName) -> Animation:
	var scene := ACTORS.get_state()
	for i in scene.get_node_count():
		if scene.get_node_type(i) != &"AnimationPlayer": continue
		for j in scene.get_node_property_count(i):
			var lib := scene.get_node_property_value(i,j) as AnimationLibrary
			if lib != null and lib.has_animation(name): return lib.get_animation(name)
	return null


func begin(hero, impulse: Vector3) -> void:
	var sk: Skeleton3D = hero.skeleton
	floor_origin = hero.get_parent_node_3d().global_position
	frame = hero.global_basis.orthonormalized()
	var local_hit := frame.transposed()*impulse.slide(Vector3.UP).normalized()
	var travel: Vector3 = frame.transposed()*hero._carried_velocity
	quick = local_hit.z > .42
	side = -1. if local_hit.x < 0. else 1.
	yaw = clampf(.56*local_hit.x+.055*travel.x,-.59,.59)
	drift = -((travel*.087).limit_length(.31)+local_hit*.25)/hero.MODEL_SCALE
	drift.y = 0.
	landing = frame*Basis(Vector3.UP,yaw)
	landing_point = floor_origin-frame*drift*hero.MODEL_SCALE
	clip = _motion(&"death_hit_back" if quick else &"death_back")
	hips = sk.find_bone("Hips")
	start = sk.get_bone_pose_position(hips)
	crouch = start.y < .78
	for i in clip.get_track_count():
		var target := clip.track_get_path(i)
		if target.get_subname_count()!=1: continue
		var joint := sk.find_bone(target.get_subname(0))
		if joint<0: continue
		if clip.track_get_type(i)==Animation.TYPE_POSITION_3D and joint==hips:
			pelvis_track=i
		elif clip.track_get_type(i)==Animation.TYPE_ROTATION_3D:
			bones.append(joint)
			tracks.append(i)
			rotations.append(sk.get_bone_pose_rotation(joint))
	if hero._carrying():
		weapons.append(hero.launcher)
	elif hero._dual_held():
		weapons.append_array(hero.dual_guns)
	else:
		weapons.append(hero.weapon_mount)
	for gun in weapons:
		held.append(gun.transform)
		release.append(gun.global_transform)
	mag_visible = hero.held_mag.visible
	hero.held_mag.hide()


func sample(hero, elapsed: float) -> void:
	var t := clampf(elapsed,0.,DURATION)
	if last_time==t: return
	last_time=t
	var sk: Skeleton3D = hero.skeleton
	# Shorter travel from a crouched stance. Neither the pelvis nor the
	# hands snap back to an upright idle before the fall.
	var phase := t/DURATION*clip.length
	if quick:
		phase = .544*minf(IMPACT,t)+1.36*maxf(t-IMPACT,0.)
	if crouch:
		phase += (.19 if quick else .87)*maxf(0.,1.-t/IMPACT)
	var blend := smoothstep(0.,.235 if quick else .27,t)
	var pivot := Quaternion(Vector3.UP,yaw*smoothstep(.03,.74,t))
	for i in bones.size():
		var q := clip.rotation_track_interpolate(tracks[i],phase)
		if bones[i]==hips: q = pivot*q
		sk.set_bone_pose_rotation(bones[i],rotations[i].slerp(q,blend))
	var center := pivot*clip.position_track_interpolate(pelvis_track,phase)
	var seat := smoothstep(.70,.94,t)
	center.y += (.155 if quick else .142)*seat
	center = start.lerp(center,blend)+drift*(1.-pow(1.-minf(t/.69,1.),2.))
	sk.set_bone_pose_position(hips,center)
	var across := pivot*Vector3.RIGHT
	# A brief recoil before the knees fold. Let the pack support the
	# shoulders, keeping the head free to drop back and settle to one side.
	var gasp := smoothstep(0.,.095,t)*(1.-smoothstep(.095,.34,t))
	var pack := smoothstep(.78,1.04,t)
	hero._rotate_bone(hero.spine,Quaternion(across,.31*pack-.15*gasp))
	hero._rotate_bone(hero.upper_spine,Quaternion(across,-.84*pack+.09*gasp))
	var look := pivot*Vector3.FORWARD
	var settle := smoothstep(.865,1.36,t)
	var bounce := sin(clampf((t-.916)*13.,0.,PI))*.12
	if hero.neck_index>=0:
		hero._rotate_bone(hero.neck_index,Quaternion(look,side*.36*settle)*Quaternion(across,-.30*settle+.16*gasp+bounce))
	if t>.95:
		_settle(hero,sk,t)
	hero._sync_weapon_mount()
	_drop(t)


func _settle(hero, sk: Skeleton3D, t: float) -> void:
	# The survivor has a deeper pack than the source performer. Let both
	# arms go slack beside it, retaining the unequal timing of the wrists.
	for part in ["Right","Left"]:
		var upper := sk.find_bone(part+"Arm")
		var elbow := sk.find_bone(part+"ForeArm")
		var hand := sk.find_bone(part+"Hand")
		var shoulder := sk.get_bone_global_pose(upper).origin
		var wrist := sk.get_bone_global_pose(hand).origin
		var a := sk.get_bone_pose_rotation(upper)
		var b := sk.get_bone_pose_rotation(elbow)
		var reach := (wrist-shoulder).slide(Vector3.UP).limit_length(.475)
		var rest := shoulder+reach
		rest.y=.075 if part=="Right" else .070
		var pole := sk.get_bone_global_pose(elbow).origin-Vector3.UP*.20
		hero._reach(upper,elbow,hand,rest,pole)
		var relax := smoothstep(.98,1.33 if part=="Right" else 1.44,t)
		sk.set_bone_pose_rotation(upper,a.slerp(sk.get_bone_pose_rotation(upper),relax))
		sk.set_bone_pose_rotation(elbow,b.slerp(sk.get_bone_pose_rotation(elbow),relax))
		var thigh := sk.find_bone(part+"UpLeg")
		var hip := sk.get_bone_global_pose(thigh).origin
		var foot := sk.get_bone_global_pose(sk.find_bone(part+"Foot")).origin
		var target := foot
		target.y = (.074 if quick else .128) if part=="Right" else (.124 if quick else .081)
		var angle := Quaternion(hip.direction_to(foot),hip.direction_to(target))
		hero._rotate_bone(thigh,Quaternion.IDENTITY.slerp(angle,smoothstep(.97,1.28,t)))


# Release the actual equipped model, including both handguns. A ballistic
# drop, one low rebound and a short slide all use the same floor as the rig.
func _drop(t: float) -> void:
	for i in weapons.size():
		var gun := weapons[i]
		if not is_instance_valid(gun): continue
		var hand := 1. if i==0 else -1.
		var initial := release[i]
		var h := maxf(.06,initial.origin.y-floor_origin.y-.063)
		var air := sqrt(2.*h/9.81)
		var clock := maxf(0.,t-.084-.029*i)
		var progress := minf(1.,clock/air)
		var after := maxf(0.,clock-air)
		var rebound := maxf(0.,after*(.94-4.9*after))
		var along := .86*progress + .14*smoothstep(0.,.32,after)
		var target := landing_point+landing*Vector3(hand*1.20,0.,-.21)
		var p := initial.origin.lerp(target,along)
		p.y = initial.origin.y-h*progress*progress+rebound
		var flat := landing*Basis(Vector3.UP,-.24*hand)*Basis(Vector3.FORWARD,hand*PI*.5)
		var spin := initial.basis.orthonormalized().slerp(flat,smoothstep(0.,1.,progress))
		spin *= Basis(Vector3.RIGHT,-.23*sin(progress*PI)+rebound*.89)
		gun.global_transform=Transform3D(spin.scaled(initial.basis.get_scale()),p)


func restore(hero) -> void:
	var sk: Skeleton3D = hero.skeleton
	for i in bones.size(): sk.set_bone_pose_rotation(bones[i],rotations[i])
	sk.set_bone_pose_position(hips,start)
	for i in weapons.size():
		if is_instance_valid(weapons[i]): weapons[i].transform=held[i]
	hero.held_mag.visible=mag_visible
	hero._sync_weapon_mount()

