extends Node3D

const Assets = preload("res://game/asset_io.gd")

signal foot_planted(at: Vector3)

const WALKER_PATH := "res://game/art/Zombie.scn"
const OFFICER_PATH := "res://game/art/Zombie.scn"
const MODEL_SCALE := 1.24
# Median backward movement of the supporting ankle or hand in each in-place clip.
const MOVEMENT_SPEEDS := {&"walk": 0.187, &"chase": 0.448, &"chase_fast": 0.93, &"crawl": 0.167}
const HIT_REACTION_DURATION := 0.42

# The chest responds first, then the head catches up. Keep both in world
# space while the infected turns. Integrate exactly even on sparse crowd ticks.
class Sway:
	var angle := Vector3.ZERO
	var rate := Vector3.ZERO

	func advance(delta: float, damping: float, frequency: float) -> void:
		var c := cos(frequency * delta)
		var s := sin(frequency * delta) / frequency
		var fade := exp(-damping * delta)
		var next_angle := (angle * c + (rate + angle * damping) * s) * fade
		rate = (rate * c - (rate * damping + angle * (frequency * frequency + damping * damping)) * s) * fade
		angle = next_angle

	func reset() -> void:
		angle = Vector3.ZERO
		rate = Vector3.ZERO
# The strike ends on frame 72 of the 30 fps crawl loop.
const CRAWL_STRIKE_END_IN_LOOP := 71.0 / 30.0
# Measured ankle heights above the ground in the walk and chase clips.
const FOOT_PLANT_HEIGHT := 0.205
const FOOT_LIFT_HEIGHT := 0.238

const Wardrobe := preload("res://game/wardrobe.gd")
var outfit: MeshInstance3D
var body_type := 0
var gait_style := 0
var gait_time := 0.0
var gait_bones := PackedInt32Array()
var gait_rest: Array[Quaternion] = []
var leaping_form := false
static var cinder_skin := {}
static var hand_claws: ArrayMesh
static var back_claws: ArrayMesh
var missing_parts := {}
var collapsed_bones := PackedInt32Array()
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
var _head_index := -1
# Stable for the lifetime of this skeleton. Cache only indices, never the current pose.
const SEGMENT_BONES := {
	&"left_foot": [&"LeftFoot", &"LeftToeBase"], &"right_foot": [&"RightFoot", &"RightToeBase"],
	&"left_leg": [&"LeftLeg", &"LeftFoot"], &"right_leg": [&"RightLeg", &"RightFoot"],
	&"left_thigh": [&"LeftUpLeg", &"LeftLeg"], &"right_thigh": [&"RightUpLeg", &"RightLeg"],
	&"left_arm": [&"LeftForeArm", &"LeftHand"], &"right_arm": [&"RightForeArm", &"RightHand"],
	&"left_upper_arm": [&"LeftArm", &"LeftForeArm"], &"right_upper_arm": [&"RightArm", &"RightForeArm"],
	&"left_hand": [&"LeftHand", &"LeftHandMiddle3"], &"right_hand": [&"RightHand", &"RightHandMiddle3"],
}
var _limb_pairs: Dictionary[StringName, Vector2i] = {}
var _spine_index := -1
var _reaction_time := 0.0
var _chest_sway := Sway.new()
var _head_sway := Sway.new()
var _support_roll := 0.0
var _unmodified_spine := Quaternion.IDENTITY
var _unmodified_neck := Quaternion.IDENTITY
var _reaction_applied := false
var strike_index := 0
var clip: StringName = &"idle"
var dead := false
const BURN_FALL: Array[StringName] = [&"burn_fall", &"burn_fall_lean", &"burn_fall_heavy"]
const BUCKLE_TIME := 0.45
# Local axis-angle offsets, in radians, fitted to the three outfit skins at
# ground contact. Rotate the joints so neither forearm disappears into the floor.
const FALL_CONTACT := {
	"RightArm": [Vector3(0,-.344,-.035), Vector3(0,-.183,-.019), Vector3(0,-.469,-.048)],
	"RightForeArm": [Vector3(0,.50,.099), Vector3(0,.11,.037), Vector3(0,.46,.037)],
	"LeftArm": [Vector3.ZERO, Vector3.ZERO, Vector3(0,-.111,.223)],
	"LeftForeArm": [Vector3(0,-.113,-.156), Vector3(0,-.157,-.217), Vector3(0,-.302,-.202)]
}
var collapse_left := 0.0
var has_crawl_strike := false
# Locomotion posed every rendered frame instead of every physics tick (near, visible infected).
var render_driven := false
## The share of real time living infected move in: bullet time slows them, a freeze stops them.
static var time_scale := 1.0
var _render_state: StringName = &"idle"
var _render_speed := 0.0
var _render_continued := false


