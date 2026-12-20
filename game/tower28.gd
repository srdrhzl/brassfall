extends RefCounted
## Zirve Kulesi. The entire walkable annulus is continuous across the polar seam.
const Assets := preload("res://game/asset_io.gd")
const Photos := preload("res://game/ground_photos.gd")
const Surfaces := preload("res://game/projectile_surfaces.gd")
const Frost := preload("res://game/frost_wall.gd")
const Flags := preload("res://game/tower_flags28.gd")
const Model := preload("res://game/tower_model28.gd")
const START := Vector3(0,0,14.7)
const SIZE := 27.35
const MAX_ZOOM := 1.54
const OFFSET := Vector3(0,36,43)
const INNER := 10.55
const OUTER := 18.85
# Inner wall footing and first strip of the marble balustrade, in tower_model28.
const PAVING_MIN := 10.24
const PAVING_MAX := 18.92
static var _meshes: Array = []
static var _textures := {}

static func floor_clearance(at: Vector3) -> float:
	var radius := sqrt(at.x * at.x + at.z * at.z)
	return minf(radius - PAVING_MIN, PAVING_MAX - radius)

static func inside(at: Vector3,margin := 0.) -> bool:
	var r2:=at.x*at.x+at.z*at.z
	return r2 >= (INNER+margin-.0001)*(INNER+margin-.0001) and r2 <= (OUTER-margin+.0001)*(OUTER-margin+.0001)

static func step(start: Vector3,to: Vector3) -> Vector3:
	var radial:=Vector3(to.x,0.,to.z)
	var radius:=radial.length()
	if radius < .001:
		radial=start.slide(Vector3.UP).normalized()
		if radial.is_zero_approx(): radial=Vector3.BACK
		radius=1.
	if radius<INNER or radius>OUTER:
		radial *= clampf(radius,INNER,OUTER)/radius
		return Vector3(radial.x,to.y,radial.z)
	return to

static func _nearest(a: Vector3,b: Vector3) -> float:
	var x := b.x-a.x
	var z := b.z-a.z
	var s:=clampf(-(a.x*x+a.z*z)/maxf(x*x+z*z,.00001),0.,1.)
	return (a.x+s*x)*(a.x+s*x)+(a.z+s*z)*(a.z+s*z)

static func clear(a: Vector3,b: Vector3) -> bool:
	return _nearest(a,b)>=99.999

static func waypoint(start: Vector3,goal: Vector3) -> Vector3:
	# Chords grazing the shaft can point into the wall for a long time.
	# Look ahead along the shorter arc until there is room to cut across.
	if start.distance_squared_to(goal)<3.25 or _nearest(start,goal)>=111.30: return goal
	var flat:=Vector3(start.x,0.,start.z)
	var delta:=atan2(start.z*goal.x-start.x*goal.z,start.x*goal.x+start.z*goal.z)
	var r:=clampf(lerpf(flat.length(),goal.slide(Vector3.UP).length(),.26),11.32,18.25)
	if absf(delta)<.14: return goal
	return flat.normalized().rotated(Vector3.UP,clampf(delta,-.375,.375))*r + Vector3.UP*goal.y

static func entry(player: Vector3,rng: RandomNumberGenerator) -> Vector3:
	# The opposite arc is hidden by the keep or the back edge of the view.
	var angle:=rng.randf_range(2.45,2.87)*(1. if rng.randf()<.5 else -1.)
	return player.slide(Vector3.UP).normalized().rotated(Vector3.UP,angle)*rng.randf_range(11.2,16.6)

