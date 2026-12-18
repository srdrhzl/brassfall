extends RefCounted
## Buzul Geçidi. Survey points are (u,v,half-width) in the original 1254px plate.
## The two signed arms meet at zero. There is no entrance on the lower glacier.
const Assets := preload("res://game/asset_io.gd")
const Photos := preload("res://game/ground_photos.gd")
const Frost := preload("res://game/frost_wall.gd")
const Markers := preload("res://game/glacier_markers29.gd")
const PPU := 14.8
const SIZE := 22.3
const OFFSET := Vector3(0,40,30)
const LIMIT := 20.
const JOINT := 17
const SURVEY := [
	Vector3(515,97,30),Vector3(478,172,33),Vector3(392,258,28),Vector3(332,308,29),
	Vector3(288,373,28),Vector3(230,412,23),Vector3(159,445,22),Vector3(102,488,27),
	Vector3(70,535,23),Vector3(60,589,22),Vector3(67,632,22),Vector3(98,669,21),
	Vector3(150,710,20),Vector3(190,755,19),Vector3(210,815,22),Vector3(247,871,26),
	Vector3(275,894,31),Vector3(310,910,39),Vector3(342,894,33),Vector3(353,853,30),
	Vector3(389,807,33),Vector3(454,774,36),Vector3(511,745,34),Vector3(592,690,34),
	Vector3(663,658,32),Vector3(756,623,32),Vector3(848,607,31),Vector3(918,579,27),
	Vector3(962,539,28),Vector3(956,479,27),Vector3(1009,400,29),Vector3(1112,299,26),
	Vector3(1191,224,26)]
static var _p:=PackedVector3Array()
static var _s:=PackedFloat32Array()
static var _r:=PackedFloat32Array()
static var _dir:=PackedVector3Array()
static var _grid:Dictionary={}
static var _all:=PackedInt32Array()
static var _terrain:ArrayMesh
static var _ice:Texture2D

static func _world(x:float,z:float)->Vector3:
	return Vector3((x-310.)/PPU,0.,(z-910.)/(PPU*.8))

static func _cell(p:Vector3)->Vector2i:
	return Vector2i(floori(p.x*.2),floori(p.z*.2))

static func _init_arms()->void:
	if not _p.is_empty(): return
	var total:=0.
	for i in SURVEY.size():
		var v:Vector3=SURVEY[i]
		var p:=_world(v.x,v.y)
		_p.append(p)
		_r.append(v.z/PPU)
		if i>0:
			var a:=_p[i-1]
			total+=a.distance_to(p)
			_dir.append(a.direction_to(p))
			_all.append(i-1)
			# 5 m cells with a halo wider than both banks and the bullet clearance.
			var low:=_cell(a.min(p))-Vector2i(1,1)
			var high:=_cell(a.max(p))+Vector2i(1,1)
			for x in range(low.x,high.x+1):
				for z in range(low.y,high.y+1):
					var key:=Vector2i(x,z)
					if not _grid.has(key): _grid[key]=[]
					_grid[key].append(i-1)
		_s.append(total)
	var origin:=_s[JOINT]
	for i in _s.size(): _s[i]-=origin

# s, signed lateral offset, local radius, distance (including beyond end caps).
static func _locate(pt:Vector3)->Vector4:
	if _p.is_empty(): _init_arms()
	var hit:=Vector4.ZERO
	var best:=INF
	var flat:=Vector3(pt.x,0.,pt.z)
	for i:int in _grid.get(_cell(pt),_all):
		var axis:=_dir[i]
		var offset:=flat-_p[i]
		var size:=_s[i+1]-_s[i]
		var delta:=clampf(offset.dot(axis),0.,size)
		var d2:=(offset-axis*delta).length_squared()
		if d2<best:
			best=d2
			hit=Vector4(_s[i]+delta,offset.z*axis.x-offset.x*axis.z,lerpf(_r[i],_r[i+1],delta/size),0.)
	hit.w=sqrt(best)
	return hit

static func station(pt:Vector3)->float:
	return _locate(pt).x

static func inside(pt:Vector3,margin:=0.)->bool:
	if not pt.is_finite(): return false
	var loc:=_locate(pt)
	return loc.w<=loc.z-margin+.0001

static func _point(s:float,lateral:float)->Vector3:
	if _p.is_empty(): _init_arms()
	var i:=clampi(_s.bsearch(s)-1,0,_dir.size()-1)
	var t:=_dir[i]
	var dist:=clampf(s-_s[i],0.,_s[i+1]-_s[i])
	return _p[i]+t*dist+Vector3(-t.z,0.,t.x)*lateral

static func sample(s:float,lateral:=0.)->Vector3:
	var p:=_point(s,lateral)
	if lateral==0. or inside(p,.07): return p
	return _clamp(p,false)

static func _clamp(to:Vector3,hero:bool)->Vector3:
	var loc:=_locate(to)
	if hero and absf(loc.x)>LIMIT:
		var s:=clampf(loc.x,-LIMIT,LIMIT)
		return _point(s,clampf(loc.y,-1.18,1.18))+Vector3.UP*to.y
	if loc.w<=loc.z-.035: return to
	var spine:=_point(loc.x,0.)+Vector3.UP*to.y
	var q:=spine+(to-spine).limit_length(loc.z-.06)
	# A taper can change the nearest segment just around a bend.
	if not inside(q): q=spine.lerp(q,.84)
	if not inside(q): return spine
	return q

static func _slide(start:Vector3,to:Vector3,hero:bool)->Vector3:
	# Never project a shove directly onto a different arm across a ridge.
	var d:=to-start
	var n:=maxi(1,ceili(d.length()/.29))
	if n==1: return _clamp(to,hero)
	var last:=start
	for j in n:
		var q:=_clamp(start+d*(float(j+1)/n),hero)
		if q.distance_squared_to(last)>.34*.34 or not inside(last.lerp(q,.5)): break
		last=q
	return last

