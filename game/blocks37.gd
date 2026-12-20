extends RefCounted
## Street-facing sectors. All steel, stonework, glass and lights of each plot
## share a single indexed surface. Collision belongs to the street layout.
const Photos = preload("res://game/ground_photos.gd")
const UI = preload("res://game/ui_theme.gd")
const Facade = preload("res://game/blocks37.gdshader")
const IRON = Color("3c4041")
const VOID = Color("171b1d")
const EDGES = Color("928c7d")
const FRAME = Color("bcb7a7")
const CREAM = Color("dfdac9")
const GLASS = Color("334450")
const PLASTER = [Color("ac9273"), Color("7a8581"), Color("ae7254"), Color("b6afa3"), Color("7f7871"), Color("9f9e8d")]
const SHOPS = ["ECZANE", "BOĞAZİÇİ FIRINI", "KARAKÖY KAHVESİ", "KIRTASİYE", "İSTANBUL BÜFE", "OTO SERVİS", "DÖVİZ", "BEREKET MARKET", "MARMARA BANK", "KASAP", "VAPUR LOKANTASI", "ÇİÇEKÇİ"]
const PAINT = [Color("a93023"),Color("35504b"),Color("59362a"),Color("374659"),Color("913220"),Color("3c474e"),Color("385146"),Color("9e592a"),Color("294464"),Color("8e3534"),Color("366362"),Color("61464d")]
static var _finish: ShaderMaterial
static var _font: Font
static var _cars := {}
var p:=PackedVector3Array()
var n:=PackedVector3Array()
var colors:=PackedColorArray()
var uv:=PackedVector2Array()
var tri:=PackedInt32Array()
var space:=Transform3D.IDENTITY
var rng:=RandomNumberGenerator.new()
var parent:Node3D
var detail:=true

static func _surface()->ShaderMaterial:
	if not _finish:
		_finish=ShaderMaterial.new()
		_finish.shader=Facade
		var concrete:=Photos.material("concrete047a")
		if concrete:
			_finish.set_shader_parameter("aggregate",concrete[0])
			_finish.set_shader_parameter("relief",concrete[1])
	return _finish

func _end()->ArrayMesh:
	var data: Array=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=p
	data[Mesh.ARRAY_NORMAL]=n
	data[Mesh.ARRAY_COLOR]=colors
	data[Mesh.ARRAY_TEX_UV]=uv
	data[Mesh.ARRAY_INDEX]=tri
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	mesh.surface_set_material(0,_surface())
	return mesh

func _q(a:Vector3,b:Vector3,c:Vector3,d:Vector3,tint:Color,k:=0)->void:
	var normal:=space.basis*((c-a).cross(b-a).normalized())
	if normal.is_zero_approx():normal=space.basis*((d-a).cross(b-a).normalized())
	var i:=p.size()
	p.append(space*a)
	p.append(space*b)
	p.append(space*c)
	p.append(space*d)
	for j in 4:
		n.append(normal)
		colors.append(tint)
		uv.append(Vector2(k,0.))
	tri.append(i)
	tri.append(i+1)
	tri.append(i+2)
	tri.append(i)
	tri.append(i+2)
	tri.append(i+3)

func _box(x:float,y:float,z:float,w:float,h:float,d:float,t:Color,k:=0,back:=false)->void:
	var a:=Vector3(x-w*.5,y+h*.5,z+d*.5)
	var b:=a+Vector3.RIGHT*w
	var c:=b+Vector3.DOWN*h
	var e:=a+Vector3.DOWN*h
	var r:=Vector3.FORWARD*d
	_q(a,b,c,e,t,k)
	if d<.001:return
	_q(a+r,b+r,b,a,t,k)
	_q(a+r,a,e,e+r,t,k)
	_q(b,b+r,c+r,c,t,k)
	_q(e,c,c+r,e+r,t.darkened(.17),k)
	if back:_q(b+r,a+r,e+r,c+r,t,k)

func _bar(a:Vector3,b:Vector3,thick:float,t:Color,k:=0)->void:
	var v:=(a-b).normalized()
	var u:=v.cross(Vector3.UP if absf(v.y)<.95 else Vector3.RIGHT).normalized()*thick*.5
	var w:=v.cross(u)
	_q(a-u-w,a+u-w,b+u-w,b-u-w,t,k)
	_q(a+u-w,a+u+w,b+u+w,b+u-w,t,k)
	_q(a+u+w,a-u+w,b-u+w,b+u+w,t,k)
	_q(a-u+w,a-u-w,b-u-w,b-u+w,t,k)

