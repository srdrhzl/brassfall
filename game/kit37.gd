extends RefCounted
## Rigid outfitting in anatomical space. Profiles use millimetres, Y up, -Z forward.
## A single opaque surface per independently moving bone includes textile, scuffed
## paint, reflective tape and optics. All actors reuse the same prebuilt meshes.
enum Role { FIELD, SCOUT, POLICE, RESCUE, FIRE, SECURITY }
const BLACK := Color("#171a21")
const WEB := Color("#302e28")
const NYLON := Color("#41413b")
const EDGE := Color("#979b96")
const STEEL := Color("#555f68")
const CORD := Color("#292a30")
const MIL := Color("#756b50")
const OD := Color("#54513b")
const SLATE := Color("#424b55")
const NAVY := Color("#2b3643")
const GOLD := Color("#ffc331")
const RED := Color("#b82d22")
const ORANGE := Color("#dc4126")
const TAPE := Color("#e1dfcf")
const BRASS := Color("#ce9a58")
const BLOOD := Color("#50151a")
const GLASS := Color("#183441")
const FABRIC := 0.13
const HARD := 0.38
const METAL := 0.58
const LENS := 0.71
const REFLECT := 0.83
const LIGHT := 1.0
static var finish: ShaderMaterial
static var field_finish: ShaderMaterial
var surface := SurfaceTool.new()

func _init() -> void:
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(0)
	if finish!=null:return
	var shader:=Shader.new()
	shader.code="""
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform bool field_gear=false;
varying vec3 p;
varying vec3 n;
void vertex() {
	p=VERTEX;
	n=NORMAL;
}
float hash21(vec2 a) {
	vec3 v=fract(vec3(a.xyx)*vec3(0.1031,0.11369,0.13787));
	v+=dot(v,v.yzx+19.19);
	return fract((v.x+v.y)*v.z);
}
float grain(vec2 a) {
	vec2 u=floor(a),v=fract(a);
	v=v*v*(3.0-2.0*v);
	return mix(mix(hash21(u),hash21(u+vec2(1.,0.)),v.x),
		mix(hash21(u+vec2(0.,1.)),hash21(u+1.),v.x),v.y);
}
void fragment() {
	vec2 s=vec2(p.x+.57*p.z,p.y-.47*p.z);
	float kind=field_gear ? .44 : COLOR.a;
	float fleck=grain(s*310.0);
	float dirt=grain(s*40.0+vec2(7.5,3.1));
	float stain=grain(s*15.0-vec2(3.9,1.8));
	float fabric=1.-step(.25,kind);
	float paint=1.-step(.65,kind);
	float chipped=smoothstep(.70,.85,dirt*.55+fleck*.45)*paint;
	float scuff=smoothstep(.70,.87,grain(s*vec2(43.,396.))*.6+dirt*.4)*paint;
	float outer=clamp(n.y*.25+.75,.6,1.);
	float dust=(.86+fleck*.25)*(outer*.61+.48);
	vec3 c=COLOR.rgb*dust*(.69+.48*dirt);
	c=mix(c,vec3(.58,.53,.44),chipped*(.3-.2*fabric)+scuff*.26);
	float dry=smoothstep(.67,.82,stain*.63+dirt*.26+fleck*.11);
	float splash=smoothstep(.46,.70,stain)*smoothstep(.77,.86,fleck);
	c=mix(c,vec3(.245,.046,.033),min(1.,dry*.86+splash*.74)*paint);
	if(field_gear){
		// More exposed edges and vertical runoff on the stamped shield and tanks.
		float grooves=grain(s*vec2(193.,24.));
		float scrapes=smoothstep(.59,.79,grooves*.6+dirt*.4);
		c=mix(c,vec3(.51,.46,.39),scrapes*.43);
		float runoff=smoothstep(.57,.78,grooves*.28+stain*.51+dirt*.21);
		c=mix(c,vec3(.25,.057,.05),runoff*.69);
	}
	c*=.96+fabric*.04*sin((s.x+s.y)*2400.);
	ALBEDO=OUTPUT_IS_SRGB ? c : pow(max(c,vec3(0.)),vec3(2.2));
	ROUGHNESS=clamp(.98-kind+.17*(dirt-.5),.15,.96);
	METALLIC=step(.45,kind)*.32+chipped*.2;
	if (kind>.77) EMISSION=COLOR.rgb*(kind>.94?1.24:.16);
	if (kind>.65 && kind<.77) {
		float edge=pow(1.-abs(dot(NORMAL,VIEW)),3.);
		EMISSION=vec3(.12,.24,.35)*(.19+edge);
	}
}
"""
	finish=ShaderMaterial.new()
	finish.shader=shader
	field_finish=ShaderMaterial.new()
	field_finish.shader=shader
	field_finish.set_shader_parameter(&"field_gear",true)

