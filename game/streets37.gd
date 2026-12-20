extends RefCounted
## Street furniture. The curb and road volumes belong to the arena.
## All coordinates below are absolute metres and decoration has no collision.
const Plants := preload("res://game/plant_kit.gd")
const Models := preload("res://game/model_kit.gd")
# Y offsets in castings are measured from a common 6 cm plinth.
const FOOT := Vector3(0.,.06,0.)
const U := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK
const IRON := Color("32443f")
const BLACK := Color("242b2b")
const EDGE := Color("596560")
const IVORY := Color("e2d9bc")
const RED := Color("ae3124")
const BRASS := Color("b58a46")
const STONE := Color("b4ab97")
const LOOK := {"tint":Color("868349"),"tint_amount":.37,"brightness":.91,"sway":.028}
# World-coordinate patina keeps repeated poles, castings and sandstone distinct.
const FINISH := """
shader_type spatial;
uniform sampler2D patina : repeat_enable, filter_linear_mipmap;
varying vec3 wp;
void vertex(){ wp = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment(){
    vec2 uv = wp.xz + wp.y*vec2(.46,.91);
    float grain = texture(patina,uv*.90).r;
    float cloud = texture(patina,uv*.14).r;
    float edge = smoothstep(.65,.83,grain*.66+cloud*.34);
    vec3 base = pow(COLOR.rgb,vec3(2.2));
    float ao = mix(.48,1.,smoothstep(.05,.50,wp.y));
    ALBEDO = mix(base,vec3(.21,.109,.057),edge*.6)*ao*(.50+.6*grain+.34*cloud);
    ROUGHNESS = .58+.34*grain;
    METALLIC = .15*(1.-edge);
    float pulse = (COLOR.a>.29 && COLOR.a<.40) ? smoothstep(-.17,.19,sin(TIME*4.57)) : 1.;
    EMISSION = base*(1.-COLOR.a)*2.6*pulse;
}
"""
var rng := RandomNumberGenerator.new()
var meshes := {}
var buckets := {}
var host:Node3D
var detail:int

static func build(root:Node3D,quality:int)->void:
	var builder := new()
	builder._make(root,quality)

func _make(root:Node3D,quality:int)->void:
	host=root
	detail=quality
	rng.seed=372904
	var shader:=Shader.new()
	shader.code=FINISH
	var finish:=ShaderMaterial.new()
	finish.shader=shader
	var noise:=FastNoiseLite.new()
	noise.frequency=.19
	noise.fractal_octaves=4
	var grain:=noise.get_seamless_image(192,192)
	grain.generate_mipmaps()
	finish.set_shader_parameter("patina",ImageTexture.create_from_image(grain))
	for kind:String in ["pipe","cap","taper","point","oct"]:
		var m:=CylinderMesh.new()
		m.radial_segments=8 if kind=="oct" else (6 if kind=="pipe" or kind=="point" else 12)
		m.rings=0
		m.height=1.
		m.bottom_radius=1.
		m.top_radius=0. if kind=="point" else (.69 if kind=="taper" else 1.)
		m.material=finish
		meshes[kind]=m
	var ball:=SphereMesh.new()
	ball.radial_segments=10
	ball.rings=5
	ball.material=finish
	meshes["orb"]=ball
	var slab:=_bevel_panel()
	slab.surface_set_material(0,finish)
	meshes["panel"]=slab
	for id:String in ["hydrant","trashbag"]:
		var src:=Models.mesh(id)
		if src!=null:
			var prop:=src.duplicate() as ArrayMesh
			prop.surface_set_material(0,Models.material(id))
			meshes[id]=prop
	for id:String in ["olive_a","olive_b","shrub_2","bush_3"]:
		meshes[id]=Plants.mesh_with_materials(id,LOOK)
	for id:String in ["dry","green"]:
		meshes[id]=Plants.grass_patch(id,0,LOOK)
	for sx:int in [-1,1]:
		for sz:int in [-1,1]:
			_corner(sx,sz)
			_flush()
			for axis:int in 2:
				_avenue(X*sx if axis==0 else Z*sz,Z*sz if axis==0 else X*sx,sz>0 if axis==0 else sx>0)
				_flush()

