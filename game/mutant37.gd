extends RefCounted
## Profiles in metres in the reference wardrobe A-pose. A single surface with
## the same skin follows the animation, hit reaction, amputations and falls.
const Pose := preload("res://game/reference_skin.gd")
const HEAVY := 1
const COLLECTOR := 5
const GIANT := 7
const TISSUE := """
shader_type spatial;
uniform vec3 warning : source_color = vec3(1.,.49,.2);
uniform float pulse = 0.;
varying vec3 rest;
void vertex() {
	rest = vec3(UV2,UV.x);
}
float hash(vec2 p){
	vec3 v=fract(p.xyx*vec3(.1031,.11369,.13787));
	v+=dot(v,v.yzx+19.19);
	return fract((v.x+v.y)*v.z);
}
float noise(vec2 p){
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
void fragment(){
	// Bind-space mapping keeps bruises fixed under skinning and across
	// the closed side of each tendon. Width filtering limits distant shimmer.
	vec2 p = rest.xy + rest.z*vec2(.724,-.495);
	float clear=1.-smoothstep(.002,.016,length(fwidth(p)));
	float mottled=noise(9.*p)*.54+noise(31.*p)*.33+noise(78.*p)*.13;
	float grain=(noise(180.*p)-.5)*clear;
	float pooled=noise(p*vec2(67.,6.)+mottled*1.73);
	float threads=noise(p*vec2(121.,22.)+mottled*2.7);
	float wound=smoothstep(.55,.72,mottled*.79+pooled*.21+grain*.14);
	float web=abs(noise(p*17.+mottled*.76)-.5);
	float vein=(1.-smoothstep(.008,.047,web))*smoothstep(.36,.65,mottled);
	float raw=smoothstep(.07,.38,COLOR.r);
	float horn=smoothstep(.50,.61,COLOR.r);
	float cloth=smoothstep(.78,.86,COLOR.r);
	vec3 skin=mix(vec3(.59,.59,.53),vec3(.49,.365,.335),smoothstep(.21,.65,mottled));
	skin*=mix(vec3(1.),vec3(.53,.31,.44),vein*.9);
	vec3 muscle=mix(vec3(.19,.054,.059),vec3(.58,.202,.161),threads*.74+mottled*.26);
	vec3 tissue=mix(skin,muscle,raw);
	tissue=mix(tissue,vec3(.105,.013,.015),wound*.88);
	vec3 ivory=mix(vec3(.14,.051,.042),vec3(.67,.63,.51),smoothstep(.26,.98,UV.y+grain*.07));
	ivory*=.82+threads*.29;
	tissue=mix(tissue,ivory,horn);
	float dust=smoothstep(.33,.74,mottled);
	vec3 cotton=mix(vec3(.64,.69,.64),vec3(.20,.19,.16),dust);
	cotton=mix(cotton,vec3(.106,.027,.018),wound);
	cotton*=.98+.09*clear*cos(p.y*1230.);
	tissue=mix(tissue,cotton,cloth);
	float relief=(mottled-.5)*.032+(vein*.0025+threads*.0038+grain*.0024)*clear;
	vec3 ex=dFdx(VERTEX), ey=dFdy(VERTEX);
	vec3 a=cross(ey,NORMAL), b=cross(NORMAL,ex);
	float det=dot(ex,a);
	vec3 slope=(a*dFdx(relief)+b*dFdy(relief))*sign(det);
	NORMAL=normalize(NORMAL-clamp(slope/max(abs(det),.0000001),vec3(-.42),vec3(.42)));
	tissue*=.94+grain*.15+(mottled-.5)*.34;
	ALBEDO=tissue*COLOR.g;
	ROUGHNESS=mix(mix(.70,.49,max(wound,raw))+.13*grain,.85,max(cloth,horn));
	SPECULAR=.30+.09*raw;
	float rim=pow(1.-max(0.,dot(NORMAL,VIEW)),3.);
	EMISSION=vec3(.12,.095,.108)*rim*(1.-cloth)+warning*(.08+pulse*.98)*COLOR.b;
}
"""
static var _library:Dictionary={}
static var _shader:Shader
static var _giant_material:ShaderMaterial
static var _dress:Dictionary={}

