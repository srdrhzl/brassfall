extends RefCounted
## Buzul Geçidi. Survey points are (u,v,half-width) in the original 1254px plate.
## The two signed arms meet at zero. There is no entrance on the lower glacier.
const Assets := preload("res://game/asset_io.gd")
const Photos := preload("res://game/ground_photos.gd")
const Air := preload("res://game/ice_air30.gd")
const Markers := preload("res://game/ice_beacons30.gd")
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
static var _terrain:Array[ArrayMesh]=[]
static var _ice:Texture2D
static var _fracture:Texture2D
static var _wind:Texture2D
static var _horizon:Texture2D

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

# Lane widths vary between segments. A sample is only memoized if the
# whole 12.5 cm cell fits inside the narrowest radius, including at a bend.
# Distance to the centreline changes by at most the cell diagonal (0.177 m).
# Uncertain cells, nonzero margins and general movement keep exact projection.
static var _interior:=PackedByteArray()
static var _core:=0.

static func _clear_sample(pt:Vector3)->bool:
	if not pt.is_finite(): return false
	var x:=floori(pt.x*8.)+384
	var z:=floori(pt.z*8.)+704
	if x<0 or x>=1024 or z<0 or z>=1024: return inside(pt)
	var index:=z*1024+x
	if _interior.is_empty():
		_init_arms()
		_interior.resize(1024*1024)
		_core=_r[0]
		for r in _r: _core=minf(_core,r)
		_core-=.18
	if _interior[index]!=0: return true
	var loc:=_locate(pt)
	if loc.w<_core: _interior[index]=1
	return loc.w<=loc.z+.0001

static func clear(a:Vector3,b:Vector3)->bool:
	if not _clear_sample(a) or not _clear_sample(b): return false
	var count:=ceili(a.distance_to(b)/.35)
	for j in range(1,count):
		if not _clear_sample(a.lerp(b,float(j)/count)): return false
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
	var focus:=at+Vector3(.48,0.,-size*.217)*(1.-close)
	camera.global_position=focus+OFFSET
	camera.look_at(focus)
	if shake>0.:
		var t:=Time.get_ticks_msec()*.001
		camera.global_position+=(camera.global_basis.x*sin(t*47.)+camera.global_basis.y*sin(t*39.+1.3))*shake*shake*.31

static func menu_camera(camera:Camera3D,clock:float)->void:
	camera.size=30.8+1.3*cos(clock*.166)
	var focus:=Vector3(-.9+sin(clock*.142)*2.75,.0,-9.05+sin(clock*.12)*1.8)
	camera.global_position=focus+OFFSET
	camera.look_at(focus)

static func _relief()->void:
	# Share immutable geometry across the menu, current run and restarts.
	# Individual 16 m regions allow frustum culling behind the camera.
	var terrain:=FileAccess.open("res://game/art/moraine30.bin",FileAccess.READ)
	for tile in terrain.get_32():
		var nv:=terrain.get_32()
		var ni:=terrain.get_32()
		var a:=[]
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX]=terrain.get_buffer(nv*12).to_vector3_array()
		a[Mesh.ARRAY_NORMAL]=terrain.get_buffer(nv*12).to_vector3_array()
		a[Mesh.ARRAY_TEX_UV]=terrain.get_buffer(nv*8).to_vector2_array()
		a[Mesh.ARRAY_TEX_UV2]=terrain.get_buffer(nv*8).to_vector2_array()
		a[Mesh.ARRAY_INDEX]=terrain.get_buffer(ni*4).to_int32_array()
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		_terrain.append(mesh)
	terrain.close()

static func build(parent:Node3D,quality:int)->ShaderMaterial:
	_init_arms()
	var root:=Node3D.new()
	root.name="Glacial basin"
	root.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(root)
	var weather:bool=not ("weather_enabled" in parent) or parent.weather_enabled
	if _terrain.is_empty(): _relief()
	if _ice==null:
		var field:=Image.create_from_data(1024,1024,false,Image.FORMAT_R8,FileAccess.get_file_as_bytes("res://game/art/fissures30.bin"))
		field.generate_mipmaps()
		_ice=ImageTexture.create_from_image(field)
		var lake:=Image.create_from_data(4096,4096,false,Image.FORMAT_RG8,FileAccess.get_file_as_bytes("res://game/art/lake31.bin"))
		lake.generate_mipmaps()
		_fracture=ImageTexture.create_from_image(lake)
		var wind:=Image.create_from_data(2048,2048,false,Image.FORMAT_RGBA8,FileAccess.get_file_as_bytes("res://game/art/drift31.bin"))
		wind.generate_mipmaps()
		_wind=ImageTexture.create_from_image(wind)
		var contact:=Image.create_from_data(4096,2560,false,Image.FORMAT_R8,FileAccess.get_file_as_bytes("res://game/art/relief31.bin"))
		contact.generate_mipmaps()
		_horizon=ImageTexture.create_from_image(contact)
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://game/icefield30.gdshader")
	var photos:={"slate":"rock061","powder":"snow006","crust":"snow012"}
	for key:String in photos:
		var photo:=Photos.material(photos[key])
		mat.set_shader_parameter(key,photo[0])
		mat.set_shader_parameter(key+"_normal",photo[1])
	mat.set_shader_parameter("cracks",_ice)
	mat.set_shader_parameter("lake",_fracture)
	mat.set_shader_parameter("sastrugi",_wind)
	mat.set_shader_parameter("horizon",_horizon)
	mat.set_shader_parameter("high",quality>0)
	for tile in _terrain:
		var ice:=MeshInstance3D.new()
		ice.name="Old ice, moraine and slate"
		ice.mesh=tile
		ice.material_override=mat
		ice.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(ice)
	var marks:=[]
	var lights:=PackedVector2Array()
	for s:float in [-21.,-12.6,-4.9,7.8,18.]:
		var w:=_locate(_point(s,0.)).z
		var point:=_point(s,-w-.22)
		marks.append(point)
		lights.append(Vector2(point.x,point.z))
	Markers.build(root,quality,marks)
	mat.set_shader_parameter("lights",lights)
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("a7bfd7")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("aac9ed")
	env.ambient_light_energy=.57
	var sky:=WorldEnvironment.new()
	sky.environment=env
	root.add_child(sky)
	var sun:=DirectionalLight3D.new()
	sun.light_color=Color("ffe6c1")
	sun.light_energy=.90
	sun.shadow_enabled=quality>0
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance=76.
	sun.shadow_normal_bias=1.23
	sun.shadow_bias=.23
	sun.shadow_blur=1.03
	root.add_child(sun)
	sun.look_at(Vector3(1.14,-1.18,.51),Vector3.UP)
	if weather: Air.build(root,quality)
	return mat