func node(label:String) -> MeshInstance3D:
	surface.generate_normals()
	var obj:=MeshInstance3D.new()
	obj.name=label
	obj.mesh=surface.commit()
	obj.material_override=finish
	return obj

var count:=0
# Sweep a beveled profile through successive cross sections. Optional offsets
# move the centre line, last parameter changes the shape of the helmet rim.
func loft(pos:Vector3,rings:Array,color:Color,kind:=FABRIC,sides:=12,axes:=Basis.IDENTITY,roundness:=1.,rim:=false)->void:
	var first:=count
	surface.set_color(Color(color,kind))
	for row in rings:
		var y:float=row[0]
		var rx:float=row[1]
		var rz:float=row[2]
		var dz:float=row[3] if row.size()>3 else 0.
		var dx:float=row[4] if row.size()>4 else 0.
		for k in sides:
			var a:=TAU*k/sides
			var c:=cos(a)
			var s:=sin(a)
			var x:=rx*signf(c)*pow(absf(c),roundness)
			var z:=rz*signf(s)*pow(absf(s),roundness)
			var bend:=0.
			if rim:bend=(smoothstep(-.98,-.26,s)*-24.+maxf(s,0.)*7.)*clampf(1.-y/68.,0.,1.)
			surface.add_vertex((pos+axes*Vector3(x+dx,y+bend,z+dz))*.001)
			count+=1
	for j in rings.size()-1:
		for k in sides:
			var a:=first+j*sides+k
			var b:=first+j*sides+(k+1)%sides
			for i in [a,b,a+sides,b,b+sides,a+sides]:surface.add_index(i)
	# Close each end with the existing ring.
	var last:=count-sides
	for k in range(1,sides-1):
		for i in [first,first+k+1,first+k,last,last+k,last+k+1]:surface.add_index(i)

func pad(x:float,y:float,z:float,w:float,h:float,d:float,c:Color,kind:=FABRIC,roll:=0.,yaw:=0.,pitch:=0.)->void:
	var a:=w*.5
	var b:=h*.5
	var e:=d*.5
	var m:=minf(minf(a,e)*.33,b*.4)
	loft(Vector3(x,y,z),[[-b,a-m,e-m],[-b+m,a,e],[b-m,a,e],[b,a-m,e-m]],c,kind,8,Basis.from_euler(Vector3(pitch,yaw,roll)),.19)

func rod(start:Vector3,end:Vector3,r:float,c:Color,kind:=HARD,sides:=8)->void:
	var up:=start.direction_to(end)
	var u:=up.cross(Vector3.RIGHT if absf(up.x)<.95 else Vector3.UP).normalized()
	loft(start,[[0,r,r],[start.distance_to(end),r,r]],c,kind,sides,Basis(u,up,u.cross(up)))

func disc(x:float,y:float,z:float,r:float,d:float,c:Color,kind:=HARD)->void:
	rod(Vector3(x,y,z+d*.5),Vector3(x,y,z-d*.5),r,c,kind,12)

func strap(points:Array,width:float,thick:float,c:Color,kind:=FABRIC)->void:
	for j in points.size()-1:
		var a:Vector3=points[j]
		var b:Vector3=points[j+1]
		var d:=a.direction_to(b)
		var side:=d.cross(Vector3.FORWARD if absf(d.z)<.75 else Vector3.UP).normalized()
		var w:=width*.5
		var t:=thick*.5
		loft(a,[[-1,w,t],[a.distance_to(b)+1,w,t]],c,kind,8,Basis(side,d,side.cross(d)),.22)