static func prewarm()->void:
	if _shader!=null:return
	_shader=Shader.new()
	_shader.code=TISSUE
	_giant_material=ShaderMaterial.new()
	_giant_material.shader=_shader
	for r in 6:_cache(r,r%3)
	for s in 3:_cache(GIANT,s)

static func _cache(role:int,style:int)->ArrayMesh:
	var key:=role*4+style
	if not _library.has(key):
		var builder:=new()
		_library[key]=builder._make(role,style)
	return _library[key]

static func giant(rig:Node3D)->void:
	if is_instance_valid(rig):actor(rig.get("skeleton"),GIANT,Color.WHITE)

static func actor(skeleton:Skeleton3D,role:int,ink:Color)->MeshInstance3D:
	if not is_instance_valid(skeleton):return null
	var rig:Node=skeleton
	while rig!=null and not rig.has_method("set_limb_lost"):
		rig=rig.get_parent()
	if not is_instance_valid(rig):return null
	var layer:MeshInstance3D=rig.get("outfit")
	if not is_instance_valid(layer) or layer.skin==null:return null
	prewarm()
	# Keep the purchased outfit's skin, normal and AO maps, without bright
	# clothing bands leaking out through the enlarged shoulder line.
	if role in [GIANT, HEAVY, COLLECTOR]:
		var fabric:=layer.get_surface_override_material(0) as ShaderMaterial
		if fabric:
			if not _dress.has(fabric):
				var overshirt:=fabric.duplicate() as ShaderMaterial
				overshirt.set_shader_parameter("giant_fit",1)
				overshirt.set_shader_parameter("ember37",false)
				_dress[fabric]=overshirt
			layer.set_surface_override_material(0,_dress[fabric])
	var growth:=MeshInstance3D.new()
	growth.name="MutantTissue"
	growth.mesh=_cache(role,int(rig.get("body_type")))
	growth.skin=layer.skin
	growth.cast_shadow=layer.cast_shadow
	growth.skeleton=NodePath("..")
	if role==GIANT:
		growth.material_override=_giant_material
	else:
		var material:=ShaderMaterial.new()
		material.shader=_shader
		material.set_shader_parameter("warning",ink)
		growth.material_override=material
	skeleton.add_child(growth)
	return growth

var pts:=PackedVector3Array()
var normals:=PackedVector3Array()
var flat:=PackedVector2Array()
var depth:=PackedVector2Array()
var pigment:=PackedColorArray()
var ids:=PackedInt32Array()
var influence:=PackedFloat32Array()
var triangles:=PackedInt32Array()
var skeleton_points:PackedVector3Array
var dz:=0.
var rank:=0
var body_type:=0

func _make(role:int,style:int)->ArrayMesh:
	rank=role
	body_type=style
	skeleton_points=Pose.joints(style)
	dz=[-.083,-.013,-.18][style]
	if role in [HEAVY,COLLECTOR,GIANT]:
		_trunk()
		for side in [1.,-1.]:
			if role!=COLLECTOR or side<0.:_arm(side)
	if role!=GIANT:_ridge()
	var a:=[]
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=pts
	a[Mesh.ARRAY_NORMAL]=normals
	a[Mesh.ARRAY_TEX_UV]=depth
	a[Mesh.ARRAY_TEX_UV2]=flat
	a[Mesh.ARRAY_COLOR]=pigment
	a[Mesh.ARRAY_INDEX]=triangles
	a[Mesh.ARRAY_BONES]=ids
	a[Mesh.ARRAY_WEIGHTS]=influence
	var result:=ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	return result