static var packed_models: Dictionary[String, PackedScene] = {}

static func attach(actor: Node3D, officer: bool, style: int = 1) -> Node3D:
	var path := OFFICER_PATH if officer else WALKER_PATH
	if not packed_models.has(path):
		if not ResourceLoader.exists(path, "PackedScene"): return null
		packed_models[path] = load(path) as PackedScene
	var scene: PackedScene = packed_models[path]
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

	instance.rotation.y = PI
	var rig := new()
	rig.name = "Mocap Infected"
	rig.model = instance
	rig.animation = source
	rig.skeleton = rigs[0] as Skeleton3D
	rig.scale = Vector3.ONE * MODEL_SCALE
	rig.add_child(instance)
	actor.add_child(rig)
	rig.body_type = style
	rig.outfit = Wardrobe.dress(rig.skeleton, style)
	if rig.outfit==null:
		rig.free()
		return null
	rig._initialize_clips()
	for bone in ["Spine1","LeftArm","RightArm","LeftUpLeg","RightUpLeg"]:
		rig.gait_bones.append(rig.skeleton.find_bone(bone))
	rig.gait_bones.append(rig.skeleton.find_bone("Neck"))
	rig.gait_time = float(style)*1.71
	return rig


# The wardrobe skin ends at the wrist. Keep the middle fingers for melee contacts
# and hit tests, but avoid sampling the unused decorative finger channels. Only
# remove constant rotations on this known source rig. Work on a private library
# shared by the crowd, leaving the source scene intact.
static var _crowd_libraries: Dictionary[AnimationLibrary, AnimationLibrary] = {}

static func _crowd_library(source: AnimationLibrary) -> AnimationLibrary:
	if _crowd_libraries.has(source):
		return _crowd_libraries[source]
	var output := AnimationLibrary.new()
	for key in source.get_animation_list():
		var clip := source.get_animation(key).duplicate() as Animation
		for track in range(clip.get_track_count() - 1, -1, -1):
			if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D or clip.track_get_key_count(track) != 1:
				continue
			var path := clip.track_get_path(track)
			if path.get_subname_count() != 1:
				continue
			var bone := String(path.get_subname(0))
			if bone.contains("Hand") and (bone.contains("Thumb") or bone.contains("Index") or bone.contains("Pinky") or bone.contains("Ring")):
				clip.remove_track(track)
		output.add_animation(key, clip)
	# Stop the take after knees, palms and chest touch down. At 2.1 s
	# the source starts lifting its head to crawl. Never play that part.
	for style in BURN_FALL.size():
		var fold := output.get_animation(&"walk_to_crawl").duplicate() as Animation
		fold.length = 1.90
		fold.loop_mode = Animation.LOOP_NONE
		for i in fold.get_track_count():
			if fold.track_get_type(i) != Animation.TYPE_ROTATION_3D: continue
			var path := fold.track_get_path(i)
			if path.get_subname_count() != 1: continue
			var bone := String(path.get_subname(0))
			if not FALL_CONTACT.has(bone): continue
			var turn: Vector3 = FALL_CONTACT[bone][style]
			if turn.is_zero_approx(): continue
			for j in fold.track_get_key_count(i):
				var t := fold.track_get_key_time(i,j)
				if t < 1.12 or t > 2.0: continue
				var original: Quaternion = fold.track_get_key_value(i,j)
				var correction := Quaternion(turn.normalized(),turn.length()*smoothstep(1.12,1.53,t))
				fold.track_set_key_value(i,j,(original*correction).normalized())
		output.add_animation(BURN_FALL[style], fold)
	_crowd_libraries[source] = output
	return output