func helmet(role:int)->MeshInstance3D:
	var rescue:=role==Role.RESCUE
	var recon:=role==Role.SCOUT
	var police:=role==Role.POLICE
	var fire:=role==Role.FIRE
	var shell:=GOLD if rescue else (NAVY if police else (CORD if recon or fire else OD))
	var top:=Vector3.ZERO
	loft(top,[[-3,96,114],[1,99,117],[9,98,117],[35,94,109,1],[60,83,97,3],[77,65,74,4],[90,42,51,5],[96,19,25,6],[98,4,4,6]],shell,HARD,24,Basis.IDENTITY,1.,true)
	loft(top,[[-7,95,113],[-5,101,119],[1,101,119],[4,98,117]],BLACK,HARD,24,Basis.IDENTITY,1.,true)
	if rescue:
		loft(top,[[8,100,119],[16,98,117]],Color("#ffe9a3"),REFLECT,24,Basis.IDENTITY,1.,true)
		# Raised strengthening ribs and rescue lamp.
		for sign:float in [-1.,1.]:
			strap([Vector3(23*sign,13,-110),Vector3(23*sign,61,-93),Vector3(23*sign,91,-42),Vector3(23*sign,98,13),Vector3(23*sign,82,78),Vector3(23*sign,39,107)],13,8,GOLD,HARD)
			for z in [-22.,0.,22.]:pad(sign*84,52,z,5,9,14,WEB,HARD,sign*.49)
		pad(0,25,-117,61,34,18,BLACK,HARD,0,0,-.19)
		disc(0,24,-130,15,11,STEEL,METAL)
		disc(0,24,-136,11,3,TAPE,REFLECT)
		disc(0,24,-138,7,2,Color("#fff6d5"),LIGHT)
		pad(0,18,-113,167,5,36,GOLD,HARD)
	else:
		loft(top,[[20,98,117],[34,95,112]],STEEL if police else WEB,FABRIC,24,Basis.IDENTITY,1.,true)
		pad(0,36,-107,47,56,14,BLACK,HARD,0,0,-.31)
		pad(0,36,-115,31,41,8,STEEL,METAL,0,0,-.31)
		pad(0,36,-119,15,22,6,BLACK,HARD,0,0,-.31)
		pad(0,21,112,94,31,19,BLACK)
		pad(0,21,123,73,10,6,EDGE if police else MIL,REFLECT)
	for sign:float in [-1.,1.]:
		var p:=sign*87.
		# Riser straps follow the mandible. The jaw stays visible on rescue.
		strap([Vector3(p,1,-32),Vector3(p,-51,-22),Vector3(54*sign,-109,-37),Vector3(30*sign,-112,-70)],12,9,BLACK)
		pad(sign*75,-75,-31,18,20,14,STEEL,METAL,sign*-.4)
		if not rescue:
			pad(sign*95,10,-4,16,27,114,BLACK,HARD,0.,0.,-.07)
			for z in [-41.,-21.,0.,21.,41.]:pad(sign*104,11,z,5,8,11,EDGE,METAL)
			pad(sign*92,-38,-7,36,72,59,BLACK,HARD)
			pad(sign*110,-38,-7,11,56,44,STEEL,METAL)
			pad(sign*116,-38,-7,6,37,26,WEB,HARD)
			rod(Vector3(sign*111,-31,-14),Vector3(sign*99,13,-17),4,BLACK)
			pad(sign*78,48,-24,8,23,42,SLATE if police else MIL,FABRIC,.48*sign)
	if police:
		# Segmented, curved ballistic screen with an exposed lower jaw.
		for j in range(-3,4):
			var a:=j*.39
			var x:=sin(a)*107.
			var z:=-cos(a)*119.
			pad(x,-31,z,47,66,8,GLASS,LENS,0.,-a)
			pad(x,-15,z-3,45,7,9,Color("#86b8c4"),REFLECT,0.,-a)
			for y in [-64,0]:pad(x,y,z,47,7,12,STEEL,METAL,0.,-a)
		for sign:float in [-1.,1.]:disc(96*sign,-18,-56,10,9,EDGE,METAL)
	elif recon or fire:
		# Respirator with cheek filter cartridges, central grill and resilient seal.
		loft(Vector3(0,0,-86),[[-123,32,25],[-112,52,39],[-85,66,48,-6],[-59,60,43],[-31,30,32],[-22,16,15]],BLACK,HARD,16)
		disc(0,-89,-142,29,14,STEEL,METAL)
		disc(0,-89,-150,25,6,BLACK)
		for j in range(-2,3):pad(0,-89+j*7,-154,40-absf(j)*5,3,4,STEEL,METAL)
		for sign:float in [-1.,1.]:
			var x:=sign*65
			disc(x,-90,-111,27,42,STEEL,METAL)
			disc(x,-90,-132,28,9,RED if fire else WEB)
			disc(x,-90,-138,22,7,BLACK)
			disc(x,-90,-142,16,3,NYLON)
			disc(x,-90,-144,12,2,BLACK)
			pad(sign*40,-30,-99,95,56,41,BLACK,HARD,0.,-sign*.26)
			pad(sign*41,-27,-117,72,37,9,GLASS,LENS,0.,-sign*.26)
			pad(sign*40,-20,-123,62,6,7,GOLD if fire else Color("#689488"),REFLECT,0.,-sign*.26)
			if recon:
				var lens_x:=sign*37
				rod(Vector3(0.,23.,-128.),Vector3(lens_x,-9,-130.),7,STEEL,METAL)
				disc(lens_x,-10,-149,27,63,STEEL,METAL)
				for z in [-132,-164,-179]:disc(lens_x,-10,z,29,8,BLACK,HARD)
				disc(lens_x,-10,-185,23,7,EDGE,METAL)
				disc(lens_x,-10,-189,20,4,BLACK)
				disc(lens_x,-10,-192,15,3,Color("#1bcf82"),LIGHT)
				disc(lens_x-4,-5,-194,6,2,Color("#bcffca"),LIGHT)
		if recon:
			pad(0,12,-135,26,47,28,BLACK,HARD)
			disc(0,19,-153,11,19,STEEL,METAL)
			disc(0,19,-164,7,4,RED,LIGHT)
	return node("Helmet")