static func step(start:Vector3,to:Vector3)->Vector3:
	return _slide(start,to,false)

static func hero_step(start:Vector3,to:Vector3)->Vector3:
	return _slide(start,to,true)

static func clear(a:Vector3,b:Vector3)->bool:
	if not inside(a) or not inside(b): return false
	var count:=ceili(a.distance_to(b)/.35)
	for j in range(1,count):
		if not inside(a.lerp(b,float(j)/count)): return false
	return true

static func waypoint(a:Vector3,b:Vector3)->Vector3:
	var here:=_locate(a)
	var goal:=_locate(b)
	var delta:=goal.x-here.x
	if absf(delta)<4.5 and clear(a,b): return b
	var ahead:=minf(3.25,absf(delta))
	var lateral:=clampf(here.y*.68,-.92,.92)
	if absf(delta)<5.: lateral=0.
	var point:=_point(here.x+signf(delta)*ahead,lateral)
	if not inside(a.lerp(point,.5),.035):
		point=_point(here.x+signf(delta)*ahead*.50,0.)
	return point

static func entry(hero:Vector3,rng:RandomNumberGenerator,side:int)->Vector3:
	var distance:=maxf(41.,side*station(hero)+23.)+rng.randf_range(0.,3.6)
	return sample(side*distance,rng.randf_range(-.89,.89))

static func place(camera:Camera3D,at:Vector3,shake:float,close:float)->void:
	var size:=camera.size
	var shift:=clampf(size*.89-19.9-at.x,0.,size*.34)
	var focus:=at+Vector3(shift+.48,0.,-size*.217)*(1.-close)
	camera.global_position=focus+OFFSET
	camera.look_at(focus)
	if shake>0.:
		var t:=Time.get_ticks_msec()*.001
		camera.global_position+=(camera.global_basis.x*sin(t*47.)+camera.global_basis.y*sin(t*39.+1.3))*shake*shake*.31

static func menu_camera(camera:Camera3D,clock:float)->void:
	camera.size=43.8+1.2*cos(clock*.17)
	var focus:=_world(600.+sin(clock*.15)*16.,661.+sin(clock*.12)*26.)
	camera.global_position=focus+OFFSET
	camera.look_at(focus)

static func _relief()->ArrayMesh:
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var tex:=PackedVector2Array()
	var bank:=PackedVector2Array()
	var ids:=PackedInt32Array()
	# Raise only the ridges, along the viewing axis. Changing zoom, following
	# or shaking the camera never changes registration of the ice and path.
	const W:=222
	const H:=202
	for j in H:
		for i in W:
			var flat:=Vector3(i*.48-32.,0.,j*.48-73.)
			var xy:=Vector2(310.+flat.x*PPU,910.+flat.z*PPU*.8)
			var margin:=10.
			if _grid.has(_cell(flat)):
				var l:=_locate(flat)
				margin=l.w-l.z
			var ridge:=smoothstep(.98,6.7,margin)*(2.75+.56*sin(flat.x*1.61+flat.z*.81)+.47*cos(flat.z*1.83))
			vertices.append(flat+Vector3(0.,ridge,ridge*.75))
			tex.append(xy/1254.)
			bank.append(Vector2(margin,0.))
			normals.append(Vector3.UP)
			if i==0 or j==0: continue
			var k:=j*W+i
			ids.append(k-W-1)
			ids.append(k-W)
			ids.append(k)
			ids.append(k-W-1)
			ids.append(k)
			ids.append(k-1)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=tex
	arrays[Mesh.ARRAY_TEX_UV2]=bank
	arrays[Mesh.ARRAY_INDEX]=ids
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

static func build(parent:Node3D,quality:int)->ShaderMaterial:
	_init_arms()
	var root:=Node3D.new()
	root.name="Glacier Pass"
	root.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(root)
	var weather:bool=not ("weather_enabled" in parent) or parent.weather_enabled
	if _terrain==null: _terrain=_relief()
	if _ice==null: _ice=Assets.texture("res://game/art/glacier28.png")
	var snow:=Photos.material("snow006")
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://game/glacier29.gdshader")
	mat.set_shader_parameter("alps",_ice)
	mat.set_shader_parameter("powder",snow[0])
	mat.set_shader_parameter("grain",snow[1])
	mat.set_shader_parameter("mean_snow",snow[2])
	mat.set_shader_parameter("high",quality>0)
	mat.set_shader_parameter("windy",weather)
	var ice:=MeshInstance3D.new()
	ice.name="Twin ice streams"
	ice.mesh=_terrain
	ice.material_override=mat
	ice.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ice.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(ice)
	var marks:=[]
	for s:float in [-20.5,-12.8,-5.6,5.9,13.4,21.]:
		var w:=_locate(_point(s,0.)).z
		marks.append(_point(s,-w-.44))
	Markers.build(root,quality,marks)
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("a7bfd7")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("a6bfde")
	env.ambient_light_energy=.69
	var sky:=WorldEnvironment.new()
	sky.environment=env
	root.add_child(sky)
	var sun:=DirectionalLight3D.new()
	sun.light_color=Color("fff1d8")
	sun.light_energy=1.22
	sun.shadow_enabled=quality>0
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance=79.
	sun.shadow_normal_bias=.48
	sun.shadow_bias=.067
	sun.shadow_blur=1.07
	root.add_child(sun)
	sun.look_at(Vector3(.91,-1.26,-.53),Vector3.UP)
	if weather and quality>0: Frost._snow(root)
	return mat