func _initialize_clips() -> void:
	if animation.has_animation_library(&""):
		var library := _crowd_library(animation.get_animation_library(&""))
		animation.remove_animation_library(&"")
		animation.add_animation_library(&"", library)
	for name in [&"idle", &"walk", &"chase", &"chase_fast", &"crawl"]:
		if animation.has_animation(name):
			var loop_clip:=animation.get_animation(name)
			if loop_clip.loop_mode!=Animation.LOOP_LINEAR:loop_clip.loop_mode=Animation.LOOP_LINEAR
	for name in SMOOTHED_CLIPS:
		if animation.has_animation(name):
			smooth_clip(animation.get_animation(name), SMOOTHED_CLIPS[name])
	for name in [&"melee", &"crawl_melee", &"walk_to_crawl", &"death_back", &"death_hit_back", &"crawl_death"]:
		if animation.has_animation(name):
			var once_clip:=animation.get_animation(name)
			if once_clip.loop_mode!=Animation.LOOP_NONE:once_clip.loop_mode=Animation.LOOP_NONE
	var left := _find_bone([&"LeftHandMiddle3", &"LeftHandMiddle2", &"LeftHand"])
	var right := _find_bone([&"RightHandMiddle3", &"RightHandMiddle2", &"RightHand"])
	hands = PackedInt32Array([left, right])
	_feet = PackedInt32Array([skeleton.find_bone("LeftFoot"), skeleton.find_bone("RightFoot")])
	head_parts = model.find_child("HeadParts", true, false) as Node3D
	_head_center = model.find_child("HeadCenter", true, false) as Node3D
	_neck_stump = model.find_child("NeckStump", true, false) as Node3D
	_head_index = skeleton.find_bone("Head")
	for part: StringName in SEGMENT_BONES:
		var pair: Array = SEGMENT_BONES[part]
		_limb_pairs[part] = Vector2i(skeleton.find_bone(pair[0]), skeleton.find_bone(pair[1]))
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


# The run clips were captured at 30 fps with large joint turns between keys; a sprinter's
# arm moved up to 41 degrees from one key to the next. These clips are resampled at 60 fps
# with a short loop-aware smoothing window so limbs pass through the in-between angles.
const SMOOTHED_CLIPS := {&"chase_fast": 2, &"chase": 1, &"melee_fast": 1}

static func smooth_clip(clip: Animation, radius: int) -> void:
	if clip.has_meta("smoothed"):
		return
	clip.set_meta("smoothed", true)
	var looped := clip.loop_mode == Animation.LOOP_LINEAR
	for track in clip.get_track_count():
		var kind := clip.track_get_type(track)
		var count := clip.track_get_key_count(track)
		if count < 4 or not kind in [Animation.TYPE_ROTATION_3D, Animation.TYPE_POSITION_3D]:
			continue
		var rotation := kind == Animation.TYPE_ROTATION_3D
		# Sample at twice the key rate, then smooth.
		var span := clip.length
		var steps := (count - 1) * 2 if not looped else count * 2
		var samples := []
		var previous := Quaternion.IDENTITY
		for i in steps + 1:
			var at := minf(span, span * i / float(steps))
			if rotation:
				var q: Quaternion = clip.rotation_track_interpolate(track, at)
				if i > 0 and q.dot(previous) < 0.0:
					q = -q
				previous = q
				samples.append(q)
			else:
				samples.append(clip.position_track_interpolate(track, at))
		var smoothed := []
		var last := samples.size() - 1
		for i in samples.size():
			var total = Quaternion(0, 0, 0, 0) if rotation else Vector3.ZERO
			var weight := 0.0
			for offset in range(-radius * 2, radius * 2 + 1):
				var j := i + offset
				if looped:
					j = posmod(j, last)
				else:
					j = clampi(j, 0, last)
				var w := float(radius * 2 + 1 - absi(offset))
				var value = samples[j]
				if rotation and (value as Quaternion).dot(samples[i]) < 0.0:
					value = -(value as Quaternion)
				total += value * w
				weight += w
			smoothed.append((total / weight).normalized() if rotation else total / weight)
		if looped:
			smoothed[last] = smoothed[0]
		while clip.track_get_key_count(track) > 0:
			clip.track_remove_key(track, 0)
		for i in smoothed.size():
			var at := span * i / float(steps)
			if rotation:
				clip.rotation_track_insert_key(track, at, smoothed[i])
			else:
				clip.position_track_insert_key(track, at, smoothed[i])