# Chamfered plate with rolled bevels on both broad faces. Local +Z is front.
func _bevel_panel()->ArrayMesh:
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim:=[Vector3(-.44,-.5,0),Vector3(.44,-.5,0),Vector3(.5,-.44,0),Vector3(.5,.44,0),Vector3(.44,.5,0),Vector3(-.44,.5,0),Vector3(-.5,.44,0),Vector3(-.5,-.44,0)]
	for i:int in 8:
		var a:Vector3=rim[i]
		var b:Vector3=rim[(i+1)%8]
		var n:=(b-a).cross(Z).normalized()
		_face(tool,[a-Z*.36,a+Z*.36,b+Z*.36,b-Z*.36],n)
		for side:int in [-1,1]:
			var fn:=Z*side
			var p:=a*.936+fn*.5
			var q:=b*.936+fn*.5
			var bevel:=[a+fn*.36,p,q,b+fn*.36]
			if side<0:bevel.reverse()
			_face(tool,bevel,(n+fn).normalized())
			for v:Vector3 in ([fn*.5,q,p] if side>0 else [fn*.5,p,q]):
				tool.set_normal(fn)
				tool.add_vertex(v)
	tool.index()
	return tool.commit()

func _face(tool:SurfaceTool,points:Array,n:Vector3)->void:
	for i:int in [0,1,2,0,2,3]:
		tool.set_normal(n)
		tool.add_vertex(points[i])

func _put(id:String,p:Vector3,b:Basis,scale3:Vector3,c:=Color.WHITE)->void:
	if meshes[id]==null:return
	if not buckets.has(id):buckets[id]=[]
	buckets[id].append([Transform3D(b.scaled_local(scale3),p-FOOT),c])

func _flush()->void:
	for id:String in buckets:
		var items:Array=buckets[id]
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.mesh=meshes[id]
		mm.instance_count=items.size()
		for i:int in items.size():
			mm.set_instance_transform(i,items[i][0])
			mm.set_instance_color(i,items[i][1])
		var node:=MultiMeshInstance3D.new()
		node.name="Street_"+id
		node.multimesh=mm
		if id in ["dry","green","bush_3"]:node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(node)
	buckets.clear()

func _rod(a:Vector3,b:Vector3,r:float,c:Color,id:="pipe")->void:
	var y:=(b-a).normalized()
	var x:=(X if absf(y.x)<.8 else Z).cross(y).normalized()
	_put(id,(a+b)*.5,Basis(x,y,x.cross(y)),Vector3(r,a.distance_to(b),r),c)

func _plate(p:Vector3,b:Basis,w:float,h:float,d:float,c:Color)->void:
	_put("panel",p,b,Vector3(w,h,d),c)

func _ring(p:Vector3,y:float,r:float,h:float,c:Color)->void:
	_rod(p+U*y,p+U*(y+h),r,c,"cap")

func _type(p:Vector3,b:Basis,s:String,h:float,c:Color)->void:
	var l:=Label3D.new()
	l.text=s
	l.pixel_size=h/72.
	l.font_size=88
	l.outline_size=1
	l.modulate=c
	l.shaded=true
	l.transform=Transform3D(b,p-FOOT)
	l.double_sided=false
	l.alpha_cut=Label3D.ALPHA_CUT_DISCARD
	l.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(l)

func _plant(id:String,p:Vector3,s:float)->void:
	var stretch:=Vector3(.92,1.07,.92) if id.begins_with("olive") else Vector3.ONE
	_put(id,p+FOOT*.94,Basis(U,rng.randf()*TAU),stretch*s,Color(.97,rng.randf_range(.87,1.),.85))

func _signal(p:Vector3,yaw:float,broken:bool)->void:
	var b:=Basis(U,yaw)*Basis(Z,.14 if broken else 0.)
	var y:=b.y
	_ring(p,.05,.174,.23,BLACK)
	_ring(p,.27,.134,.11,EDGE)
	_rod(p+y*.25,p+y*3.4,.067,IRON,"taper")
	for h:float in [.47,.62,.77]:
		_rod(p+y*h,p+y*(h+.07),.071,BRASS)
	# Pigmented lens bowls, separate bezels, curved rain visors.
	var k:=p+y*2.71+b.z*.17
	_plate(k,b,.48,1.33,.205,BLACK)
	_plate(k+b.z*.106,b,.448,1.285,.027,STONE)
	_plate(k+b.z*.13,b,.409,1.25,.04,BLACK)
	for j:int in 3:
		var pos:=k+y*(.39-.39*j)+b.z*.152
		var col:Color=[Color("832822"),Color("945922"),Color("244f43")][j]
		if not broken and j==0:col=Color(1.,.16,.04,.02)
		if broken and j==1:col=Color(1.,.53,.05,.32)
		_rod(pos,pos+b.z*.048,.166,EDGE,"cap")
		_put("orb",pos+b.z*.054,b,Vector3(.277,.277,.071),col)
		for i:int in 5:
			var rot:=b*Basis(Z,(i-2)*.49)
			_plate(pos+rot.y*.171+rot.z*.11,rot,.093,.018,.21,BLACK)
	for h:float in [1.31,1.57]:
		_rod(p+y*h,p+y*h+b.z*.126,.035,EDGE)
	_plate(p+y*1.44+b.z*.118,b,.259,.38,.134,BRASS)
	_plate(p+y*1.44+b.z*.19,b,.205,.315,.025,BLACK)
	_rod(p+y*1.41+b.z*.20,p+y*1.41+b.z*.22,.069,BRASS,"cap")

