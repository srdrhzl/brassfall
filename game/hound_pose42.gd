extends RefCounted
# Quaternius dog and wolf share a rig. Work in skeleton space (+X nose,
# +Z up). The imported walk clip does not have a flight phase or a bite.
const CHASE := 0
const WINDUP := 1
const LUNGE := 2
const RECOVER := 3
const FORE := [5,9]
const HIND := [22,18]
const UP := Vector3.BACK
var sk: Skeleton3D
var bone := PackedVector3Array()
var rest: Array[Quaternion] = []
var unit := PackedFloat32Array()
var previous := Vector3.ZERO
var last_angle := 0.
var reach := 0.
var scale := 1.
var speed := 0.
var travel := 0.
var lateral := 0.
var bearing := 0.
var lean := 0.
var phase := 0.
var clock := 0.
var run := 0.
var walk := 0.
var stride := 0.
var wolf := false
var lead := 0
var bite := 0.
var previous_bite := false
var jaw := MeshInstance3D.new()
static var muzzle: ArrayMesh


func setup(c) -> void:
	sk = c.model.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	c.anim.stop()
	sk.reset_bone_poses()
	previous = c.position
	last_angle = c.rotation.y
	scale = sk.global_basis.x.length()
	wolf = c.kind==&"wolf"
	phase = fposmod(c.approach*7.,1.)
	lead = int(c.flank>0.)
	clock = phase*4.
	for i in sk.get_bone_count():
		var x := sk.get_bone_global_rest(i)
		bone.append(x.origin)
		rest.append(x.basis.orthonormalized().get_rotation_quaternion())
		var parent := sk.get_bone_parent(i)
		unit.append(bone[i].distance_to(bone[parent]) if parent>=0 else 0.)
	reach = unit[6]+unit[7]
	if muzzle==null: muzzle=_mandible()
	jaw.mesh=muzzle
	jaw.name="Mandible"
	sk.add_child(jaw)
	advance(c,0.)


# Advance stride by the distance actually covered after obstacle resolution,
# so a blocked animal never runs in place. Use a different pair of leading
# paws for alternate animals.
func track(c, prey: Vector3, delta: float) -> void:
	if delta<=0.: return
	var frame: Basis = c.basis.orthonormalized().transposed()
	var dp: Vector3 = (frame*(c.position-previous)).slide(Vector3.UP)
	previous = c.position
	var dst := frame*(prey-previous)
	var angle := clampf(atan2(-dst.x,-dst.z),-.59,.59)
	bearing = lerpf(bearing,angle,1.-exp(-delta*17.))
	var turn := angle_difference(last_angle,c.rotation.y)
	last_angle = c.rotation.y
	lean = lerpf(lean,clampf(turn/delta*.048,-.19,.19),1.-exp(-delta*10.))
	if c.state==LUNGE:
		if c.bitten and not previous_bite: bite=1.
		previous_bite=c.bitten
		return
	previous_bite=false
	var distance := minf(dp.length(),delta*8.)
	speed = lerpf(speed,distance/delta,1.-exp(-delta*25.))
	var drive := clampf(speed/(6. if not wolf else 5.6),0.,1.12)
	run = smoothstep(.23,.66,drive)
	walk = smoothstep(.04,.25,drive)
	var step := maxf(.5,lerpf(.59,1.65,drive)*float(c.stride))
	stride = step/scale
	var signed := -1. if dp.z>absf(dp.x)*.47 else 1.
	travel = lerpf(travel,-dp.z/maxf(distance,.0001)*signed,1.-exp(-delta*19.))
	lateral = lerpf(lateral,dp.x/maxf(distance,.0001)*signed,1.-exp(-delta*18.))
	phase = fposmod(phase+signed*distance/step,1.)