func _find_bone(candidates: Array) -> int:
	for name: StringName in candidates:
		var index := skeleton.find_bone(name)
		if index >= 0:
			return index
	return -1


static func ground_speed(state: StringName, playback_rate: float) -> float:
	return float(MOVEMENT_SPEEDS[state]) * MODEL_SCALE * playback_rate


# With per_frame, this only picks the clip and its rate; _process poses the skeleton on
# every rendered frame, so fast limbs pass through more in-between angles at high refresh rates.
func locomote(state: StringName, speed: float, delta: float, per_frame := false) -> void:
	if collapse_left > 0.0:
		_set_render_driven(false)
		collapse_left = maxf(0.0, collapse_left - delta)
		_advance_pose(delta)
		return
	if not animation.has_animation(state):
		state = &"chase"
	var pace := 1.0
	if MOVEMENT_SPEEDS.has(state):
		pace = speed / ground_speed(state, 1.0)
	var was_upright := clip in [&"walk", &"chase", &"chase_fast"]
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
	if per_frame:
		_render_continued = was_upright and (render_driven or _render_continued)
		_render_state = state
		_render_speed = speed
		_set_render_driven(true)
		return
	_set_render_driven(false)
	_advance_pose(delta)
	_shape_gait(state,speed,delta)
	if speed > 0.004 and state in [&"walk", &"chase", &"chase_fast"]:
		_step_contacts(was_upright)


func make_leaper() -> void:
	if leaping_form:return
	leaping_form=true
	scale*=Vector3(1.17,.78,1.16)
	var material:=outfit.get_surface_override_material(0) as ShaderMaterial
	if material!=null:
		if not cinder_skin.has(material):
			var ash:=material.duplicate() as ShaderMaterial
			ash.set_shader_parameter(&"ember37",true)
			cinder_skin[material]=ash
		outfit.set_surface_override_material(0,cinder_skin[material])
	# Each articulated cluster costs a single surface. The scorched neck and
	# shoulders now follow the full body skin, without rigid floating plates.
	if hand_claws==null:
		hand_claws=_talons37(false)
		back_claws=_talons37(true)
	for bone_name in ["LeftHand","RightHand","Spine2"]:
		var anchor:=BoneAttachment3D.new()
		skeleton.add_child(anchor)
		anchor.bone_name=bone_name
		var keratin:=MeshInstance3D.new()
		keratin.mesh=back_claws if bone_name=="Spine2" else hand_claws
		anchor.add_child(keratin)

static func _talons37(back:bool)->ArrayMesh:
	var surf:=SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count:=7 if back else 4
	var offset:float=(count-1)*.5
	for k in count:
		var i:=k-offset
		var ratio:=absf(i)/offset
		var root:=Vector3(i*.051,.046-.015*ratio,-.080) if back else Vector3(i*.026,.074,.015)
		var length:=.192-.068*ratio+.019*sin(k*4.16) if back else .168-.025*ratio
		var rad:=.039-.014*ratio if back else .016
		var base:=k*7*8
		for n in 7:
			var t:=float(n)/6.
			var tilt:=t*t
			var center:=Vector3(i*.018*t,t*.52-tilt*.29,-t*.82) if back else Vector3(i*.102*t,t*.93,t*.14+tilt*.44)
			var width:=rad*pow(1.-t*.994,.81)*([.86,1.14,.95,1.,.92,1.,.31][n] as float)
			for j in 8:
				var a:=j*TAU/8.
				var r:=width*(1. if j%2==0 else .87)
				var edge:=Vector3(cos(a),sin(a),sin(a)*.29) if back else Vector3(cos(a),-sin(a)*.33,sin(a)*.81)
				var col:=Color("492424").lerp(Color("1c1516"),minf(1.,t*1.88)).lerp(Color("c8ab80"),smoothstep(.49,1.,t))
				if back and n==1:col=Color("cd5b28")
				surf.set_color(col)
				surf.add_vertex(root+center*length+edge*r)
				if n==0:continue
				var v:=base+n*8+j
				var w:=base+n*8+(j+1)%8
				for id in [v-8,v,w,w,w-8,v-8]:surf.add_index(id)
	surf.generate_normals()
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.roughness=.47
	surf.set_material(mat)
	return surf.commit()