func vest(role:int)->MeshInstance3D:
	var rescue:=role==Role.RESCUE
	var recon:=role==Role.SCOUT
	var police:=role==Role.POLICE
	var security:=role==Role.SECURITY
	var main:=ORANGE if rescue else (NAVY if police or security else (CORD if recon else OD))
	var trim:=TAPE if rescue else (STEEL if police else WEB)
	var accent:=RED if recon else (GOLD if rescue else (Color("#b9d3df") if police else MIL))
	var zero:=Vector3.ZERO
	# Shaped cuirass and bound collar. Cummerbund tightens toward the waist.
	loft(zero,[[-278,124,120],[-269,136,125],[-227,140,128],[-182,136,126],[-138,135,123],[-88,142,123],[-29,144,120],[22,133,112],[62,119,91],[80,99,77],[87,73,62],[80,66,56]],main,FABRIC,24,Basis.IDENTITY,.78)
	loft(zero,[[65,121,91],[79,100,81],[91,73,67],[90,64,57]],main.lightened(.05),FABRIC,24)
	loft(zero,[[-273,135,126],[-264,140,132],[-232,143,132],[-228,140,131]],BLACK,FABRIC,24,Basis.IDENTITY,.74)
	for side:float in [-1.,1.]:
		var x:=side*78
		var strap_col:=ORANGE.darkened(.24) if rescue else (NYLON if police else MIL)
		var path:=[Vector3(x,-116,-117),Vector3(x,-8,-113),Vector3(side*91,47,-85),Vector3(side*95,80,-39),Vector3(side*95,86,20),Vector3(side*90,71,67),Vector3(x,24,103),Vector3(x,-112,116)]
		strap(path,58,17,strap_col)
		var mid:=[]
		for p:Vector3 in path:
			mid.append(p+Vector3(0,10 if p.y>45 else 1,signf(p.z)*10))
		strap(mid,29,6,TAPE if rescue else WEB,REFLECT if rescue else FABRIC)
		if not rescue:
			pad(x,-29,-125,58,35,23,BLACK,HARD)
			pad(x,-29,-136,46,21,9,STEEL,METAL)
			pad(x,-29,-141,32,10,6,BLACK,HARD)
		pad(side*132,-196,-26,39,112,87,main, FABRIC,0.,-.15*side)
		pad(side*150,-167,-26,14,41,85,strap_col)
		for j in 4:
			pad(side*141,-102+j*26,0,10,9,69,trim)
	# Hem, lower tape, belt keepers and heavy duty buckle.
	for sign:float in [-1.,1.]:
		for j in range(2):
			var xx:=sign*(53+j*56)
			pad(xx,-251,-130+j*23,15,54,18,trim,FABRIC,0.,-sign*j*.25)
	pad(0,-251,-134,53,37,16,STEEL,METAL)
	pad(0,-251,-145,32,17,9,BLACK)
	if rescue or security:
		for y in [-217,-90]:
			loft(zero,[[y-13,143,130],[y+13,143,130]],TAPE if rescue else GOLD,REFLECT,24,Basis.IDENTITY,.78)
		pad(0,-100,-127,11,247,9,WEB)
		if rescue:
			# Chest radio with a coiled lead, ID panel and a small rear first-aid pouch.
			pad(67,-50,-132,55,77,27,GOLD,HARD,.1)
			pad(67,-52,-148,44,59,8,BLACK,HARD,.1)
			for j in 5:pad(67,-65+j*6,-153,27,3,3,EDGE,METAL,.1)
			rod(Vector3(77,-16,-129),Vector3(72,57,-113),4,BLACK)
			pad(-61,-47,-131,63,42,10,WEB)
			pad(-61,-47,-138,57,32,5,TAPE,REFLECT)
			pad(-78,-47,-142,16,24,4,RED)
			for j in 3:pad(-52,-55+j*7,-143,23,3,4,SLATE)
			strap([Vector3(98,55,-90),Vector3(56,-68,-149),Vector3(-63,-171,-147),Vector3(-117,-246,-118)],22,9,WEB)
			pad(0,-123,133,188,155,56,Color("#963020"))
			pad(0,-114,164,115,108,12,ORANGE)
			pad(0,-114,172,77,23,4,TAPE,REFLECT)
			pad(0,-114,173,23,77,4,TAPE,REFLECT)
			for j in range(-1,2):
				pad(101*j,-209,127,50,63,40,WEB)
				pad(101*j,-208,149,16,66,9,GOLD,HARD)
		else:
			pad(0,-132,127,210,61,10,BLACK)
			for j in 4:pad(-63+j*42,-132,134,22,31,5,accent,HARD,-.5)
	else:
		pad(0,-119,-122,204,191,25,main)
		for j in 5:
			var y:float=-72-j*29
			pad(0,y,-135,188,14,10,trim)
			for k in 5:pad(-72+36*k,y,-142,7,16,6,BLACK)
		for i in range(-1,2):
			var x:=i*68
			var z:=-149+absf(i)*7
			pad(x,-186,z,63,103,47,RED if recon else trim,FABRIC,i*.03,-i*.12)
			pad(x,-159,z-24,66,41,14,RED.lightened(.05) if recon else main)
			pad(x,-197,z-27,18,61,8,BLACK)
			pad(x,-180,z-34,23,14,7,BRASS if recon else STEEL,METAL)
			disc(x,-207,z-33,5,4,EDGE,METAL)
		pad(0,-44,-135,102,40,9,BLACK)
		pad(0,-44,-141,70,13,5,accent,REFLECT)
		if recon:
			# Three slung red field cases, hand pulls and a pressure harness.
			strap([Vector3(-106,49,-94),Vector3(-61,-45,-159),Vector3(38,-126,-180),Vector3(116,-206,-144)],46,14,MIL)
			for j in 3:
				var x:float=-73+j*53
				var y:float=-22-j*42
				pad(x,y,-166,61,85,43,RED,HARD,-.69)
				for q:float in [-1.,1.]:pad(x+q*16,y+q*20,-189,59,10,7,BLACK,HARD,-.69)
				pad(x,y,-190,21,13,5,BRASS,METAL,-.69)
			pad(0,-111,146,181,229,83,WEB)
			pad(0,-101,186,161,181,25,SLATE)
			for s:float in [-1.,1.]:
				pad(57*s,-98,203,18,207,11,BLACK)
				pad(57*s,-82,211,29,24,8,EDGE,METAL)
				pad(109*s,-112,128,43,162,72,RED)
			rod(Vector3(-91,-65,135),Vector3(-103,191,147),4,BLACK)
			for j in 4:pad(0,-151+28*j,202,78,10,9,NYLON)
		elif police:
			pad(0,-103,136,216,231,52,SLATE,HARD)
			pad(0,-97,160,198,199,16,NAVY)
			pad(0,-48,171,172,56,12,BLACK)
			for sign:float in [-1.,1.]:
				for j in 2:pad(sign*31,-42-j*19,179,70,10,6,TAPE,REFLECT,sign*.38)
				pad(sign*66,-163,172,68,99,33,BLACK)
				pad(sign*66,-148,191,67,27,9,STEEL,HARD)
			pad(0,-158,175,118,15,10,NYLON)
	# Dried spatter on the outer plates is deliberately asymmetrical.
	for i in 12:
		var x:=sin(i*37.71)*31.-77.
		var y:float=7-i*9+sin(i*97.1)*6
		var z:float=-133+maxf(0.,y+46.)*.24
		disc(x,y,z,1.7+2.9*absf(sin(i*657.)),3,BLOOD)
	return node("Vest")

