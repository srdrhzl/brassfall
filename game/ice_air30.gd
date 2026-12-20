extends RefCounted
## The ice bed sheds powder close to the surface. The second layer falls from
## above the cliffs. Both layers animate entirely on the GPU, including in menus.
const AIR := preload("res://game/ice_air30.gdshader")
static var _layers: Dictionary = {}

static func _field(powder:bool, quality:int) -> MultiMesh:
	var key := quality + (3 if powder else 0)
	if _layers.has(key): return _layers[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = 30578 if powder else 31693
	var mat := ShaderMaterial.new()
	mat.shader = AIR
	mat.set_shader_parameter("powder",powder)
	mat.render_priority = -8 if powder else -7
	var card := QuadMesh.new()
	card.material = mat
	var field := MultiMesh.new()
	field.transform_format = MultiMesh.TRANSFORM_3D
	field.use_custom_data = true
	field.mesh = card
	field.instance_count = [0,43,91][quality] if powder else [1910,3510,5470][quality]
	for i in field.instance_count:
		var site:=Vector3(rng.randf_range(-52.,55.),0.,rng.randf_range(-66.,64.))
		field.set_instance_transform(i,Transform3D(Basis.IDENTITY,site))
		field.set_instance_custom_data(i, Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	field.custom_aabb = AABB(Vector3(-68.,-1.,-72.),Vector3(144.,17.,148.))
	_layers[key] = field
	return field

static func build(parent:Node3D, quality:int) -> void:
	var stream := Node3D.new()
	stream.name = "GlacierAir"
	stream.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(stream)
	for powder in [true,false]:
		if powder and quality<=0: continue
		var layer := MultiMeshInstance3D.new()
		layer.name = "Wind scour" if powder else "Snowfall"
		layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		layer.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		layer.multimesh = _field(powder,clampi(quality,0,2))
		stream.add_child(layer)