func _shape_gait(state: StringName,speed: float,delta: float) -> void:
	if not state in [&"walk",&"chase",&"chase_fast"] or speed<=0.004:
		_support_roll = 0.0
		return
	gait_time += delta*(5.0 if state==&"walk" else 8.0)*(1.0+0.055*gait_style)
	var cycle := sin(gait_time)
	var lift := maxf(0.0,cycle)
	var angles: Array
	match gait_style:
		1: angles = [0.09,0.15*cycle,-0.08,0.17*lift,-0.04*cycle]
		2: angles = [0.22,0.48+0.08*cycle,0.40-0.09*cycle,0.06*cycle,-0.06*cycle]
		3: angles = [0.05+0.08*cycle,0.30*cycle,-0.32*cycle,0.16*cycle,-0.16*cycle]
		4: angles = [0.25+0.04*cycle,-0.18*cycle,0.25,0.05*cycle,-0.21*lift]
		_: angles = [0.03,0.04*cycle,-0.04*cycle,0.02*cycle,-0.02*cycle]
	if leaping_form: angles[0]+=0.27
	# Counterbalance the shoulders with a delayed, asymmetric head bob.
	var weight := clampf(speed*1.8,0.,1.)
	# Delay the trunk's weight transfer behind actual ankle contacts. Both feet
	# down or both airborne means no extra roll. The neck counterbalances below.
	var support := float(_foot_lifted[0]) - float(_foot_lifted[1])
	_support_roll = lerpf(_support_roll, support, 1.0 - exp(-11.0 * delta))
	var roll: float = (0.63*sin(gait_time-.51)+0.86*_support_roll)*[.052,.076,.096][body_type]*weight
	angles[0]+=absf(cycle)*weight*.046
	angles.append((.036*sin(gait_time*2.-.61)+.038*body_type)*weight)
	for i in gait_bones.size():
		var index := gait_bones[i]
		var rot := skeleton.get_bone_pose_rotation(index)
		gait_rest.append(rot)
		var inverse:=skeleton.get_bone_global_pose(index).basis.inverse()
		var axis := (inverse*Vector3.RIGHT).normalized()
		var pose := rot*Quaternion(axis,angles[i])
		if i==0 or i==5:
			var side := (inverse*Vector3.BACK).normalized()
			pose=pose*Quaternion(side,roll*(1. if i==0 else -1.47))
		skeleton.set_bone_pose_rotation(index,pose)

func _step_contacts(continued: bool) -> void:
	var floor_height := global_position.y
	# Heights were measured on a walker; a scaled giant lifts its feet proportionally higher.
	var size := global_basis.get_scale().y / MODEL_SCALE
	for i in _feet.size():
		if _feet[i] < 0:
			continue
		var at := skeleton.to_global(skeleton.get_bone_global_pose(_feet[i]).origin)
		var was_lifted := continued and _foot_lifted[i] == 1
		var threshold := (FOOT_PLANT_HEIGHT if was_lifted else FOOT_LIFT_HEIGHT) * size
		var lifted := at.y - floor_height > threshold
		if was_lifted and not lifted:
			at.y = floor_height
			foot_planted.emit(at)
		_foot_lifted[i] = int(lifted)


func _set_render_driven(enabled: bool) -> void:
	if enabled == render_driven:
		return
	render_driven = enabled
	set_process(enabled or dead)


func enter_crawl() -> void:
	_set_render_driven(false)
	clip = &"walk_to_crawl"
	animation.speed_scale = 1.36
	animation.play(clip, 0.07)
	collapse_left = minf(2.35, animation.get_animation(clip).length) / animation.speed_scale
	_advance_pose(0.0)


