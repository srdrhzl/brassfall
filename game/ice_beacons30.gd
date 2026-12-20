extends RefCounted
## Rugged survey lamps. All posts share one opaque surface, all lens flares
## share a second depth-tested surface. No light or per-frame script per post.
const IRON := Color(.135,.149,.159)
const BRASS := Color(.51,.286,.105)
const EDGE := Color(.68,.421,.16)
const ASH := Color(.332,.19,.104)
const FROST := Color(.80,.86,.91)
const COAL := Color(.062,.071,.083)
const LENS_HEIGHT := 1.57

const HOUSING := """
shader_type spatial;
render_mode cull_disabled;
varying float illumination;
varying float shimmer;

void vertex(){
	float phase = UV2.x;
	shimmer = 1. + .042*sin(TIME*9.2+phase)+.028*sin(TIME*16.6+phase*2.3);
	illumination = .96 + .075*sin(dot(VERTEX,vec3(27.,16.,-43.)));
	if(UV.x>=0.){
		// Motion propagates down the cloth while the knot remains fixed.
		float u=UV.x, v=UV.y-.5;
		float bend = 3.72*TIME+phase-7.2*u+.43*sin(1.6*TIME+phase);
		float gust = sin(bend+1.55*v);
		float fold = sin(bend*1.91-2.56*v);
		float twist = cos(bend+.75);
		VERTEX.x -= .022*u*(1.+gust);
		VERTEX.y += u*(.071*gust+.022*fold-.062-.053*u);
		VERTEX.z += u*(.124*gust+.036*fold+v*.108*twist);
		NORMAL = normalize(vec3(.88*u*cos(bend),.41+.36*twist,1.));
		illumination = .94+.15*gust+.071*fold;
	}
}

void fragment(){
	vec3 base = COLOR.rgb * illumination;
	NORMAL = normalize(NORMAL*(FRONT_FACING ? 1. : -1.));
	ROUGHNESS = .9;
	if(UV.x>=0.){
		float hem = min(UV.y,1.-UV.y);
		base *= .59+.41*smoothstep(0.,.21,hem);
		base = mix(base,vec3(.70,.39,.17),.63*(1.-smoothstep(.019,.041,abs(UV.x-.138))));
		EMISSION = base*.21;
	} else if(UV.x < -1.5){
		// With the lantern seen from above, the broadest part of the glass
		// is low in the cage, clear of the overhanging brass cap.
		float core = 1.-smoothstep(.04,.53,abs(UV.y-.36));
		base *= .18;
		EMISSION = mix(vec3(1.,.21,.023),vec3(2.19,1.32,.38),core)*shimmer;
		ROUGHNESS = .16;
	} else {
		METALLIC = UV.y;
		ROUGHNESS = .91-.59*UV.y;
		EMISSION = vec3(.193,.064,.012)*shimmer*UV2.y;
	}
	ALBEDO = base;
}
"""

const GLOW := """
shader_type spatial;
render_mode unshaded, blend_add, fog_disabled, shadows_disabled, depth_draw_never, cull_disabled;
void fragment() {
	vec2 d = UV*2.-1.;
	float radius2=dot(d,d);
	float flare=.34*exp(-radius2*5.5)+.68*exp(-radius2*22.);
	float shimmer=1.+.042*sin(TIME*9.2+UV2.x)+.028*sin(TIME*16.6+UV2.x*2.3);
	ALBEDO=vec3(1.,.428,.089);
	ALPHA=flare*shimmer*(1.-smoothstep(.7,1.,radius2));
}
"""

static func _batch(code:String) -> SurfaceTool:
	var mat:=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.shader.code=code
	var batch:=SurfaceTool.new()
	batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	batch.set_material(mat)
	return batch

static func _install(root:Node3D, batch:SurfaceTool, label:String, shadows:bool) -> void:
	var part:=MeshInstance3D.new()
	part.name=label
	part.mesh=batch.commit()
	part.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	part.extra_cull_margin=.27
	if not shadows:
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(part)

static func build(root:Node3D, quality:int, spots:Array) -> void:
	if spots.is_empty(): return
	var solid:=_batch(HOUSING)
	var halo:=_batch(GLOW)
	var rng:=RandomNumberGenerator.new()
	rng.seed=305971
	for at:Vector3 in spots:
		var phase:=rng.randf_range(0.,TAU)
		var angle:=rng.randf_range(-.38,.38)
		solid.set_uv2(Vector2(phase,0.))
		_base(solid,at,rng,angle,quality)
		_lantern(solid,at,phase,quality)
		_ribbon(solid,at+Vector3(.075,1.24,0.),phase,rng.randf_range(.73,.89),.152,quality)
		_ribbon(solid,at+Vector3(.077,1.175,.057),phase+.67,rng.randf_range(.39,.57),.086,quality)
		_flare(halo,at+Vector3.UP*LENS_HEIGHT,phase)
	_install(root,solid,"Expedition oil lamps",quality>0)
	_install(root,halo,"Amber lens scatter",false)

