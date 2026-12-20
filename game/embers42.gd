extends MultiMeshInstance3D
## One draw for all the fire, drifting soot and dying embers on bodies.
## Deliberately independent of the burning fuel volumes and damage timers.
const EFFECT := preload("res://game/embers42.gdshader")
const CAPACITY := 160
const AFTER_LANDING := 5.35
static var geometry: ArrayMesh
static var turbulence: ImageTexture

class Patch:
	var body: Node3D
	var surface: Callable
	var split := false
	var archived := false
	var on_floor := false
	var age := 0.
	var landed_age := 0.
	var bulk := 1.
	var phase := 0.
	var axis := Vector3.RIGHT
	var at := Vector3.ZERO
	var floor_y := 0.

	func trace(torso:Vector3, heading:Vector3) -> void:
		if not torso.is_finite() or not heading.is_finite(): return
		at=torso
		at.y=maxf(floor_y+.04,torso.y-.21*bulk)
		var flat:=heading.slide(Vector3.UP)
		if flat.length_squared()>.002: axis=flat.normalized()

	func settle(contact:Vector3, heading:Vector3) -> void:
		if on_floor:return
		on_floor=true
		if not split:
			trace(contact,heading)
		if surface.is_valid() and surface.call(at)==&"water":
			landed_age=AFTER_LANDING

	func advance(dt:float) -> bool:
		age+=dt
		if split and is_instance_valid(body):
			# The two halves can settle independently. Track the upper
			# half's solved spine rather than the last foot to hit ground.
			var links:Array=body.get("last_stable")
			if links.size()>3:
				var hip:Vector3=links[1].origin
				var chest:Vector3=links[3].origin
				trace(hip.lerp(chest,.64),chest-hip)
		elif not archived and not is_instance_valid(body):
			# A body removed without archiving can have been revived.
			return false
		if not on_floor and (age>3.5 or not is_instance_valid(body)):
			settle(at,axis)
		if on_floor: landed_age+=dt
		return landed_age<AFTER_LANDING

var patches:Array[Patch]=[]
var _next_phase:=.31
var _priming:=true

func setup(origin:Vector3, flame:Texture2D, smoke:Texture2D) -> void:
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	process_priority=20
	if geometry==null:
		var builder:=SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Soft spill, two smoke lobes, three fire tongues, banked
		# embers and rising sparks. All share the two resident atlases.
		for id in 17:
			for uv in [Vector2.ZERO,Vector2.DOWN,Vector2.RIGHT,Vector2.RIGHT,Vector2.DOWN,Vector2.ONE]:
				builder.set_uv(uv)
				builder.set_uv2(Vector2(id,0.))
				builder.add_vertex(Vector3(uv.x-.5,1.-uv.y,0.))
		builder.index()
		geometry=builder.commit()
		geometry.custom_aabb=AABB(Vector3(-1.7,-.4,-1.7),Vector3(3.4,3.5,3.4))
		var noise:=FastNoiseLite.new()
		noise.frequency=.083
		noise.fractal_octaves=4
		noise.fractal_gain=.60
		var image:=noise.get_seamless_image(128,128)
		image.generate_mipmaps()
		turbulence=ImageTexture.create_from_image(image)
	var mat:=ShaderMaterial.new()
	mat.shader=EFFECT
	mat.render_priority=2
	mat.set_shader_parameter("flame",flame)
	mat.set_shader_parameter("smoke",smoke)
	mat.set_shader_parameter("eddies",turbulence)
	material_override=mat
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data=true
	multimesh.mesh=geometry
	multimesh.instance_count=CAPACITY
	# Warm a zero-opacity instance once, while the run is loading.
	multimesh.visible_instance_count=1
	multimesh.set_instance_transform(0,Transform3D(Basis.IDENTITY,origin))
	multimesh.set_instance_custom_data(0,Color(0.,0.,1.,0.))
	if DisplayServer.get_name()=="headless": _primed()
	else: RenderingServer.frame_post_draw.connect(_primed,CONNECT_ONE_SHOT)

func _primed()->void:
	_priming=false
	if patches.is_empty():clear()

func clear()->void:
	patches.clear()
	multimesh.visible_instance_count=0
	set_process(false)

func ignite(corpse:Node3D,body:Node3D,bulk:float,surface:Callable)->void:
	var patch:=Patch.new()
	patch.surface=surface
	patch.body=corpse
	patch.bulk=clampf(bulk,.85,1.6)
	patch.floor_y=body.global_position.y
	patch.at=body.global_position+Vector3.UP*.58*patch.bulk
	patch.phase=_next_phase
	_next_phase=fposmod(_next_phase+.61803399,1.)
	if corpse.has_method("follow_embers42"):
		corpse.call("follow_embers42",patch)
	else:
		patch.split=true
		patch.archived=true
	corpse.connect("body_settled",patch.settle,CONNECT_ONE_SHOT)
	if patches.size()>=CAPACITY:patches.pop_front()
	patches.append(patch)
	set_process(true)

func _process(delta:float)->void:
	if _priming and patches.is_empty():return
	var count:=0
	for patch in patches:
		if not patch.advance(delta):continue
		patches[count]=patch
		var frame:=Basis(patch.axis,Vector3.UP,patch.axis.cross(Vector3.UP))
		multimesh.set_instance_transform(count,Transform3D(frame,patch.at))
		multimesh.set_instance_custom_data(count,Color(patch.age,patch.landed_age,patch.bulk,patch.phase))
		count+=1
	if count!=patches.size():patches.resize(count)
	multimesh.visible_instance_count=count
	if count==0:set_process(false)