func begin_attack(crawling: bool) -> float:
	_set_render_driven(false)
	var attacks := [&"melee", &"melee_alt", &"melee_fast"]
	clip = attacks[strike_index % attacks.size()]
	if not animation.has_animation(clip): clip = &"melee"
	strike_index += 1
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
	if dead or _spine_index < 0 or axis.is_zero_approx() or collapse_left > 0.0:
		return
	# Consecutive impulses add without resetting the pose or stacking indefinitely.
	var impulse := axis.normalized() * strength * (0.65 if clip in [&"crawl", &"crawl_melee"] else 1.0)
	_chest_sway.rate = (_chest_sway.rate + impulse * 49.0).limit_length(15.0)
	_head_sway.rate = (_head_sway.rate + impulse * 32.0).limit_length(9.2)
	_reaction_time = HIT_REACTION_DURATION


func _clear_hit_pose() -> void:
	if _reaction_applied:
		skeleton.set_bone_pose_rotation(_spine_index, _unmodified_spine)
		if _neck_index >= 0:
			skeleton.set_bone_pose_rotation(_neck_index, _unmodified_neck)
		_reaction_applied = false


func _restore_motion_layers() -> void:
	for i in gait_rest.size(): skeleton.set_bone_pose_rotation(gait_bones[i],gait_rest[i])
	gait_rest.clear()
	_clear_hit_pose()


func _advance_pose(delta: float) -> void:
	_restore_motion_layers()
	animation.advance(delta)
	for index in collapsed_bones:
		skeleton.set_bone_pose_scale(index, Vector3.ONE * 0.001)
	if _reaction_time <= 0.0:
		return
	_reaction_time = maxf(0.0, _reaction_time - delta)
	if _reaction_time <= 0.0:
		_chest_sway.reset()
		_head_sway.reset()
		return
	_chest_sway.advance(delta, 14.0, 24.0)
	_head_sway.advance(delta, 11.0, 14.0)
	var fade := smoothstep(0.0, 0.08, _reaction_time)
	var chest := _chest_sway.angle.limit_length(0.32)
	var lag := ((_head_sway.angle - chest) * 0.82).limit_length(0.15)
	_unmodified_spine = skeleton.get_bone_pose_rotation(_spine_index)
	_sway_bone(_spine_index, _unmodified_spine, chest * fade)
	if _neck_index >= 0:
		_unmodified_neck = skeleton.get_bone_pose_rotation(_neck_index)
		_sway_bone(_neck_index, _unmodified_neck, lag * fade)
	_reaction_applied = true


func _sway_bone(index: int, base: Quaternion, displacement: Vector3) -> void:
	if displacement.length_squared() < 0.00000001:
		return
	var axes := skeleton.global_basis * skeleton.get_bone_global_pose(index).basis
	var axis := (axes.inverse() * displacement).normalized()
	skeleton.set_bone_pose_rotation(index, (base * Quaternion(axis, displacement.length())).normalized())


func hand_positions() -> PackedVector3Array:
	var positions := PackedVector3Array()
	for hand in hands:
		var point := Vector3.INF
		if hand >= 0:
			point = skeleton.to_global(skeleton.get_bone_global_pose(hand).origin)
		positions.append(point)
	return positions


func torso_segment() -> PackedVector3Array:
	if probing:
		if torso_cache.is_empty():torso_cache=_sample_torso()
		return torso_cache
	return _sample_torso()

func _sample_torso() -> PackedVector3Array:
	if _hips_index < 0 or _neck_index < 0:
		return PackedVector3Array()
	return PackedVector3Array([
		skeleton.to_global(skeleton.get_bone_global_pose(_hips_index).origin),
		skeleton.to_global(skeleton.get_bone_global_pose(_neck_index).origin),
	])


func head_target() -> Transform3D:
	if is_instance_valid(_head_center):
		return _head_center.global_transform.orthonormalized()
	var head_index := _head_index
	if head_index >= 0 and _neck_index >= 0:
		var base := skeleton.to_global(skeleton.get_bone_global_pose(head_index).origin)
		var neck := skeleton.to_global(skeleton.get_bone_global_pose(_neck_index).origin)
		return Transform3D(global_basis.orthonormalized(), base + neck.direction_to(base) * 0.10)
	var torso := torso_segment()
	var axes := global_basis.orthonormalized()
	if torso.size() == 2:
		var up := (torso[1] - torso[0]).normalized()
		var across := axes.x
		return Transform3D(Basis(across, up, across.cross(up)).orthonormalized(), torso[1] + up * 0.14)
	return Transform3D(axes, global_position + Vector3.UP * 2.07)