static func _face(s:SurfaceTool,a:Vector3,b:Vector3,c:Vector3)->void:
	s.set_normal((c-a).cross(b-a).normalized())
	s.add_vertex(a)
	s.add_vertex(b)
	s.add_vertex(c)

static func _rod(s:SurfaceTool,a:Vector3,b:Vector3,r0:float,r1:float,
		tone:Color,metal:float,n:int,cap:=false)->void:
	var axis:=a.direction_to(b)
	var radial:=(Vector3.RIGHT if absf(axis.x)<.92 else Vector3.BACK).slide(axis).normalized()
	var tangent:=radial.cross(axis)
	s.set_color(tone)
	s.set_uv(Vector2(-1.,metal))
	var prev:=radial
	for j in n:
		var angle:=TAU*(j+1)/n
		var ray:=radial*cos(angle)+tangent*sin(angle)
		var aa:=a+prev*r0
		var ab:=a+ray*r0
		var ba:=b+prev*r1
		var bb:=b+ray*r1
		_face(s,aa,ab,ba)
		_face(s,ba,ab,bb)
		if cap:
			_face(s,b,ba,bb)
			_face(s,a,ab,aa)
		prev=ray

static func _base(s:SurfaceTool,at:Vector3,rng:RandomNumberGenerator,angle:float,quality:int)->void:
	var segments:=7 if quality>0 else 5
	var legs:=PackedVector3Array()
	for i in 3:
		var turn:=angle+TAU*i/3.+PI*.5
		var axis:=Vector3(cos(turn),0.,sin(turn))
		var foot:=at+axis*.395-Vector3.UP*.16
		var head:=at+axis*.049+Vector3.UP*1.26
		var coat:=ASH.darkened(rng.randf_range(.0,.29))
		_rod(s,foot,head,.060,.047,coat,.035,segments)
		_rod(s,foot,foot.lerp(head,.31),.073,.067,IRON,.69,segments,true)
		_rod(s,foot.lerp(head,.272),foot.lerp(head,.302),.072,.072,BRASS,.64,segments)
		_rod(s,foot.lerp(head,.56),foot.lerp(head,.618),.061,.061,IRON,.5,segments)
		legs.append(foot.lerp(head,.59))
		_rock(s,foot+Vector3.UP*.16+axis*.026,rng,rng.randf_range(.135,.216))
		_rock(s,at+axis.rotated(Vector3.UP,.74)*.27,rng,rng.randf_range(.09,.17))
	for i in 3:
		_rod(s,legs[i],legs[(i+1)%3],.015,.015,IRON,.43,4)
	_rod(s,at+Vector3.UP*.82,at+Vector3.UP*1.41,.055,.068,IRON,.68,segments)
	_rod(s,at+Vector3.UP*1.07,at+Vector3.UP*1.28,.142,.106,IRON,.52,segments,true)
	for height:float in [1.08,1.12,1.238]:
		var span:=.147-(height-1.08)*.17
		var color:=BRASS if height<1.2 else Color(.41,.031,.017)
		_rod(s,at+Vector3.UP*height,at+Vector3.UP*(height+.032),span,span-.006,color,.33,segments,true)