func _lamp(p:Vector3,dir:Vector3)->void:
	_ring(p,.04,.224,.14,BLACK)
	_ring(p,.17,.169,.43,IRON)
	_rod(p+U*.59,p+U*.87,.165,EDGE,"taper")
	_rod(p+U*.85,p+U*4.62,.094,IRON,"taper")
	for h:float in [.26,.58,.86,3.97,4.57]:
		_ring(p,h,.18 if h<.7 else .101,.042,BRASS)
	var a:=p+U*4.32
	for j:int in 6:
		var angle:=(j+1)*PI/12.
		var b:=p+U*(4.32+sin(angle)*.68)+dir*(1.-cos(angle))*.96
		_rod(a,b,.044,IRON)
		a=b
	_rod(p+U*4.,a-dir*.25,.024,EDGE)
	_rod(a,a+dir*.46,.048,IRON)
	var end:=a+dir*.46-U*.1
	_ring(end,-.018,.094,.16,BRASS)
	_rod(end-U*.21,end,.367,IRON,"point")
	_ring(end,-.229,.357,.038,EDGE)
	_put("orb",end-U*.19,Basis.IDENTITY,Vector3(.55,.28,.55),Color(.97,.83,.56,.55))

func _street_sign(p:Vector3,yaw:float,bent:bool)->void:
	var b:=Basis(U,yaw)*Basis(Z,-.29 if bent else .05)
	var joint:=p+U*.65
	var centre:=joint+b.y*1.54
	_ring(p,.05,.104,.23,BLACK)
	_rod(p,joint,.047,EDGE)
	_rod(joint,centre+b.y*.24,.045,EDGE)
	for h:float in [.09,.25,.43]:
		_ring(p,h,.052,.083,RED)
	var normal:=b.z
	var c:=centre+normal*.056
	_rod(c,c+normal*.058,.478,IRON,"oct")
	c+=normal*.06
	_rod(c,c+normal*.022,.452,IVORY,"oct")
	c+=normal*.024
	_rod(c,c+normal*.02,.406,RED,"oct")
	_type(c+normal*.026,b,"DUR",.21,IVORY)
	for mark:float in [-.29,.29]:
		_rod(c+b.y*mark+normal*.018,c+b.y*mark+normal*.035,.018,EDGE)

func _pharmacy(p:Vector3)->void:
	# Turkish eczane lightbox with an enamel return, recessed face and stand.
	var b:=Basis(U,.39)
	_ring(p,.056,.29,.12,BLACK)
	_rod(p+U*.16,p+U*.55,.21,IRON,"taper")
	_rod(p+U*.50,p+U*3.05,.086,EDGE)
	for h:float in [.39,.55,1.69,2.08]:
		_ring(p,h,.13,.056,BLACK)
	var c:=p+U*2.82
	_plate(c,b,1.34,1.34,.287,RED)
	for s:int in [-1,1]:
		var face:=b*Basis(U,PI if s<0 else 0.)
		_plate(c+face.z*.142,face,1.218,1.218,.026,IVORY)
		_plate(c+face.z*.164,face,1.158,1.158,.024,Color(.95,.13,.075,.26))
		# Raised sans-serif E.
		var paint:=Color(1.,.957,.82,.05)
		_plate(c+face.z*.19-face.x*.267,face,.16,.884,.045,paint)
		for i:int in 3:
			var w:=.513 if i==1 else .582
			_plate(c+face.z*.19+face.y*(.368-.368*i)+face.x*(w*.5-.232),face,w,.146,.042,paint)
	_plate(p+U*1.92,b,1.33,.319,.19,RED)
	_type(p+U*1.92+b.z*.103,b,"ECZANE",.182,Color(1.,.975,.901))

