extends RefCounted
## Two orthographic courtyards. X is east, +Z is the approach to the citadel.
## All offsets use metres, including the visible terrain and the melee limits.
const Maps := preload("res://game/world_maps.gd")
const Frost := preload("res://game/frost_wall.gd")
const OFFSET := Vector3(0,32,40)
const HEIGHT := 23.6
const WIDTH := HEIGHT*16./9.
const DEPTH := HEIGHT*1.60078106
const SIZE := 23.24
const MAX_ZOOM := 1.009
# A binary-exact limit keeps Vector3 (float32) and the scalar pickup test in sync.
const EDGE := 16.625
var center := Vector3.ZERO
var winter := false
var surface: ShaderMaterial
var tracks := preload("res://game/terrain26_tracks.gd").new()
var _lamps: Array[OmniLight3D] = []
var _clock := 0.
var _weather := false
var _camera: Camera3D

func build(run: Node3D) -> void:
	winter = run.map_id == "citadel"
	center.z = DEPTH * (.14 if winter else .11)
	_weather = run.weather_enabled and run.cinema.quality > 0
	_camera = run.camera
	_camera.position = OFFSET
	_camera.look_at(Vector3.ZERO)
	_camera.size = view_height(1.)
	var terrain := Node3D.new()
	terrain.name = "CrownCourt" if winter else "SunCauseway"
	terrain.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	run.add_child(terrain)
	# Stable local coordinates for the print texture even when the camera zooms.
	tracks.W = 1152
	tracks.H = 704
	tracks.PPU = 26.
	surface = ShaderMaterial.new()
	surface.shader = preload("res://game/court27.gdshader")
	surface.set_shader_parameter("stone", Maps.plate(run.map_id))
	surface.set_shader_parameter("winter",winter)
	surface.set_shader_parameter("moving",run.cinema.quality>0)
	surface.set_shader_parameter("origin_z",center.z)
	surface.set_shader_parameter("history_scale",Vector2(tracks.PPU/tracks.W,tracks.PPU/tracks.H))
	_landscape(terrain)
	_light(terrain,run.cinema.quality)
	if winter:
		if _weather: Frost._snow(terrain)
		for side in [-1.,1.]:
			var wall := _vertex(.5+float(side)*.0659, .299, 2.45)
			_lamp(terrain,wall)
	advance(center,0.)

func _vertex(u: float,v: float,h: float) -> Vector3:
	# Project the art continuously over the elevated facade and horizontal floor.
	return Vector3((u-.5)*WIDTH,h,(v-.5)*DEPTH + h*OFFSET.z/OFFSET.y)