func _text(s:String,at:Vector3,h:float,t:Color,rot:=Basis.IDENTITY)->void:
	if not _font:_font=UI.spaced(780,5)
	var sign:=Label3D.new()
	sign.font=_font
	sign.font_size=64
	sign.pixel_size=h/64.
	sign.outline_size=0
	sign.text=s
	sign.modulate=t
	sign.double_sided=false
	sign.alpha_cut=Label3D.ALPHA_CUT_DISCARD
	sign.transform=space*Transform3D(rot,at)
	parent.add_child(sign)

func _window(x:float,y:float,w:float,h:float,office:bool,shop:=false)->void:
	var frame:=IRON if office or shop else FRAME
	var lit:=rng.randf()<(.13 if not shop else .22)
	var broken:=rng.randf()<(.3 if shop else .18) and not lit
	var col:=Color("d59960") if lit else GLASS.lightened(rng.randf_range(.0,.14))
	if broken:col=VOID
	_box(x,y,.012,w+.24,h+.21,.0,IRON.darkened(.26))
	_box(x,y,.055,w+.13,h+.14,.08,frame)
	_box(x,y,.103,w,h,0,col,2 if lit else (3 if broken else 1))
	_box(x,y,.122,.057,h,.04,frame)
	_box(x,y+h*.245,.123,w,.056,.041,frame)
	_box(x,y-h*.5-.099,.118,w+.34,.09,.29,EDGES)
	if broken:
		for i in 3:
			var u:=x+rng.randf_range(-w*.48,w*.36)
			var top:=y+h*.49
			var a:=Vector3(u,top,.119)
			var b:=Vector3(u+.17,top-rng.randf_range(.21,.66),.119)
			_q(a,a+Vector3.RIGHT*.23,b,b,Color("657678"),1)
		if shop:
			for i in 2:
				var j:=float(i)*2.-1.
				_bar(Vector3(x-w*.5,y+j*.41,.19+i*.095),Vector3(x+w*.55,y-j*.43,.19+i*.095),.125,Color("805b3c"))
	elif not lit and rng.randf()<.37:
		var bh:=h*rng.randf_range(.17,.67)
		_box(x,y+(h-bh)*.5,.11,w,bh,0,EDGES,4)

func _balcony(x:float,y:float,w:float)->void:
	_box(x,y,.57,w,.17,1.2,FRAME)
	_box(x,y+.25,1.11,w,.34,.11,EDGES,0,true)
	for up:float in [.46,.99]:
		_box(x,y+up,1.11,w,.048,.048,IRON,0,true)
		for side:float in [-1.,1.]:
			_box(x+side*(w*.5-.027),y+up,.55,.047,.047,1.12,IRON,0,true)
	for j in 13:
		_box(x+w*(j/12.-.5),y+.69,1.11,.034,.62,.035,IRON)
	if rng.randf()>.65:
		_box(x-.33,y+.65,1.156,.86,.71,.034,Color("80382c"))

func _cooler(x:float,y:float,z:=.26)->void:
	_box(x,y,z,.91,.59,.44,FRAME,0,true)
	_box(x-.118,y,z+.226,.56,.51,.023,VOID)
	for j in 9:
		_box(x-.118,y-.212+j*.053,z+.24,.56,.018,.021,EDGES)
	_box(x+.314,y+.117,z+.226,.12,.052,.018,Color("355672"))
	_bar(Vector3(x+.31,y,z),Vector3(x+.42,y-.5,z),.034,IRON)