# Sweep an irregular elliptical section along a curved tendon or muscle.
# The ring normals include the longitudinal taper, so adjoining lobes catch
# light continuously. Only the outer shell carries damage colouring.
func _path(bone:int,curve:Array,radii:Array,tone:float,n:=10,aspect:=1.,glow:=0.,binding:=-1,blend:=0.)->void:
	var index:=pts.size()
	var last:=curve.size()-1
	var tangent:Vector3=curve[0].direction_to(curve[last])
	var ux:Vector3=tangent.cross(Vector3.BACK if absf(tangent.z)<.91 else Vector3.UP).normalized()
	var phase:=float(index%17)*.47
	for j in curve.size():
		var t:=float(j)/last
		var ci:=maxi(0,j-1)
		var ni:=mini(last,j+1)
		var axis:Vector3=curve[ci].direction_to(curve[ni])
		ux=(ux-axis*ux.dot(axis)).normalized()
		var uy:=axis.cross(ux)
		var rr:float=radii[j]
		var slope:=float(radii[ni]-radii[ci])/maxf(.00001,curve[ni].distance_to(curve[ci]))
		var shaded:=.65+.35*smoothstep(.04,.28,t)
		var weight:=blend*(1.-t) if binding>=0 else 0.
		for i in n:
			var angle:=TAU*float(i)/n
			var ca:=cos(angle)
			var sa:=sin(angle)
			var bend:=angle*3.+phase+t*1.2
			var rough:=1.+.052*sin(bend)+.03*cos(angle*5.+phase+t*1.95)
			var out:Vector3=curve[j]+(ux*ca+uy*(sa*aspect))*(rr*rough)
			pts.append(out)
			normals.append((ux*ca+uy*(sa/aspect)-axis*slope).normalized())
			flat.append(Vector2(out.x,out.y))
			depth.append(Vector2(out.z,t))
			pigment.append(Color(tone,shaded*(.91+.08*sin(bend)),glow,1.))
			ids.append(bone)
			ids.append(maxi(0,binding))
			ids.append(0)
			ids.append(0)
			influence.append(1.-weight)
			influence.append(weight)
			influence.append(0.)
			influence.append(0.)
			if j==last:continue
			var a:=index+n*j+i
			var b:=index+n*j+(i+1)%n
			triangles.append(a)
			triangles.append(a+n)
			triangles.append(b)
			triangles.append(b)
			triangles.append(a+n)
			triangles.append(b+n)

func _trunk()->void:
	var simple:=rank==GIANT
	var heavy:=rank==HEAVY
	var width:=.307 if heavy else (.288 if body_type==2 else .228)
	var chest:=Vector3(0,1.415,dz)
	var shoulder:=.244 if heavy else (.236 if body_type==2 else .198)
	var back:=.17 if body_type==2 else .03
	var front:=.228 if body_type==2 else .162
	var tone:=.95 if simple else .055
	# Sternum and the bony ridge up to the base of the neck.
	_path(3,[chest+Vector3(0,-.349,0),chest+Vector3(0,-.25,0),chest+Vector3(0,-.112,0),chest,chest+Vector3(0,.077,-.025),chest+Vector3(0,.145,-.071),chest+Vector3(0,.171,-.064)],[width*.54,width*.76,width*.96,width,width*.93,width*.53,.024],tone,16,.79,0.,1,.83)
	for side in [1.,-1.]:
		var origin:=chest+Vector3(.015*side,-.076,front*.65)
		# Pectoral heads, ribs and the diagonal trapezius.
		_path(3,[origin+Vector3(.006*side,-.059,-.04),origin+Vector3(.068*side,-.016,0),origin+Vector3(.118*side,.038,0),origin+Vector3(.17*side,.082,-.025),origin+Vector3(shoulder*side,.117,-.089)],[.018,width*.29,width*.33,width*.265,.025],tone,12,.84)
		var source:=chest+Vector3(0,.09,-.102-back*.44)
		_path(3,[source+Vector3(0,-.18,0),source+Vector3(.027*side,-.06,0),source+Vector3(.069*side,.044,0),source+Vector3(.15*side,.038,.03),source+Vector3(shoulder*side,-.067,.05)],[.043,.114,.157 if heavy else .107,.128 if heavy else .088,.038],.21 if rank==COLLECTOR and side<0. else .085,12,.91)
		if simple:
			var sling:=chest+Vector3(.143*side,0.,0.)
			_path(3,[sling+Vector3(.016*side,-.142,front*.58),sling+Vector3(0.,.015,front),sling+Vector3(.015*side,.105,.104),sling+Vector3(0,.158,-.012),sling+Vector3(0,.091,-front)],[.053,.046,.044,.036,.05],.96,8,.39)
		else:
			for j in 3:
				var root:=origin+Vector3(.009*side,-.082-j*.047,-.008)
				_path(2,[root,root+Vector3(.053*side,-.011,.038),root+Vector3(.111*side,.017,.011),root+Vector3(.165*side,.043,-.055)],[.008,.041,.04,.015],.06+.037*j,8,1.,0.,3,.5)