func _news(p:Vector3,yaw:float)->void:
	var b:=Basis(U,yaw)
	var c:=p+U*.83
	var enamel:=Color("2d6265")
	_plate(p+U*.113,b,.84,.136,.726,BLACK)
	_plate(p+U*.34,b,.464,.46,.345,EDGE)
	_plate(c,b,.929,.816,.614,enamel)
	_plate(c+U*.396,b,.995,.088,.693,IRON)
	_plate(c+b.z*.315,b,.834,.729,.048,BLACK)
	_plate(c+U*.25+b.z*.346,b,.824,.205,.027,RED)
	_type(c+U*.25+b.z*.368,b,"GAZETE",.145,IVORY)
	_plate(c-U*.104+b.z*.34,b,.731,.432,.029,Color("434542"))
	for i:int in 2:
		var corner:=c-U*.104+b.z*.359+b.x*(.18-i*.354)
		var paper:=b*Basis(Z,-.05+.091*i)
		_plate(corner,paper,.311,.394,.009,IVORY)
		_plate(corner+paper.y*.123+paper.z*.006,paper,.263,.06,.005,RED if i==0 else BLACK)
		_plate(corner+paper.x*.057+paper.z*.006,paper,.132,.133,.004,EDGE)
		for row:int in 5:
			_plate(corner+paper.z*.006-paper.x*.079+paper.y*(.037-.034*row),paper,.084,.011,.003,BLACK)
		for row:int in 3:
			_plate(corner+paper.z*.006-paper.y*(.102+.024*row),paper,.255,.012,.003,EDGE)
	_rod(c+b.z*.412+U*.101-b.x*.254,c+b.z*.412+U*.101+b.x*.254,.022,BRASS)
	for side:int in [-1,1]:
		_rod(c+b.z*.402+U*.101+b.x*.242*side,c+b.z*.315+U*.101+b.x*.242*side,.022,BRASS)

func _bin(p:Vector3)->void:
	_ring(p,.053,.28,.113,BLACK)
	_ring(p,.192,.27,.73,IRON)
	for j:int in 14:
		var b:=Basis(U,j*TAU/14.)
		_plate(p+U*.538+b.z*.281,b,.109,.669,.028,EDGE if j%4==0 else IRON)
	for h:float in [.174,.801,.903]:
		_ring(p,h,.314,.043,BRASS if h>.9 else BLACK)
	_ring(p,.947,.275,.013,BLACK)
	for s:int in [-1,1]:
		_rod(p+X*.294*s+U*.79,p+X*.294*s+U*1.11,.022,IRON)
	_put("orb",p+U*1.13,Basis.IDENTITY,Vector3(.752,.144,.752),IRON)
	_ring(p,1.104,.379,.025,BLACK)
	var bag:=Models.size("trashbag")
	var height:=.52/maxf(.2,bag.y)
	_put("trashbag",p+X*.478+Z*.203+FOOT,Basis(U,.65),Vector3.ONE*height)

func _bench(p:Vector3,yaw:float)->void:
	var b:=Basis(U,yaw)
	for i:int in 5:
		var slat:=p+U*.547+b.z*(.224-i*.114)
		_plate(slat,b,1.97,.064,.101,Color("865638").darkened(.04*(i%3)))
	var back:=b*Basis(X,-.17)
	for i:int in 3:
		_plate(p-b.z*.268+U*.64+back.y*(.14*i),back,1.94,.121,.069,Color("916042"))
	for side:int in [-1,1]:
		var a:=p+b.x*(.768*side)
		for s:int in [-1,1]:
			var foot:=a+b.z*(.218*s)
			_rod(foot+U*.083,a+U*.498+b.z*(.14*s),.039,IRON)
			_ring(foot,.055,.074,.042,BLACK)
		_rod(a+U*.491-b.z*.29,a+U*.491+b.z*.269,.043,IRON)
		_rod(a+U*.49-b.z*.306,a+U*.987-b.z*.389,.043,IRON)
		_rod(a+U*.55+b.z*.18,a+U*.708+b.z*.189,.031,IRON)
		_rod(a+U*.709+b.z*.189,a+U*.709-b.z*.305,.03,IRON)