func _shop(w:float,id:int)->void:
	var paint:Color=PAINT[id]
	var bays:=3 if w>8. else 1
	var span:=w/bays
	for j in bays:
		var x:float=(j-(bays-1)*.5)*span
		var width:=span-.62
		_window(x,1.56,width,2.53,false,true)
		_box(x-span*.5+.17,1.58,.095,.34,3.16,.32,EDGES)
		if j!=1 and bays>1 and rng.randf()<.68:
			var h:=rng.randf_range(1.1,2.49)
			_box(x,2.89-h*.5,.317,width+.2,h,.04,Color("716e64"),4)
			_box(x,2.89-h,.343,width+.26,.075,.07,IRON)
	_box(0,3.42,.174,w-.13,.89,.51,IRON,0,true)
	_box(0,3.41,.451,w-.2,.77,.051,paint)
	_text(SHOPS[id],Vector3(0,3.416,.487),minf(.65,(w-.45)/(SHOPS[id].length()*.72)),CREAM)
	if id%3!=2:
		var count:=int(w/.38)
		for i in count:
			var x:float=(i/float(count)-.5)*(w-.48)
			var r:=x+(w-.48)/count
			var t:=paint if i%3!=0 else FRAME
			var u:=2.58+.034*sin(i)
			if rng.randf()<.05:u+=.24
			_q(Vector3(x,3.03,.23),Vector3(r,3.03,.23),Vector3(r,u,1.37),Vector3(x,u,1.37),t)
			_box((x+r)*.5,u-.086,1.372,r-x,.18,.018,t)
	for side:float in [-1.,1.]:
		_box(side*(w*.5-.15),2.02,.17,.21,4.05,.39,EDGES)
		_box(side*(w*.5-.15),.38,.21,.31,.72,.48,IRON)
		if id%3!=2:
			_bar(Vector3(side*(w*.5-.29),2.07,.18),Vector3(side*(w*.5-.29),2.61,1.36),.042,IRON)

func _front(origin:Vector3,yaw:float,w:float,floors:int,style:int,shop:int)->void:
	space=Transform3D(Basis(Vector3.UP,yaw),origin)
	var wall:Color=PLASTER[style%6]
	var h:=4.09+floors*3.12
	var office:=style%3==1
	_box(0,h*.5-.025,-.02,w,h+.05,.04,wall)
	_shop(w,shop)
	var count:=4 if w>8. else 1
	var bay:=w/count
	for i in floors:
		var y:=4.09+i*3.12
		_box(0,y,.075,w,.212,.26,FRAME)
		_box(0,y-.164,.072,w,.077,.24,IRON)
		for j in count:
			var x:float=(j-(count-1)*.5)*bay
			var bal:=not office and (j==style%count or count==1)
			var ww:=bay*(.885 if office else .684)
			_window(x,y+(1.45 if bal else 1.65),ww,2.43 if bal or office else 1.68,office)
			if bal:_balcony(x,y+.053,bay-.04)
			elif rng.randf()<.22 and detail:_cooler(x+.325,y+.46)
		if office:
			for j in count+1:
				_box(-w*.5+j*bay,y+1.55,.14,.145,3.14,.28,IRON)
		elif w>6.:
			_box(-w*.5+.149,y+1.55,.116,.11,3.16,.22,IRON)
			for yy:float in [.39,2.89]:
				_box(-w*.5+.149,y+yy,.15,.173,.052,.24,FRAME)
	_box(0,h-.1,.111,w,.32,.36,IRON)
	_box(0,h+.118,.136,w+.058,.173,.422,FRAME)
	_box(0,h+.41,-.048,w,.54,.206,EDGES,0,true)
	_box(0,h+.706,-.048,w+.04,.086,.28,IRON,0,true)

func _plot(sx:int,sz:int,ix:int,iz:int,style:int,floors:int)->void:
	var at:=Vector3(sx*(24.22+ix*12.52),0,sz*(24.22+iz*12.52))
	var h:=4.09+floors*3.12
	var wall:Color=PLASTER[style%6]
	space.origin=at
	_box(0,h*.5-.08,0,12.49,h+.16,12.49,wall.darkened(.17),0,true)
	_box(0,h+.02,0,12.46,.035,12.46,Color("555452"))
	for side:float in [-1.,1.]:
		_box(6.11*side,h+.26,0,.19,.53,12.28,EDGES,0,true)
		_box(0,h+.26,6.11*side,12.28,.53,.19,EDGES,0,true)
	_box(2,h+.84,-1.2,3.75,1.68,3.31,wall,0,true)
	_box(2,h+1.71,-1.2,4.09,.175,3.58,IRON,0,true)
	_box(1.28,h+.725,.48,.93,1.45,.04,IRON)
	_box(-2.8,h+.52,-2.8,2.15,1.03,1.59,EDGES,0,true)
	for j in 10:
		_box(-2.8,h+1.05,-3.47+j*.15,1.89,.025,.065,IRON)
	for j in 3:
		_box(-1.9,h+.42,-.1+j*.35,3.93,.21,.19,IRON,0,true)
		_box(-3.85,h+.42,-1.31+j*.35,.21,.21,2.44,IRON,0,true)
	if sz<0:
		_box(3.27,h+2.91,-1.38,.056,2.45,.056,IRON,0,true)
		for j in 5:
			_box(3.27,h+4.-j*.16,-1.38,.82+j*.18,.028,.028,IRON)
	if iz==0:_front(at-Vector3.BACK*sz*6.25,PI if sz>0 else 0.,12.49,floors,style,style%12)
	if ix==0:_front(at-Vector3.RIGHT*sx*6.25,-sx*PI*.5,12.49,floors,style,(style+4)%12)
	var node:=MeshInstance3D.new()
	node.mesh=_end()
	parent.add_child(node)