func set_head_lost() -> bool:
	var head := skeleton.find_bone("Head")
	if head < 0: return false
	collapsed_bones.append(head)
	skeleton.set_bone_pose_scale(head, Vector3.ONE * 0.001)
	if is_instance_valid(head_parts):
		head_parts.hide()
	if is_instance_valid(_neck_stump):
		_neck_stump.show()
	return true


func set_limb_lost(part: StringName) -> void:
	if missing_parts.has(part):
		return
	missing_parts[part] = true
	var mesh := limb_mesh(part)
	if mesh != null:
		mesh.hide()
	var side := "Left" if part.begins_with("left") else "Right"
	var index := skeleton.find_bone(side + ("ForeArm" if part.ends_with("arm") else "Leg"))
	if index >= 0:
		collapsed_bones.append(index)
		skeleton.set_bone_pose_scale(index, Vector3.ONE * 0.001)
	var name := side + ("ArmStump" if part.ends_with("arm") else "Stump")
	var stump := model.find_child(name, true, false) as Node3D
	if stump != null:
		stump.show()


func limb_mesh(part: StringName) -> MeshInstance3D:
	var side := "Left" if part.begins_with("left") else "Right"
	var name := "Lower" + side + ("Arm" if part.ends_with("arm") else "Leg")
	return model.find_child(name, true, false) as MeshInstance3D


# A cursor query can re-test the same volume from several screen samples.
# The owner enables this only for the duration of one synchronous query.
var probing:=false
var segments:Dictionary={}
var torso_cache:=PackedVector3Array()
func begin_probe() -> void:
	segments.clear()
	torso_cache.clear()
	probing=true

func limb_segment(part: StringName) -> PackedVector3Array:
	if probing:
		if not segments.has(part):segments[part]=_sample_limb(part)
		return segments[part]
	return _sample_limb(part)

func _sample_limb(part:StringName) -> PackedVector3Array:
	var pair: Vector2i = _limb_pairs.get(part, Vector2i(-1, -1))
	if pair.x < 0 or pair.y < 0:
		return PackedVector3Array()
	var world := skeleton.global_transform
	return PackedVector3Array([
		world * skeleton.get_bone_global_pose(pair.x).origin,
		world * skeleton.get_bone_global_pose(pair.y).origin,
	])


func buckle(delta: float) -> void:
	if clip not in BURN_FALL:
		_set_render_driven(false)
		_restore_motion_layers()
		_reaction_time = 0.0
		collapse_left = 0.0
		var low := clip in [&"crawl", &"crawl_melee"]
		var start := 1.50 if low else .42
		if clip == &"walk_to_crawl" and animation.is_playing():
			start = clampf(animation.current_animation_position, start, 1.5)
		clip = BURN_FALL[clampi(body_type,0,2)]
		animation.speed_scale = .44 if start >= 1.5 else 1.22 + float(gait_style % 3) * .065
		animation.play(clip, .20 if low else .145)
		animation.seek(start, false)
	if delta > 0.0:
		_advance_pose(delta)


func play_death(direction: Vector3, crawling: bool, burned := false) -> float:
	_set_render_driven(false)
	_restore_motion_layers()
	_reaction_time = 0.0
	dead = true
	if burned:
		buckle(0.0)
		set_process(true)
		# Finish the same unbroken take even when fire damage crossed
		# the entire wind-down interval in a single update.
		if not animation.is_playing(): return .01
		return maxf(.01, (animation.current_animation_length-animation.current_animation_position)/animation.speed_scale)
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
	# The manual player samples on this frame's _process. A zero-time
	# evaluation first would skin the same skeleton twice during a blast.
	set_process(true)
	return animation.get_animation(clip).length