func _landscape(holder: Node3D) -> void:
	# A relief mesh. The wall is raised along the orthographic viewing rays,
	# so every tread, seam and frame stays registered at every magnification.
	# Ease from the facade into the floor. A sharp crease would leave a
	# horizontal ambient-occlusion line across the sky on Ultra.
	var strips: Array[Vector2] = []
	var ground := .445 if winter else .318
	var blend := .14 if winter else .067
	var slope := 28.5 if winter else 28.9
	strips.append(Vector2(0.,slope*(ground-.5*blend)))
	for i in 49:
		var t := 1.-float(i)/48.
		strips.append(Vector2(ground-blend*t,.5*slope*blend*t*t))
	strips.append(Vector2(1,0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(1,strips.size()):
		for corner: Vector2i in [Vector2i(0,0),Vector2i(1,0),Vector2i(0,1),Vector2i(0,1),Vector2i(1,0),Vector2i(1,1)]:
			var row: Vector2 = strips[k-1+corner.y]
			st.set_uv(Vector2(corner.x,row.x))
			st.set_normal(Vector3.UP)
			st.add_vertex(_vertex(corner.x,row.x,row.y))
	var base := MeshInstance3D.new()
	base.mesh = st.commit()
	base.material_override = surface
	base.name = "Terrace"
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(base)

func _light(holder: Node3D,quality: int) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("8b9eb3") if winter else Color("91623f")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b4c6e0") if winter else Color("ffdfbe")
	env.ambient_light_energy = .49 if winter else .455
	var sky := WorldEnvironment.new()
	sky.environment = env
	holder.add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff2db") if winter else Color("ffe2b0")
	sun.light_energy = 1.18 if winter else 1.32
	sun.shadow_enabled = quality>0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance=76.
	sun.shadow_normal_bias=.7
	sun.shadow_bias=.1
	sun.shadow_blur=1.
	holder.add_child(sun)
	sun.look_at(Vector3(-.98,-1.18,.58) if winter else Vector3(-1.23,-1.08,.78),Vector3.UP)

func _lamp(root: Node3D,p: Vector3) -> void:
	var glow:=OmniLight3D.new()
	glow.position=p+Vector3(0,0,.26)
	glow.light_color=Color("ff9d39")
	glow.omni_range=2.55
	glow.light_energy=.55
	root.add_child(glow)
	_lamps.append(glow)
	if not _weather: return
	var sparks:=GPUParticles3D.new()
	sparks.position=p+Vector3(0,0,.28)
	sparks.amount=18
	sparks.lifetime=.9
	sparks.preprocess=.9
	sparks.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process:=ParticleProcessMaterial.new()
	process.direction=Vector3(0,1,0)
	process.spread=17
	process.initial_velocity_min=.4
	process.initial_velocity_max=1.24
	process.gravity=Vector3(.78,.3,0)
	process.scale_min=.25
	process.scale_max=1.
	sparks.process_material=process
	var quad:=QuadMesh.new()
	quad.size=Vector2(.033,.076)
	var ink:=StandardMaterial3D.new()
	ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	ink.albedo_color=Color("ffd16b")
	quad.material=ink
	sparks.draw_pass_1=quad
	root.add_child(sparks)

func advance(at: Vector3,delta: float) -> void:
	tracks.advance(at-center,delta,surface,null,[])
	_clock += delta
	for i in _lamps.size():
		var t:=_clock+float(i)*1.251
		_lamps[i].light_energy=.52+.085*sin(t*15.)+.072*sin(t*27.5)

func view_height(zoom: float) -> float:
	var aspect:=_camera.get_viewport().get_visible_rect().size.aspect()
	return minf(SIZE, (WIDTH-.58)/maxf(1.,aspect))*minf(zoom,MAX_ZOOM)

func frame(anchor: Vector3,size: float) -> Vector3:
	var aspect:=_camera.get_viewport().get_visible_rect().size.aspect()
	var x:=maxf(0.,(WIDTH-size*aspect)*.5-.31)
	var z:=maxf(0.,(HEIGHT-size)*.5-.31)*DEPTH/HEIGHT
	return Vector3(clampf(anchor.x,-x,x),0,clampf(anchor.z,-z,z))

func _edges(x: float) -> Vector2:
	var ax:=absf(x)
	if winter:
		return Vector2(-1.67+maxf(0.,ax-9.5)*.245,15.9)
	# The shore narrows under the two date palms. The temple apron extends inland.
	return Vector2(-2.69-clampf((10.-ax)*.42,0.,2.95)+maxf(0.,ax-12.)*.4,10.31+clampf((12.-ax)*.115,0.,.89)-maxf(0.,ax-12.9)*.84)

func inside(at: Vector3,margin:=0.) -> bool:
	var edges:=_edges(at.x)
	return absf(at.x)<=EDGE-margin and at.z>=edges.x+margin and at.z<=edges.y-margin

func step(start: Vector3,to: Vector3) -> Vector3:
	# Arriving mobs enter through the side lanes. Never push them back out or
	# teleport them to the nearest edge. Keep any original leap height.
	to.x=clampf(to.x,minf(-EDGE,start.x),maxf(EDGE,start.x))
	var edges:=_edges(clampf(to.x,-EDGE,EDGE))
	to.z=clampf(to.z,edges.x,maxf(edges.y,start.z) if winter else edges.y)
	return to

func entry(player: Vector3,rng: RandomNumberGenerator) -> Vector3:
	# Spawn beyond even the widest view, preserving room to react near corners.
	if winter and rng.randf()<.28:
		var x:=rng.randf_range(-13.,13.)
		if absf(x-player.x)<5. and player.z>11.: x+=-8. if player.x>0. else 8.
		return Vector3(clampf(x,-16.,16.),0,23.1)
	var side:=-1. if rng.randf()<.5 else 1.
	var lane:=_edges(EDGE)
	var z:=rng.randf_range(lane.x+.18,lane.y-.18)
	return Vector3(side*maxf(23.,absf(player.x)+9.5),0,z)