static func build(root:Node3D,quality:int)->void:
	for sector in 4:
		var sx:=1 if sector%2 else -1
		var sz:=-1 if sector<2 else 1
		for i in 5:
			var b:=new()
			b.parent=root
			b.detail=quality>0
			b.rng.seed=37013+sector*32+i
			var style:int=[0,2,1,5,3,8,1,9,6,11,5,3,7,0,6,10,4,5,11,9][sector*5+i]
			var floors:int=[3,4,2,5,4,2,4,3,3,4,0,1,0,1,1,0,0,1,0,0][sector*5+i]
			b._plot(sx,sz,maxi(0,i-2),i if i<3 else 0,style,floors)

# Four wheels with dished hubs, sidewalls, tread and pierced hubcaps.
func _wheel(s:float,z:float,burn:bool)->void:
	var at:=Vector3(.82*s,.334,z)
	var tire:=Color("1e1d1b")
	var rim:=Color("614c3c") if burn else Color("9b9a92")
	for j in 16:
		var a:=j*TAU/16.
		var b:=(j+1)*TAU/16.
		var u:=Vector3(0,cos(a),sin(a))
		var v:=Vector3(0,cos(b),sin(b))
		var last:=Vector3(-.12*s,0,0)
		var r:=.327
		for pair:Vector2 in [Vector2(.074,.327),Vector2(.112,.298),Vector2(.122,.223),Vector2(.127,.207),Vector2(.109,.184),Vector2(.095,.092),Vector2(.121,.006)]:
			var front:=Vector3(s*pair.x,0,0)
			var t:=tire if pair.y>.21 else (VOID if is_equal_approx(pair.y,.092) else rim)
			_q(at+last+u*r,at+last+v*r,at+front+v*pair.y,at+front+u*pair.y,t)
			last=front
			r=pair.y
		if j%2==0:_bar(at+Vector3(.111*s,0,0)+u*.065,at+Vector3(.118*s,0,0)+u*.198,.041,rim)