func sleeve(role:int)->MeshInstance3D:
	var rescue:=role==Role.RESCUE
	var color:=Color("#c1aa8e") if rescue else (NAVY if role==Role.POLICE else CORD)
	var origin:=Vector3.ZERO
	loft(origin,[[-155,49,49],[-149,55,57],[-107,61,62],[-49,68,69],[-14,65,67],[12,56,59],[32,43,45],[41,22,21]],color,FABRIC)
	loft(origin,[[-133,59,59],[-108,64,65]],GOLD if rescue else BLACK,FABRIC)
	if rescue:
		loft(origin,[[-126,61,62],[-115,64,66]],TAPE,REFLECT)
	else:
		loft(origin,[[-91,65,69],[-86,69,74],[-31,75,78],[2,71,72],[26,55,58],[42,30,35],[48,8,8]],SLATE,HARD)
		loft(origin,[[-82,71,75],[-74,73,78]],EDGE,METAL)
		for sign:float in [-1.,1.]:
			pad(sign*74,-43,0,9,37,57,BLACK)
			for j in 3:pad(sign*80,-43,-14+j*14,5,18,8,EDGE,REFLECT,.12)
	return node("Sleeve")

func knee(role:int)->MeshInstance3D:
	var origin:=Vector3.ZERO
	if role==Role.RESCUE:
		for y in [-172.,-135.]:
			loft(origin,[[y-11,62,62],[y+11,64,63]],GOLD,HARD)
			loft(origin,[[y-5,63,63],[y+5,65,65]],TAPE,REFLECT)
	else:
		loft(origin,[[-109,54,60],[-94,58,62],[-35,62,63],[-5,60,61]],BLACK)
		loft(origin,[[-89,61,65],[-68,63,67]],STEEL)
		pad(0,-43,-55,96,138,46,BLACK)
		loft(Vector3(0,-42,-63),[[-51,25,8],[-22,45,23],[13,44,26],[38,40,19],[50,28,11]],SLATE,HARD)
		for i in 3:pad(0,-66+i*19,-87,54,6,7,STEEL,HARD)
	return node("Greave")

# The two suspension links span the shield's local space to the shoulder
# buckles. The whole assembly travels with the chest until disarmed.
func harness(_role:int)->MeshInstance3D:
	for x:float in [-284.,-115.]:
		pad(x,111,237,43,92,19,BLACK,METAL)
		pad(x,122,269,35,34,74,STEEL,METAL)
		pad(x,122,365,24,22,166,BLACK,HARD)
		pad(x,122,389,32,29,73,SLATE,METAL)
		pad(x,122,442,48,57,45,BLACK,HARD)
		pad(x,122,398,35,31,11,EDGE,METAL)
		rod(Vector3(x,72,237),Vector3(x,119,308),9,STEEL,METAL)
		rod(Vector3(x-24,122,259),Vector3(x+24,122,259),9,EDGE,METAL)
		rod(Vector3(x-20,122,372),Vector3(x+20,122,372),7,BLACK,HARD)
	return node("Carrier harness")