func _process(delta: float) -> void:
	if clip not in BURN_FALL:
		delta *= time_scale
	if render_driven and not dead:
		_advance_pose(delta)
		_shape_gait(_render_state, _render_speed, delta)
		if _render_speed > 0.004 and _render_state in [&"walk", &"chase", &"chase_fast"]:
			_step_contacts(_render_continued)
			_render_continued = true
		else:
			_render_continued = false
		return
	if dead and animation.is_playing():
		animation.advance(delta)
	for index in collapsed_bones:
		skeleton.set_bone_pose_scale(index, Vector3.ONE * 0.001)
	if dead and not animation.is_playing():set_process(false)

# Rest-pose samples put each mark on the visible clothing, even where the gameplay
# collision ellipsoid extends beyond it. Sample sets and patch art are shared.
const WOUND_BINDS := {
	-1: [13], 0: [0,1,2,3,18,19], 1: [16], 2: [5],
	3: [7,8], 4: [10,11], 5: [6], 6: [9], 7: [12], 8: [15]
}
static var surface_samples := {}
var entry_patches: Array[MeshInstance3D] = []
static var wound_quad: QuadMesh

func mark_entry(point: Vector3, direction: Vector3, region: int) -> void:
	if not surface_samples.has(body_type):
		var groups := {}
		var file := FileAccess.open("res://game/art/cast/"+Wardrobe.FILES[body_type]+".surface",FileAccess.READ)
		if file==null or file.get_length()%28!=0: return
		while file.get_position() < file.get_length():
			var bind := file.get_32()
			var pos := Vector3(file.get_float(),file.get_float(),file.get_float())
			var normal := Vector3(file.get_float(),file.get_float(),file.get_float())
			if not groups.has(bind): groups[bind] = PackedVector3Array()
			groups[bind].append(pos)
			groups[bind].append(normal)
		surface_samples[body_type] = groups
	var best := INF
	var best_bind := -1
	var entry := Vector3.ZERO
	var facing := Vector3.UP
	for bind: int in WOUND_BINDS.get(region,[1,2,3]):
		var bone := outfit.skin.get_bind_bone(bind)
		var inverse_bind := outfit.skin.get_bind_pose(bind)
		var world := skeleton.global_transform * skeleton.get_bone_global_pose(bone) * inverse_bind
		if absf(world.basis.determinant()) < 0.00001: continue
		var inv:=world.affine_inverse()
		var local := inv * point
		var incoming := (inv.basis * direction).normalized()
		var samples: PackedVector3Array = surface_samples[body_type].get(bind,PackedVector3Array())
		for i in range(0,samples.size(),2):
			var gap:=local.distance_squared_to(samples[i])
			if gap>=best:continue
			var cost := gap + 0.06 * maxf(0.0,incoming.dot(samples[i+1]))
			if cost < best:
				best = cost
				best_bind = bind
				entry = inverse_bind * samples[i]
				facing = (inverse_bind.basis * samples[i+1]).normalized()
	if best_bind < 0: return
	var target := outfit.skin.get_bind_bone(best_bind)
	var anchor_name := "Wounds_" + str(target)
	var anchor := skeleton.get_node_or_null(anchor_name) as BoneAttachment3D
	if anchor == null:
		anchor = BoneAttachment3D.new()
		anchor.name = anchor_name
		skeleton.add_child(anchor)
		anchor.bone_idx = target
	if wound_quad == null:
		wound_quad = QuadMesh.new()
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = Assets.texture("res://game/art/cast/entry.png")
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.78
		wound_quad.material = mat
	var patch: MeshInstance3D
	if entry_patches.size()>=12:
		patch = entry_patches.pop_front()
		patch.get_parent().remove_child(patch)
	else:
		patch = MeshInstance3D.new()
	entry_patches.append(patch)
	patch.name = "Entry"
	patch.mesh = wound_quad
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	anchor.add_child(patch)
	var up := Vector3.RIGHT if absf(facing.y)>0.9 else Vector3.UP
	patch.transform = Transform3D(Basis.looking_at(facing,up,true).scaled(Vector3.ONE*0.145),entry+0.009*facing)

var lighter:=false
func detail(compact:bool) -> void:
	if lighter==compact or not is_instance_valid(outfit):return
	var mat:=outfit.get_surface_override_material(0)
	outfit.mesh=Wardrobe.crowd_mesh(body_type) if compact else Wardrobe.meshes[body_type]
	if mat!=null:outfit.set_surface_override_material(0,mat)
	lighter=compact