func advance(c, delta: float) -> void:
	if not is_instance_valid(sk) or c.state>RECOVER: return
	clock += delta
	bite = maxf(0.,bite-delta*8.5)
	var wind := smoothstep(0.,1.,1.-c.timer/.22) if c.state==WINDUP else 0.
	var leap := clampf(1.-c.timer/.30,0.,1.) if c.state==LUNGE else 0.
	var recovery := clampf(1.-c.timer/.55,0.,1.) if c.state==RECOVER else 0.
	var brace := 1.-smoothstep(.07,.37,recovery) if c.state==RECOVER else 0.
	if c.state==LUNGE:
		wind=1.-smoothstep(0.,.285,leap)
		brace=smoothstep(.78,1.,leap)
	var air := 4.*leap*(1.-leap)
	var strike := sin(PI*smoothstep(.24,1.,leap))
	var land := sin(PI*smoothstep(0.,.35,recovery))
	var gait := 0. if c.state==LUNGE else 1.-maxf(wind,brace)
	var rush := run*gait
	var moving := walk*gait
	var swing := TAU*(phase-.13)
	var compress := .045 +.105*moving+.067*rush+.245*wind+.19*land+.10*brace
	var rock := .103*rush*cos(swing)
	var heave := .047*moving*cos(swing*2.-PI)+.011*sin(clock*4.2)
	var rise := -.105*wind+.07*air-.082*land
	var pitch := -.12*rush*cos(swing)-.047*moving-.095*wind+.35*air*cos(PI*leap)-.12*brace
	var tilt := Quaternion(Vector3.RIGHT,lean+.024*moving*sin(swing))
	var hips := tilt*Quaternion(Vector3.UP,-pitch+.075*rush*sin(swing))
	var chest := tilt*Quaternion(Vector3.UP,-pitch-.085*rush*sin(swing))
	var start := bone[0]+Vector3(-.16*wind+.10*strike,0.,-compress+rock+heave+rise)*reach
	var mid := start+hips*(bone[1]-bone[0])
	c.model.position.y=air*float(c.length)*.238
	sk.set_bone_pose_position(0,start)
	sk.set_bone_pose_rotation(0,hips*rest[0])
	_pose(1,hips,chest)
	# Neck ahead of the shoulders, chin tucked in the pursuit. A short
	# forward snap, then the head recoils from contact and tracks the prey.
	var turn := Quaternion(UP,bearing)
	var tuck := .24*rush+.21*moving+.31*wind+.37*strike+.11*land
	var neck := Quaternion(UP,bearing*.46)*Quaternion(Vector3.UP,tuck-.12*bite-.03*sin(clock*4.))
	var skull := turn*Quaternion(Vector3.UP,.14*moving+.09*wind-.30*strike+.24*bite+.04*land)
	_pose(2,chest,neck)
	_pose(3,neck,skull)
	# The supplied mesh ends at a rigid snout. Extend the same skull
	# transform with an articulated lower jaw that closes on bite contact.
	var head := mid+chest*(bone[2]-bone[1])+neck*(bone[3]-bone[2])
	var hinge := Vector3(.26,.035 if wolf else .021,-.173 if wolf else -.18)
	var opening := .07+.085*moving+.036*sin(clock*9.6)
	opening += wind*.15+air*.41+.10*brace
	if c.bitten and c.state==LUNGE: opening=.06
	var pivot := Basis(skull)*Basis(Vector3.UP,opening+(.105 if wolf else 0.))
	jaw.transform=Transform3D(pivot.scaled(Vector3.ONE*unit[4]),head+skull*(hinge*unit[4]))
	var prev := hips
	for k in 4:
		var waving := .077*sin(clock*5.6-.47*k)+lean*1.30
		var flag := (.17 if wolf else -.19)*(.52+.48*moving)+.25*air-.20*wind
		var tail := Quaternion(UP,waving)*Quaternion(Vector3.UP,flag+.135*sin(swing-k*.62)*moving)
		_pose(13+k,prev,tail)
		prev=tail
	for side in 2:
		var lag := 0. if side==lead else lerpf(.50,.104,run)
		_leg(FORE[side],mid,chest,phase-lag,true,side,gait,wind,air,leap,brace)
		_leg(HIND[side],start,hips,phase-.50-lag,false,side,gait,wind,air,leap,brace)


func _pose(i: int, parent: Quaternion, current: Quaternion) -> void:
	var p := sk.get_bone_parent(i)
	sk.set_bone_pose_rotation(i,(parent*rest[p]).inverse()*current*rest[i])