static func _lantern(s:SurfaceTool,at:Vector3,phase:float,quality:int)->void:
	var n:=12 if quality>0 else 8
	var up:=Vector3.UP
	s.set_uv2(Vector2(phase,.35))
	_rod(s,at+up*1.31,at+up*1.365,.071,.146,BRASS,.72,n)
	_rod(s,at+up*1.365,at+up*1.421,.146,.135,IRON,.61,n)
	_rod(s,at+up*1.421,at+up*1.453,.162,.144,EDGE,.67,n,true)
	s.set_uv2(Vector2(phase,1.))
	var center:=at+up*LENS_HEIGHT
	# Bulged glass chimney with a wider oil reservoir at the base.
	var rings:=[Vector2(.093,-.123),Vector2(.12,-.065),Vector2(.116,.009),Vector2(.068,.115)]
	s.set_color(Color(.86,.34,.03))
	for i in n:
		var a:=TAU*i/n
		var b:=TAU*(i+1)/n
		var u:=Vector3(cos(a),0.,sin(a))
		var v:=Vector3(cos(b),0.,sin(b))
		s.set_normal((u+v).normalized())
		for j in range(rings.size()-1):
			for k:int in [0,1,2,2,1,3]:
				var p:Vector2=rings[j+(k>>1)]
				s.set_uv(Vector2(-2.,(p.y+.123)/.238))
				s.add_vertex(center+up*p.y+(v if k%2==1 else u)*p.x)
	for side:float in [-1.,1.]:
		var rail:=Vector3.RIGHT*side
		var elbow:=center+rail*.148+up*.057
		_rod(s,center+rail*.137-up*.136,elbow,.016,.015,IRON,.48,5)
		_rod(s,elbow,center+rail*.09+up*.133,.015,.014,BRASS,.68,5)
	_rod(s,at+up*1.669,at+up*1.697,.079,.15,EDGE,.67,n,true)
	s.set_uv2(Vector2(phase,.06))
	_rod(s,at+up*1.697,at+up*1.762,.152,.072,COAL,.64,n)
	_rod(s,at+up*1.759,at+up*1.822,.072,.061,BRASS,.72,n)
	_rod(s,at+up*1.819,at+up*1.844,.085,.051,IRON,.51,n,true)
	_rod(s,at+up*1.84,at+up*1.86,.072,.027,FROST,.02,n,true)
	if quality>0:
		var prev:=at+Vector3(.135,1.709,0.)
		for i in 8:
			var theta:=PI*(i+1)/8.
			var pos:=at+Vector3(.135*cos(theta),1.709+.229*sin(theta),0.)
			_rod(s,prev,pos,.009,.009,IRON,.63,4)
			prev=pos

static func _ribbon(s:SurfaceTool,base:Vector3,phase:float,span:float,width:float,quality:int)->void:
	var count:=13 if quality>0 else 7
	s.set_color(Color(.56,.024,.013))
	s.set_normal(Vector3.BACK)
	s.set_uv2(Vector2(phase,0.))
	for i in count:
		for j in 2:
			for k:int in [0,1,2,2,1,3]:
				var u:=float(i+k%2)/count
				var v:=(j+(k>>1))*.5
				var loose:=smoothstep(.74,1.,u)*(1.-absf(v*2.-1.))
				var hem:=(.5-v)*width*(1.-.39*u)
				s.set_uv(Vector2(u,v))
				s.add_vertex(base+Vector3(span*u-loose*.069,hem-.053*u,-.052*u-hem*.56))

static func _rock(s:SurfaceTool,at:Vector3,rng:RandomNumberGenerator,r:float)->void:
	var n:=rng.randi_range(5,7)
	var h:=r*rng.randf_range(.54,1.03)
	var crest:=at+Vector3(-r*.1,h,r*.15)
	var bases:=PackedVector3Array()
	var rims:=PackedVector3Array()
	var caps:=PackedVector3Array()
	for i in n:
		var angle:=TAU*(i+rng.randf_range(-.22,.22))/n
		var ray:=Vector3(cos(angle)*r,0.,sin(angle)*r*.76)
		bases.append(at+ray-Vector3.UP*.08)
		var ledge:=at+ray*rng.randf_range(.64,1.05)+Vector3.UP*h*rng.randf_range(.4,.75)
		rims.append(ledge)
		caps.append(ledge.lerp(crest,rng.randf_range(.12,.48))+Vector3.UP*.026)
	s.set_uv(Vector2(-1.,.035))
	for i in n:
		var j:=(i+1)%n
		s.set_color(Color(.15,.172,.21).darkened(rng.randf_range(.06,.38)))
		_face(s,bases[i],bases[j],rims[i])
		_face(s,rims[i],bases[j],rims[j])
		_face(s,rims[i],rims[j],caps[i])
		s.set_color(FROST)
		_face(s,caps[i],rims[j],caps[j])
		_face(s,crest,caps[i],caps[j])

static func _flare(s:SurfaceTool,center:Vector3,phase:float)->void:
	# A tiny camera-facing depth-tested quad, just beyond the front of the cage.
	var normal:=Vector3(0.,.8,.6)
	var rise:=Vector3(0.,.6,-.8)
	s.set_normal(normal)
	s.set_uv2(Vector2(phase,0.))
	for k:int in [0,1,2,2,1,3]:
		var v:=Vector2(k%2,k>>1)
		s.set_uv(v)
		s.add_vertex(center+normal*.137+Vector3.RIGHT*(v.x-.5)*1.21+rise*(v.y-.5)*1.21)
