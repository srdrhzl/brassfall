extends "res://game/basin34.gd"
## Buzul Geçidi. All ice between the three mountains is playable.
const Assets := preload("res://game/asset_io.gd")
const Photos := preload("res://game/ground_photos.gd")
const Air := preload("res://game/ice_air30.gd")
const Markers := preload("res://game/ice_beacons30.gd")
const SIZE := 22.3
const OFFSET := Vector3(0,40,30)
static var _terrain:Array[ArrayMesh]=[]
static var _ice:Texture2D
static var _fracture:Texture2D
static var _wind:Texture2D
static var _horizon:Texture2D

static func place(camera:Camera3D,at:Vector3,shake:float,close:float)->void:
	var size:=camera.size
	var focus:=at+Vector3(.18,0.,-size*.107)*(1.-close)
	camera.global_position=focus+OFFSET
	camera.look_at(focus)
	if shake>0.:
		var t:=Time.get_ticks_msec()*.001
		camera.global_position+=(camera.global_basis.x*sin(t*47.)+camera.global_basis.y*sin(t*39.+1.3))*shake*shake*.31

static func menu_camera(camera:Camera3D,clock:float)->void:
	camera.size=34.8+1.3*cos(clock*.166)
	var focus:=Vector3(-.9+sin(clock*.142)*4.25,.0,-1.35+sin(clock*.12)*3.6)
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
	prepare()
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
		var contact:=Image.create_from_data(4800,4800,false,Image.FORMAT_R8,FileAccess.get_file_as_bytes("res://game/art/relief31.bin"))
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
	# Place survey lamps on the rocky side of each toe, outside the routes.
	for uv:Vector2 in [Vector2(176,340),Vector2(291,422),Vector2(149,389),Vector2(345,452),Vector2(310,96)]:
		var point:=Vector3((uv.x-285.)/7.5,0.,(uv.y-335.)/6.)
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


## Try a random bearing first. Fan out around the player, then shorten the
## walk for the narrow lanes between the southern peak and the perimeter.
static func open_spot(origin: Vector3, reach: float, angle: float, margin := 0.7, avoid := Vector3.INF, min_distance := 3.5) -> Vector3:
	var here := origin.slide(Vector3.UP)
	var detour := Vector3.INF
	# The last ring reaches past the narrow tips where the ridges join the rim.
	for radius: float in [reach, reach * 0.75, min_distance, maxf(reach, 10.0)]:
		# Check both axes as well, even when the random bearing nearly
		# parallels the mountainside on a tight corner.
		for i in 36:
			var theta := angle + (i * 13 % 32) * TAU / 32.0 if i < 32 else (i - 32) * PI * 0.5
			var goal := here + Vector3(cos(theta), 0.0, sin(theta)) * maxf(radius, min_distance)
			if avoid.is_finite() and goal.distance_squared_to(avoid) <= 16.0:
				continue
			if not inside(goal, margin):
				continue
			if clear(here, goal):
				return goal
			# At a taper, the player may need to follow the edge for a few steps
			# before turning inland. Never send them around an entire mountain.
			if not detour.is_finite() and distance(here, goal) <= reach * 1.75:
				detour = goal
	return detour


# Draw the same three transforms as the travel solver, beneath the threat dots.
# This camera is fixed north-up. UVs cover the same world metres as the radar.
static func terrain_radar(hud:Control,radius:float,reach:float)->ShaderMaterial:
	var sheet:=ColorRect.new()
	sheet.name="Basin relief"
	sheet.mouse_filter=Control.MOUSE_FILTER_IGNORE
	sheet.show_behind_parent=true
	hud.add_child(sheet)
	sheet.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	sheet.offset_right=-28.
	sheet.offset_bottom=-64.
	sheet.offset_left=-28.-2.*radius
	sheet.offset_top=-64.-2.*radius
	var shade:=Shader.new()
	shade.code="""
shader_type canvas_item;
render_mode unshaded;
uniform vec3 axes_x[3];
uniform vec3 axes_z[3];
uniform vec2 low;
uniform vec2 high;
uniform vec2 origin;
uniform float reach;
void fragment(){
	vec2 d=UV*2.-1.;
	vec2 p=origin+d*reach;
	vec2 border=min(p-low,high-p);
	float field=min(border.x,border.y);
	for(int i=0;i<3;i++){
		vec2 q=vec2(dot(axes_x[i],vec3(p,1.)),dot(axes_z[i],vec3(p,1.)));
		float k=max(.001,length(axes_x[i].xy*q.x+axes_z[i].xy*q.y));
		field=min(field,(dot(q,q)-length(q))/k);
	}
	vec3 ink=mix(vec3(.037,.075,.11),vec3(.18,.38,.46),smoothstep(-.35,.35,field));
	ink+=vec3(.49,.51,.53)*(1.-smoothstep(.02,.67,abs(field)));
	COLOR=vec4(ink,(1.-smoothstep(.985,1.,length(d)))*.93);
}
"""
	var mat:=ShaderMaterial.new()
	mat.shader=shade
	var xx:=PackedVector3Array()
	var zz:=PackedVector3Array()
	for t in _in:
		xx.append(Vector3(t.x.x,t.y.x,t.origin.x))
		zz.append(Vector3(t.x.y,t.y.y,t.origin.y))
	mat.set_shader_parameter("axes_x",xx)
	mat.set_shader_parameter("axes_z",zz)
	mat.set_shader_parameter("low",LOW)
	mat.set_shader_parameter("high",HIGH)
	mat.set_shader_parameter("reach",reach)
	sheet.material=mat
	return mat