func _leg(i: int, parent: Vector3, swing: Quaternion, clock_phase: float, front: bool, side: int, gait: float, wind: float, air: float, leap: float, brace: float) -> void:
	var root := parent+swing*(bone[i]-bone[1 if front else 0])
	var t := fposmod(clock_phase,1.)
	var duty := lerpf(.415,.158,run)
	var lift := clampf((t-duty)/(1.-duty),0.,1.)
	var reach_leg := unit[i+1]+unit[i+2]
	var span := minf(stride*duty,reach_leg*.97)
	var spread := 0.
	var step := span*(.5-t/duty)
	var curl := 0.
	var raised := 0.
	if lift>0.:
		var u := lift*PI
		step = -span*.5*cos(u)-span*.31*sin(2.*u)
		raised = (.28+.13*run)*sin(u)*(.84+.16*cos(u))
		curl = -.73*sin(u)+.26*sin(2.*u)
	var blend := walk*gait
	var stagger := .12 if side==lead else -.12
	var x := step*travel*blend
	var y := -step*lateral*blend
	x += reach_leg*((.28 if front else -.25)+stagger)*wind
	x += reach_leg*((.16 if front else -.18)+stagger)*brace
	spread = (.12*wind+.12*brace)*(-1. if side==0 else 1.)
	var z := raised*reach_leg*blend
	var floor_z := bone[i+2].z+.018*reach_leg
	var target := bone[i+2]+Vector3(x,y+spread*reach_leg,z)
	target.z = floor_z+z
	if air>0.:
		var drive := smoothstep(0.,.23,leap)*(1.-smoothstep(.72,1.,leap))
		var extend := .84+.09*stagger if front else -.81+.15*stagger
		var paw := Vector3(extend,spread,-.38-.10*stagger)
		target = target.lerp(root+paw*reach_leg,drive)
		curl = lerpf(curl,-.47 if front else -1.08,drive)
	# Joint arc from the measured upper and lower bone lengths. Front
	# elbows fold back, hind knees fold forward. Keep paws flat on stance.
	var first := unit[i+1]
	var second := unit[i+2]
	var along := root.direction_to(target)
	var dist := clampf(root.distance_to(target),absf(first-second)+.00001,reach_leg*.998)
	var bend := Vector3(-along.z,0.,along.x).normalized()*(-1. if front else 1.)
	var a := (first*first+dist*dist-second*second)/(2.*dist)
	var elbow := along*a+bend*sqrt(maxf(0.,first*first-a*a))
	var thigh := Quaternion(bone[i].direction_to(bone[i+1]),elbow.normalized())
	var shin := Quaternion(bone[i+1].direction_to(bone[i+2]),(along*dist-elbow).normalized())
	_pose(i,swing,thigh)
	_pose(i+1,thigh,shin)
	_pose(i+2,shin,Quaternion(Vector3.UP,-curl*maxf(gait,air)))


static func _mandible() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coat := StandardMaterial3D.new()
	coat.vertex_color_use_as_albedo=true
	coat.cull_mode=BaseMaterial3D.CULL_DISABLED
	coat.roughness=.85
	st.set_material(coat)
	var gum := Color("#732324")
	var fur := Color("#372f2a")
	var tooth := Color("#e7d5ac")
	for side:float in [-1.,1.]:
		var a:=Vector3(.0,side*.259,-.022)
		var b:=Vector3(.721,side*.151,-.024)
		var c:=Vector3(.677,side*.137,-.125)
		var d:=Vector3(.03,side*.212,-.205)
		st.set_color(fur)
		for p in [a,b,c,c,d,a,d,c,Vector3(.68,0.,-.141),Vector3(.68,0.,-.141),Vector3(0.,0.,-.222),d,c,b,Vector3(.721,0.,-.024),Vector3(.721,0.,-.024),Vector3(.68,0.,-.141),c]:
			st.add_vertex(p)
		st.set_color(gum)
		for p in [a,b,Vector3(.721,0.,-.024),Vector3(.721,0.,-.024),Vector3.ZERO,a]:st.add_vertex(p)
		st.set_color(tooth)
		for j in 3:
			var root := a.lerp(b,.85-.13*j)
			var tip := root+Vector3(-.018,0.,.14 if j==0 else .072)
			var base := root+Vector3(0.,-.043*side,-.005)
			var back := root-Vector3(.055,0.,0.)
			for p in [root,tip,back,back,tip,base,base,tip,root]:st.add_vertex(p)
	st.set_smooth_group(-1)
	st.generate_normals()
	return st.commit()