func _arm(side:float)->void:
	var simple:=rank==GIANT
	var heavy:=rank==HEAVY
	var deform:=rank==COLLECTOR
	var arm:=6 if side>0. else 9
	var shoulder:=skeleton_points[arm]+Vector3(.043*side,.013,dz)
	var elbow:=skeleton_points[arm+1]+Vector3(.06*side,.005,dz*.78)
	var wrist:=skeleton_points[arm+2]+Vector3(.057*side,0,dz*.71)
	var scale:=.71 if simple else (1.34 if deform else (1.03 if side<0. else .94))
	var width:=.169*scale
	var tone:=.29 if deform else (.053 if side>0. else .089)
	var n:=10 if simple else 16
	var back:=Vector3.FORWARD
	var outer:=Vector3(side,0,0)
	var up:=Vector3.UP
	# Continuous deltoid, biceps, triceps and fascia fitted to the shoulder.
	var top:=shoulder+up*(width*1.25)-outer*(width*.42)
	_path(arm,[top,shoulder+(up*.78-outer*.28)*width,shoulder+up*.1*width,shoulder.lerp(elbow,.32),shoulder.lerp(elbow,.65),elbow,elbow-up*.056],[.026,width*.81,width*1.09,width,width*.85,width*.63,width*.33],tone,n+2,1.04,0.,3,.84)
	for a in [-1.,1.]:
		var offset:Vector3=back*(width*a*.57)+outer*(width*.15)
		_path(arm,[shoulder+offset*.63,shoulder.lerp(elbow,.29)+offset,shoulder.lerp(elbow,.57)+offset,shoulder.lerp(elbow,.79)+offset*.81,elbow],[.036,width*.53,width*.59,width*.47,.049],tone+.035*a,n,.87)
	var arc:=elbow.lerp(wrist,.38)+outer*width*.19
	_path(arm+1,[elbow+up*.084,elbow,arc,elbow.lerp(wrist,.63)+outer*width*.11,wrist+up*.018,wrist-up*.046],[.033,width*.68,width*.9,width*.82,width*.58,width*.48],tone+.1,n+2,1.05,0.,arm,.82)
	# Separate curled fingers taper around a heavy palm. Rooted on Hand,
	# they collapse with it when the forearm is detached.
	var base:=wrist+Vector3(.01*side,-.105,.032)
	_path(arm+2,[wrist+up*.047,wrist,base+up*.043,base-up*.028,base-up*.079],[.036,width*.57,width*.76,width*.72,.027],minf(.394,tone+.135),n,1.17,0.,arm+1,.68)
	for j in 4:
		var digit:=base+Vector3(0,.018,scale*(j-1.5)*.057)
		var bottom:=digit-up*(.121+.018*sin(float(j)))
		var thick:=.036*scale
		_path(arm+2,[digit+outer*width*.21,digit+outer*width*.47-up*.04,bottom+outer*width*.39,bottom-outer*.008+up*.006,bottom-outer*.052+up*.058],[.022,thick*1.31,thick,thick*.88,.016],.325 if deform else .23,8)
		if deform:
			_path(arm+2,[bottom+outer*width*.4,bottom+outer*width*.41-up*.05,bottom-up*.128],[.029,.021,.001],.64,7)
	_path(arm+2,[base+up*.055+Vector3.BACK*width*.67,base+Vector3.BACK*width*.91-outer*.023,base+Vector3.BACK*width*.67-outer*.077-up*.04,base-outer*.082-up*.062],[.021,.049*scale,.038*scale,.016],.275,8)
	if simple:return
	# Braided extensors and raised veins across both sides of the forearm.
	for j in 5:
		var angle:float=-1.55+j*.78
		var axis:=outer*cos(angle)+back*sin(angle)
		var p:=arc+axis*(width*.85)
		var q:=wrist+axis*(width*.46)
		_path(arm+1,[elbow+axis*width*.43,p,p.lerp(q,.4)+axis*.019,q],[.012,.041*scale,.024*scale,.009],.39 if deform else .237,8,.73)
		var high:=shoulder+axis*width*1.01
		var low:=elbow+axis*width*.58
		var off:=axis.cross(up)*.023
		_path(arm,[high-up*.035,high.lerp(low,.25)+axis*.031,high.lerp(low,.43)+axis*.035+off,high.lerp(low,.59)+axis*.036-off,low],[.005,.015,.011,.016,.004],.392,7,.85,.21 if deform else 0.)
	if deform:
		for j in 4:
			var spur:=shoulder+outer*(.048*j)+back*.09
			_path(arm,[spur,spur+back*.111+up*.082,spur+back*.199+up*.143,spur+back*.25+up*(.27-.04*j)+outer*.06],[.067,.049,.034,.001],.64,8)