func _vehicle(kind:int)->void:
	var burn:=kind==0
	var wagon:=kind==3
	var paint:Color=[Color("56443a"),Color("c8ccca"),Color("e7a318"),Color("783630")][kind]
	var mode:=5+kind
	var prev:Array[Vector3]=[]
	# z, half-track, height, crown. Form the body around the wheel arches.
	for section:Vector4 in [Vector4(-2.19,.67,.855,.055),Vector4(-2.11,.834,.925,.072),Vector4(-1.91,.884,.95,.084),Vector4(-1.39,.911,.973,.06),Vector4(-.63,.893,.954,.044),Vector4(.71,.897,.914,.054),Vector4(1.32,.921,.855,.075),Vector4(1.92,.847,.788,.088),Vector4(2.123,.73,.71,.061),Vector4(2.188,.48,.668,.025)]:
		var z:=section.x
		var w:=section.y
		var h:=section.z
		if burn and z>.95:h+=.118*sin(z*5.)
		var ring:Array[Vector3]=[]
		for v:Vector2 in [Vector2(-.874,.19),Vector2(-.956,.281),Vector2(-1.,h-.12),Vector2(-.963,h-.035),Vector2(-.833,h),Vector2(0,h+section.w),Vector2(.833,h),Vector2(.963,h-.035),Vector2(1.,h-.12),Vector2(.956,.281),Vector2(.874,.19)]:
			ring.append(Vector3(w*v.x,v.y,z))
		if prev.is_empty() or z>2.15:
			for j in 5:_q(ring[j],ring[j+1],ring[9-j],ring[10-j],paint,mode)
		if prev:
			for j in 10:_q(prev[j],prev[j+1],ring[j+1],ring[j],paint,mode)
		prev=ring
	var back:=-1.86 if wagon else -1.49
	var roof:=-1.59 if wagon else -.97
	var h:=1.526 if wagon else 1.427
	var glass:=Color("121817") if burn else Color("374653")
	var shade:=3 if burn else 9
	# Sloped A and C pillars, bowed roof, a divided windscreen and a rear hatch.
	for s:float in [-1.,1.]:
		var a:=Vector3(.764*s,.905,.946)
		var b:=Vector3(.613*s,h,.244)
		var c:=Vector3(.622*s,h,roof)
		var d:=Vector3(.768*s,.969,back)
		_q(c,b,a,d,glass,shade)
		_bar(c,b,.078,paint,mode)
		_bar(a,b,.073,paint,mode)
		_bar(c,d,.147,paint,mode)
		_bar(Vector3(.613*s,h,-.39),Vector3(.77*s,.929,-.3),.078,IRON)
		_bar(a,d,.044,IRON)
		_q(b,c,Vector3(0,h+.052,roof),Vector3(0,h+.052,.244),paint,mode)
		_q(a,b,Vector3(0,h+.052,.244),Vector3(0,.971,1.04),glass,shade)
		_q(c,d,Vector3(0,1.012,back-.088),Vector3(0,h+.052,roof),glass,shade)
		for loc:float in [.244,roof]:
			_bar(Vector3(0,h+.052,loc),Vector3(.622*s,h,loc),.064,paint,mode)
		_bar(Vector3(.088*s,.99,.996),Vector3(.581*s,.977,.885),.026,VOID)
		_bar(Vector3(.759*s,1.01,.66),Vector3(.974*s,1.04,.65),.045,IRON)
		_box(.969*s,1.052,.631,.166,.103,.151,paint,mode,true)
		for z:float in [-1.317,1.34]:_wheel(s,z,burn)
		_bar(Vector3(.854*s,.919,-.32),Vector3(.875*s,.262,-.32),.022,IRON)
		for z:float in [-.904,-.163]:_box(.896*s,.742,z,.043,.038,.175,IRON,0,true)
		_bar(Vector3(.901*s,.32,-.98),Vector3(.901*s,.315,1.),.037,VOID)
		_bar(Vector3(.394*s,.655,2.208),Vector3(.787*s,.744,2.019),.121,IRON if burn else CREAM)
		_bar(Vector3(.39*s,.789,-2.184),Vector3(.828*s,.838,-2.092),.145,IRON if burn else Color("9e2523"))
		if wagon:_bar(Vector3(s*.54,h+.074,roof),Vector3(s*.54,h+.074,.21),.053,IRON)
	_box(0,.369,2.15,1.27,.154,.124,IRON,0,true)
	_box(0,.611,2.195,.75,.145,.06,VOID)
	for j in 3:_box(0,.55+.051*j,2.229,.756,.012,.013,EDGES)
	_box(0,.32,-2.149,1.386,.157,.16,IRON,0,true)
	for side:float in [-1.,1.]:
		_box(0,.439,side*2.222,.488,.105,.037,EDGES if burn else CREAM,0,true)
		_box(-.194,.439,side*2.222,.048,.104,.041,Color("284770"),0,true)
	if kind==1:
		_box(0,h+.104,-.204,1.17,.055,.198,VOID,0,true)
		for s:float in [-1.,1.]:
			_box(.31*s,h+.17,-.204,.521,.095,.179,Color("cc3a25") if s>0 else Color("2064b7"),10,true)
	if kind==2:
		_box(0,h+.136,-.236,.557,.168,.169,Color("fcb42c"),0,true)
		for j in 5:_box(-.149+j*.072,h+.136,-.147,.04,.071,.009,IRON)

static func car(root:Node3D,at:Vector3,yaw:float,kind:int)->void:
	kind=posmod(kind,4)
	if not _cars.has(kind):
		var body:=new()
		body._vehicle(kind)
		_cars[kind]=body._end()
	var node:=MeshInstance3D.new()
	node.mesh=_cars[kind]
	node.transform=Transform3D(Basis(Vector3.UP,yaw),at)
	root.add_child(node)
	if kind==1 or kind==2:
		var paint:=new()
		paint.parent=node
		if kind==1:
			paint._text("POLİS",Vector3(0,.972,1.48),.285,Color("16477b"),Basis(Vector3.RIGHT,-1.43))
			for s:float in [-1.,1.]:
				paint._text("POLİS",Vector3(.917*s,.59,.226),.167,CREAM,Basis(Vector3.UP,s*PI*.5))
		else:
			paint._text("TAKSİ",Vector3(0,1.562,-.328),.119,VOID,Basis(Vector3.UP,PI))