func _planter(p:Vector3,r:float,tree:bool)->void:
	_ring(p,.057,r*.809,.131,EDGE)
	_rod(p+U*.547,p+U*.157,r,STONE,"taper")
	_ring(p,.521,r*1.045,.112,Color("ccbda1"))
	_ring(p,.63,r*.943,.026,Color("3e3022"))
	if tree:
		_plant("olive_a",p+U*.576,.776)
	for i:int in (7 if detail>0 else 4):
		var dir:=X*cos(i*2.4)+Z*sin(i*2.4)
		var pos:=p+dir*r*rng.randf_range(.35,.82)+U*.61
		_plant("bush_3",pos,rng.randf_range(.59,.97)*r)
		if detail>0:_plant("green",pos,.388*r)
		if not tree or i%2==0:
			var centre:=pos+U*rng.randf_range(.29,.41)*r
			for j:int in 3:
				var delta:=Vector3(rng.randf_range(-.101,.101),rng.randf_range(-.06,.06),rng.randf_range(-.101,.101))
				_put("orb",centre+delta,Basis.IDENTITY,Vector3(.082,.064,.082),Color("c04b2e") if i%2 else Color("d2a133"))

func _pier(p:Vector3)->void:
	_ring(p,.045,.285,.159,EDGE)
	_ring(p,.194,.208,1.076,STONE)
	_ring(p,1.221,.261,.128,Color("968b77"))
	_ring(p,1.352,.283,.068,IVORY)
	_ring(p,1.41,.129,.088,IRON)
	_put("orb",p+U*1.58,Basis.IDENTITY,Vector3.ONE*.238,IRON)
	_rod(p+U*1.658,p+U*1.757,.063,BRASS,"point")

func _fence(a:Vector3,b:Vector3,broken:=false)->void:
	var length:=a.distance_to(b)
	var f:=(b-a).normalized()
	var n:=f.cross(U)
	var c:=(b+a)*.5
	_plate(c+U*.175,Basis(f,U,n),length,.226,.232,STONE)
	_plate(c+U*.307,Basis(f,U,n),length,.066,.273,IVORY)
	for h:float in [.437,1.024,1.146]:
		if not broken:_rod(a+U*h,b+U*h,.025,IRON)
		else:
			_rod(a+U*h,c-f*.04+U*(h*.702),.024,IRON)
			_rod(c+f*.05+U*(h*.51),b+U*h,.024,IRON)
	var count:=maxi(2,roundi(length/.179))
	for j:int in count:
		var t:=(j+.5)/count
		var foot:=a.lerp(b,t)+U*.318
		var height:=.951+(.065 if j%2==0 else .0)
		var tip:=foot+U*height
		if broken:
			var amount:=1.-absf(2.*t-1.)
			tip+=(n*.39-U*.604+f*.213)*amount
		var d:=(tip-foot).normalized()
		_rod(foot,tip,.0185,IRON)
		_rod(tip,tip+d*.09,.042,BRASS if j%2==0 else EDGE,"point")
		if detail>0 and not broken and j%2==0 and j+1<count:
			var mid:=foot+U*.422+f*(length/count*.5)
			for s:int in [-1,1]:
				_rod(mid+U*.189,mid+f*.09*s,.014,IRON)
				_rod(mid+f*.09*s,mid-U*.189,.014,IRON)

func _scraps(p:Vector3,n:int)->void:
	# Old leaves, folded pages and detached newsprint under the furniture.
	for i:int in n:
		var pos:=p+Vector3(rng.randf_range(-.616,.616),.068+rng.randf()*.006,rng.randf_range(-.66,.66))
		var b:=Basis(U,TAU*rng.randf())*Basis(X,-PI*.5)
		if i%6==0:
			_plate(pos,b,.174,.251,.005,Color("c3b99e"))
			if detail>0:
				_plate(pos+b.z*.003+b.y*.065,b,.12,.048,.002,Color("56534d"))
				for j:int in 3:
					_plate(pos+b.z*.003-b.y*(.011+.033*j),b,.123,.009,.002,Color("74705e"))
		else:
			_plate(pos,b,.049,rng.randf_range(.071,.17),.008,Color("89643b").darkened(rng.randf()*.412))