static func place(camera: Camera3D,at: Vector3,shake: float,close: float) -> void:
	var radial:=at.slide(Vector3.UP).normalized()
	if radial.is_zero_approx():radial=Vector3.BACK
	var side:=Vector3.UP.cross(radial)
	var factor:=clampf((camera.size-10.)/16.,0.,1.)*(1.-close)
	var focus:=at-radial*2.55*factor+Vector3.UP*.52+side*.92*factor
	var eye := radial*OFFSET.z+Vector3.UP*OFFSET.y
	camera.global_position=focus+eye
	camera.look_at(focus,Vector3.UP)
	if shake>0.:
		var t:=Time.get_ticks_msec()*.001
		camera.global_position+=(camera.global_basis.x*sin(t*47.)+camera.global_basis.y*sin(t*39.+1.3))*shake*shake*.36

static func menu_camera(camera: Camera3D,clock: float) -> void:
	var radial:=Vector3.BACK.rotated(Vector3.UP,.12+clock*.032)
	camera.size=38.8
	var focus:=radial*5.8+Vector3.UP*.32+Vector3.UP.cross(radial)*3.7
	camera.global_position=focus+radial*44.+Vector3.UP*34.
	camera.look_at(focus)

static func art(key:String) -> Texture2D:
	if not _textures.has(key):
		_textures[key]=Assets.texture("res://game/art/"+key+"28.png")
	return _textures[key]

static func build(parent:Node3D,quality:int) -> void:
	var root:=Node3D.new()
	root.name="Summit Rotunda"
	root.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(root)
	var live:bool="weather_enabled" in parent
	var weather:bool=not live or parent.weather_enabled
	# Cache the immutable mesh across menu preview, retry and run.
	if _meshes.is_empty():
		_meshes=Model.new().build()
	var stone:=ShaderMaterial.new()
	stone.shader=preload("res://game/tower28.gdshader")
	stone.set_shader_parameter("marble",art("marble"))
	stone.set_shader_parameter("gate",art("gate"))
	stone.set_shader_parameter("grit",Photos.material("rock061")[0])
	stone.set_shader_parameter("drift",Photos.material("snow006")[0])
	stone.set_shader_parameter("normal_tex",Photos.material("rock061")[1])
	stone.set_shader_parameter("high",quality>0)
	for i in _meshes.size():
		var part:=MeshInstance3D.new()
		part.name=["Marble gallery","Crown and portals","Spiral stair","Outer arcades"][i]
		part.mesh=_meshes[i]
		part.material_override=stone
		part.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		if i>1: part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(part)
	Flags.build(root,quality)
	_range(root,weather,quality)
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("a7bfd7")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("adbfdf")
	env.ambient_light_energy=.59
	var sky:=WorldEnvironment.new()
	sky.environment=env
	root.add_child(sky)
	var sun:=DirectionalLight3D.new()
	sun.light_color=Color("fff3db")
	sun.light_energy=1.09
	sun.shadow_enabled=quality>0
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance=84.
	sun.shadow_normal_bias=.69
	sun.shadow_bias=.089
	sun.shadow_blur=1.04
	root.add_child(sun)
	sun.look_at(Vector3(.91,-1.26,-.53),Vector3.UP)
	if weather and quality>0: Frost._snow(root)
	if live:
		var cylinder:=CylinderShape3D.new()
		cylinder.radius=10.
		cylinder.height=34.
		Surfaces.add_collider(root,cylinder,Vector3(0,7,0),Surfaces.STONE)

static func _range(parent:Node3D,weather:bool,quality:int)->void:
	# A distant relief, fixed in world space. Its ridges sweep past under the
	# balcony in the opposite direction when the player circles the tower.
	var tiles:=PlaneMesh.new()
	tiles.size=Vector2(204,204)
	tiles.subdivide_width=156
	tiles.subdivide_depth=156
	var snow:=ShaderMaterial.new()
	snow.shader=preload("res://game/tower_range28.gdshader")
	snow.set_shader_parameter("alps",art("glacier"))
	snow.set_shader_parameter("wind",weather and quality>0)
	tiles.material=snow
	var node:=MeshInstance3D.new()
	node.name="The hanging glacier"
	node.mesh=tiles
	node.position.y=-28.
	node.extra_cull_margin=10.
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)