func _ridge()->void:
	var root:=Vector3(0,1.466,dz-(.226 if body_type==2 else .147))
	if rank==0:
		var neck:=Vector3(0,1.521,dz+.092)
		_path(3,[neck+Vector3(0,-.179,-.058),neck+Vector3(0,-.086,.01),neck,neck+Vector3(0,.089,-.013)],[.018,.097,.085,.038],.27,14,.95,.25)
		for i in 5:
			var at:=neck+Vector3(0,.044-.034*i,.068)
			var curve:=Vector3(0,.022,-.064)
			_path(3,[at+curve+Vector3.LEFT*.096,at+Vector3.LEFT*.056,at+Vector3(0,-.006,.031),at+Vector3.RIGHT*.056,at+curve+Vector3.RIGHT*.096],[.007,.015,.013,.015,.007],.42,8,1.,.9)
	for side in [1.,-1.]:
		if rank==2:
			# Brood sacs taper into vascular tissue.
			for j in 5:
				var at:=root+Vector3(side*(.092+.05*j),.111-.045*j,.015+.045*j)
				_path(3,[at+Vector3(0,-.172,.057),at+Vector3(0,-.052,-.017),at,at+Vector3(0,.071,.009),at+Vector3(0,.091,.036)],[.016,.091,.093,.066,.006],.26,11,.86,.54)
		else:
			var count:int=2 if rank in [0,HEAVY,3] else 4
			for j in count:
				var ratio:=float(j)/float(count-1)
				var at:=root+Vector3(side*(.043+.16*ratio),.086-.081*ratio,-.037)
				var reach:float=.105 if rank in [0,HEAVY] else (.269 if rank==3 else .177)
				if rank==COLLECTOR and side<0.:reach*=1.39
				var axis:=Vector3(.17*side+ratio*.65*side,.96-ratio*.66,-.64-.29*ratio)*reach
				var fold:=Vector3(.035*side,.018,.039)
				_path(3,[at+Vector3(0,-.12,.073),at,at+axis*.62+fold,at+axis*1.15],[.022,.049,.028,.002],.63 if rank!=HEAVY else .12,9,.74,.32)
		for i in 4:
			var at:=root+Vector3(side*.015,.092-i*.055,-.082)
			_path(3,[at+Vector3(0,-.05,.059),at,at+Vector3(0,.037,.02),at+Vector3(0,.041,.062)],[.012,.031,.018,.002],.391,8,.9,.84)