func _corner(sx:int,sz:int)->void:
	var a:=X*sx
	var b:=Z*sz
	var fore:=sx==1 and sz==1
	var se:=a+b
	var t:=a*9.28+b*9.28
	if fore:
		# Avoid placing a signal head between the camera and the player.
		_signal(a*12.36+b*9.39,.72,true)
		_plant("bush_3",t,.93)
		_bin(a*9.27+b*10.65)
	else:
		_signal(t,.31 if sx<0 else -.61,sx<0 and sz>0)
	# A chamfered iron garden boundary leaves a small triangular plaza.
	var start:=a*15.77+b*10.96
	var r:=a*12.78+b*10.96
	var s:=a*10.96+b*12.78
	var end:=a*10.96+b*15.77
	_fence(start,r,sx<0 and sz<0)
	_fence(r,s)
	_fence(s,end,sx>0 and sz>0)
	for v:Vector3 in [start,r,s,end]:
		_pier(v)
	if sx>0 and sz<0:
		_pharmacy(a*10.32+b*11.57)
		_bin(a*13.88+b*9.74)
		_bench(a*14.43+b*12.38,.13)
	elif sx<0 and sz>0:
		_street_sign(a*11.43+b*9.67,.27,true)
		_news(a*9.625+b*12.72,.71)
		_bench(a*12.47+b*14.56,1.35)
	elif sx<0 and sz<0:
		_news(a*11.65+b*9.69,.15)
		_bin(a*9.42+b*12.67)
	else:
		_bench(a*14.818+b*9.71,PI+.06)
		_plant("shrub_2",se*13.85,.84)
	var hydrant_scale:=.862/maxf(.2,Models.size("hydrant").y)
	_put("hydrant",a*9.48+b*14.82+FOOT,Basis(U,.3+sx*.3),Vector3.ONE*hydrant_scale)
	if sz<0:
		_lamp(a*15.9+b*9.8,a*.51-b*.56)
		_plant("olive_a",a*13.72+b*14.63,.91 if sx>0 else 1.034)
	elif sx<0:
		_plant("olive_b",a*15.72+b*14.37,.731)
		_lamp(a*9.64+b*16.231,b)
	_planter(se*10.69,.593,false)
	for j:int in (7 if detail>0 else 4):
		var loc:Vector3=r.lerp(s,j/6.)+se*rng.randf_range(.41,.802)
		_plant("bush_3",loc,rng.randf_range(.89,1.55))
	for j:int in 3:
		var loc:=a*(12.45+.89*j)+b*rng.randf_range(11.52,12.15)
		_plant("shrub_2",loc,rng.randf_range(.43,.76))
	for j:int in (22 if detail>0 else 10):
		var loc:=a*rng.randf_range(11.56,16.12)+b*rng.randf_range(11.78,16.48)
		_plant("green" if j%3 else "dry",loc,rng.randf_range(.55,1.27))
	_scraps(a*9.57+b*11.5,17 if detail>0 else 7)
	_scraps(a*12.446+b*9.783,15 if detail>0 else 7)

func _avenue(along:Vector3,into:Vector3,foreground:bool)->void:
	var yaw:=atan2(-into.x,-into.z)
	# Offset alternating park bays so the islands never look mirrored.
	var jitter:=rng.randf_range(-.52,.52)
	for i:int in 3:
		var mark:=along*(20.+12.*i+jitter)
		var c:=mark+into*13.73
		_lamp(mark+along*2.74+into*10.73,-into)
		if i%2==0:
			_bench(mark+into*10.42,yaw)
			_bin(mark-along*1.695+into*10.21)
		else:
			_street_sign(mark+into*10.05,.46,along.z<0)
			_planter(mark-along*1.689+into*10.79,.735,false)
		if foreground:
			_plant("olive_b",c+into*1.037,.644)
		else:
			_plant("olive_a",c,rng.randf_range(.867,1.066))
		for j:int in (6 if detail>0 else 3):
			var loc:=c+along*rng.randf_range(-2.61,2.583)-into*rng.randf_range(.225,1.586)
			_plant("dry" if j%2==1 else "green",loc,rng.randf_range(.85,1.247))
		_plant("shrub_2",c-along*1.612,.822)
		_plant("bush_3",c+along*1.382-into*.41,1.367)
		if detail>0:
			_scraps(mark+along*1.56+into*9.774,10)
			var left:=mark+along*4.27+into*10.24
			var right:=left+along*2.71
			_fence(left,right,i==1 and not foreground)
			_pier(left)
			_pier(right)
			_plant("shrub_2",left+along*.924+into*.914,.895)

