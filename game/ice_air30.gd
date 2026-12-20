extends RefCounted
## The ice bed sheds powder close to the surface. The second layer falls from
## above the cliffs. Both layers animate entirely on the GPU, including in menus.
const AIR := preload("res://game/ice_air30.gdshader")
const BANKS := [
	Vector2(-17.,-33.),Vector2(-16.6,-25.),Vector2(-14.5,-20.),
	Vector2(-10.8,-16.8),Vector2(-8.2,-12.9),Vector2(-6.7,-8.),
	Vector2(-4.3,-3.3),Vector2(-.7,-.3),Vector2(2.6,-3.8),
	Vector2(5.3,-8.7),Vector2(9.7,-11.5),Vector2(13.6,-14.4),
	Vector2(19.,-18.6),Vector2(24.,-21.4),Vector2(30.,-24.2),
	Vector2(36.3,-25.6),Vector2(41.,-28.)]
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
	field.instance_count = [0,17,34][quality] if powder else [880,1690,2740][quality]
	for i in field.instance_count:
		var site:Vector3
		if powder:
			# Stagger two unrelated gusts on opposite shoulders of each bend.
			var bed:Vector2 = BANKS[i % BANKS.size()]
			site = Vector3(bed.x+rng.randf_range(-2.2,1.3),0.,bed.y+rng.randf_range(-1.8,1.8))
		else:
			site = Vector3(rng.randf_range(-44.,53.),0.,rng.randf_range(-50.,26.))
		field.set_instance_transform(i,Transform3D(Basis.IDENTITY,site))
		field.set_instance_custom_data(i, Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	field.custom_aabb = AABB(Vector3(-59.,-1.,-55.),Vector3(130.,17.,87.))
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
