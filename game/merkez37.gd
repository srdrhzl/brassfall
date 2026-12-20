extends RefCounted
## Four approaches to the old tram junction. Scenery and collision share the car table.
const Blocks=preload("res://game/blocks37.gd")
const Streets=preload("res://game/streets37.gd")
const Avenue=preload("res://game/avenue37.gd")
const Ground=preload("res://game/ground_photos.gd")
const Fire=preload("res://game/fire_fx.gd")
const OFFSET=Vector3(22,34,44)
const SIZE=20.4
const END=42.
static var smoke_shader:Shader
static var pavement:ShaderMaterial

static func build(parent:Node3D,quality:int)->void:
	var scene:=Node3D.new()
	scene.name="Kent Meydanı"
	parent.add_child(scene)
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("b37569")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("c8d2ed")
	env.ambient_light_energy=.57
	env.fog_enabled=true
	env.fog_light_color=Color("f8a37e")
	env.fog_mode=Environment.FOG_MODE_DEPTH
	env.fog_depth_begin=58.5
	env.fog_depth_end=99.
	env.fog_depth_curve=1.72
	env.fog_light_energy=.74
	var world:=WorldEnvironment.new()
	world.environment=env
	scene.add_child(world)
	var sun:=DirectionalLight3D.new()
	sun.light_color=Color("ffcca1")
	sun.light_energy=2.08
	sun.shadow_enabled=quality>0
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance=108.
	sun.shadow_bias=.028
	sun.shadow_normal_bias=.52
	scene.add_child(sun)
	sun.look_at(Vector3(.72,-.86,.82))
	var ground:=MeshInstance3D.new()
	ground.name="Kavşak"
	var plane:=PlaneMesh.new()
	plane.size=Vector2(174.,174.)
	if pavement==null:
		pavement=ShaderMaterial.new()
		pavement.shader=preload("res://game/boulevard37.gdshader")
		for sam in [["asphalt031","asphalt"],["concrete047a","paving"],["grass004","lawn"],["dry_ground_rocks","dirt"]]:
			var photo:=Ground.material(sam[0])
			if photo.is_empty():continue
			pavement.set_shader_parameter(sam[1],photo[0])
			if sam[1] in ["asphalt","paving"]:
				pavement.set_shader_parameter(sam[1]+"_n",photo[1])
	plane.material=pavement
	ground.mesh=plane
	ground.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.add_child(ground)
	Blocks.build(scene,quality)
	Streets.build(scene,quality)
	var fx:=Fire.new()
	var sheets:=[fx._sheet("res://game/vfx/flame.webp",Vector2(16,4),64).texture,fx._sheet("res://game/vfx/smoke.webp",Vector2(8,8),64).texture]
	fx.free()
	for car in Avenue.CARS:
		var at:Vector3=car[0]
		var yaw:float=car[1]
		Blocks.car(scene,at,yaw,car[2])
		if car[2]==0:
			var point:=at+Vector3(.0,.84,1.35).rotated(Vector3.UP,yaw)
			_burn(scene,point,sheets,quality)
	# Road closure across the four ends of the playable zone.
	for j in 4:
		var y:=j*PI*.5
		var side:=Vector3.RIGHT.rotated(Vector3.UP,y)
		var line:=Vector3(0,0,END+1.12).rotated(Vector3.UP,y)
		for k in 4:
			Blocks.car(scene,line+side*(-6.6+k*4.45)+Vector3(0,0,.24*sin(k*4.24)).rotated(Vector3.UP,y),y+PI*.5+.21*sin(k*3.8),1 if k%2 else 3)
		Blocks.car(scene,line+Vector3(1.3,0,5.1).rotated(Vector3.UP,y),y+.45,2)

static func _burn(parent:Node3D,point:Vector3,sheets:Array,quality:int)->void:
	if smoke_shader==null:
		smoke_shader=Shader.new()
		smoke_shader.code="""
shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
uniform sampler2D film:source_color,filter_linear_mipmap;
uniform float seed;
uniform bool soot;
uniform vec2 span;
void vertex(){
	vec3 at=MODEL_MATRIX[3].xyz;
	float phase=TIME*1.97+seed;
	float h=1.-UV.y;
	float rise=span.y*(.88+.09*sin(phase*2.05)+.065*cos(phase*3.59));
	float bend=sin(phase+UV.y*2.)*.1+sin(phase*1.67)*.12+(soot?.32:.075);
	at+=INV_VIEW_MATRIX[0].xyz*((UV.x-.5)*span.x+bend*rise*h*h);
	at.y+=rise*h;
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(at,1.);
}
vec4 cell(float n,vec2 grid,vec2 st){
	float r=mod(n,64.);
	vec2 off=vec2(mod(r,grid.x),floor(r/grid.x));
	return texture(film,(off+st*.976+.012)/grid,-.42);
}
void fragment(){
	vec2 grid=soot?vec2(8.,8.):vec2(16.,4.);
	float sec=TIME*(soot?12.:24.)+seed;
	vec4 v=mix(cell(floor(sec),grid,UV),cell(floor(sec)+1.,grid,UV),fract(sec));
	float veil=smoothstep(.0,.17,UV.y)*(1.-smoothstep(.83,.99,UV.y))*smoothstep(.0,.1,min(UV.x,1.-UV.x));
	ALBEDO=soot?vec3(.072,.067,.079)+v.rgb*.28:v.rgb*vec3(1.87,1.21,.86);
	ALPHA=clamp(v.a*veil*(soot?.69:1.32),0.,1.);
}"""
	var card:=QuadMesh.new()
	for i in (5 if quality>0 else 3):
		var soot:=i==0 or i==4
		var mat:=ShaderMaterial.new()
		mat.shader=smoke_shader
		mat.set_shader_parameter("film",sheets[1 if soot else 0])
		mat.set_shader_parameter("seed",absf(point.x+point.z)+i*13.23)
		mat.set_shader_parameter("soot",soot)
		mat.set_shader_parameter("span",Vector2(3.8,6.8) if soot else Vector2(1.47+i*.3,2.12+i*.6))
		mat.render_priority=-6 if soot else -4
		var plume:=MeshInstance3D.new()
		plume.mesh=card
		plume.material_override=mat
		plume.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plume.custom_aabb=AABB(Vector3(-5,-1,-5),Vector3(10,10,10))
		plume.position=point+Vector3(.45*sin(i*2.7),.9 if soot else -.32,.32*cos(i*1.5))
		parent.add_child(plume)
	var light:=OmniLight3D.new()
	light.position=point+Vector3.UP*.8
	light.omni_range=5.2
	light.light_color=Color("ff681f")
	light.light_energy=4.15 if quality>0 else 2.7
	light.omni_attenuation=1.15
	parent.add_child(light)
static func menu_camera(cam:Camera3D,clock:float)->void:
	var focus:=Vector3(sin(clock*.073)*3.,.36,-3.15)
	cam.size=26.9
	cam.global_position=focus+OFFSET.rotated(Vector3.UP,.13*sin(clock*.097))
	cam.look_at(focus)

