extends RefCounted

const Finish := preload("res://game/landscape_finish.gd")
const ProjectileSurfaces := preload("res://game/projectile_surfaces.gd")

const SOIL := """
shader_type spatial;
uniform vec4 soil : source_color;
uniform vec4 dust : source_color;
uniform vec2 bounds = vec2(12.0, 8.0);
uniform int district = 0;
uniform float route = 0.0;
uniform sampler2D earth_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_earth = false;
varying vec2 ground;
float scatter(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise_field(vec2 p) {
	vec2 cell = floor(p);
	vec2 blend = fract(p);
	blend = blend * blend * (3.0 - 2.0 * blend);
	return mix(mix(scatter(cell), scatter(cell + vec2(1, 0)), blend.x),
		mix(scatter(cell + vec2(0, 1)), scatter(cell + vec2(1, 1)), blend.x), blend.y);
}
void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	vec2 p = ground;
	float coarse = noise_field(p * 0.39);
	float grain = noise_field(p * 12.0);
	float rubble = noise_field(p * 3.8) * grain;
	float road = p.y - 0.24 * p.x - sin(p.x * 0.18 + route) * 1.05 + route * 0.38;
	float packed = 1.0 - smoothstep(2.3, 3.9, abs(road) + 1.25 * coarse);
	vec3 color = mix(soil.rgb * 0.70, dust.rgb * 1.12, coarse * 0.58 + grain * 0.30 + packed * 0.12);
	float groove = 1.0 - smoothstep(0.09, 0.30, abs(abs(road) - 0.94) + (grain - 0.5) * 0.14);
	float tread = step(0.49, fract(p.x * 1.9 + road * 1.65));
	if (use_earth) {
		vec3 fine = texture(earth_texture, p * 0.193).rgb;
		vec3 broad = texture(earth_texture, vec2(p.x + p.y, p.y - p.x) * 0.089).rgb;
		vec3 earth = mix(fine, broad, 0.32) * (0.82 + coarse * 0.33 + packed * 0.06);
		color = mix(color, earth, 0.85);
	}
	color *= 1.0 - groove * (0.16 + 0.13 * tread);
	color += rubble * 0.044 - 0.023;
	if (district == 1 || district == 2) {
		vec3 asphalt = mix(soil.rgb * 0.48, dust.rgb * 0.71, coarse * 0.5 + grain * 0.5);
		float slabs = 1.0 - smoothstep(0.012, 0.04, min(abs(fract(p.x / 3.7) - 0.5), abs(fract(p.y / 3.7) - 0.5)));
		float fissure = 1.0 - smoothstep(0.015, 0.06, abs(noise_field(p * 0.9) - 0.43));
		asphalt *= 1.0 - slabs * 0.11 - fissure * 0.10;
		float paint = (1.0 - smoothstep(0.035, 0.095, abs(road))) * step(0.36, fract(p.x / 3.25)) * step(0.29, grain);
		color = mix(color, asphalt, packed * (0.65 + 0.27 * float(district - 1)));
		color = mix(color, vec3(0.56, 0.45, 0.24), paint * 0.75);
	}
	float rim = smoothstep(0.74, 1.38, max(abs(p.x) / bounds.x, abs(p.y) / bounds.y) + coarse * 0.16);
	float cloud = smoothstep(.19,.72, noise_field(p*.092)*.7+coarse*.3);
	ALBEDO = color * (1.0 - rim * 0.24) * mix(vec3(.62,.70,.78), vec3(.98,.967,.93),cloud);
	ROUGHNESS = 0.95;
}
"""

const WATER := """
shader_type spatial;
uniform vec4 color : source_color = vec4(0.15, 0.22, 0.22, 1.0);
varying vec2 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	float ripple = sin(world.x * 0.75 + world.y * 5.2 + TIME * 0.8 + sin(world.x * 0.8 - TIME * 0.6));
	float wave = sin(world.y * 2.8 - world.x * 0.4 + TIME * 0.55);
	float crest = smoothstep(0.6, 1.25, ripple * 0.65 + wave * 0.42);
	float shimmer = exp(-pow((world.x + 8.0 + sin(world.y * 0.4) * 1.5) * 0.13, 2.0));
	ALBEDO = color.rgb * (0.88 + wave * 0.09 + ripple * 0.09) + vec3(0.54, 0.37, 0.17) * crest * shimmer * 0.7;
	ROUGHNESS = 0.40;
	METALLIC = 0.18;
}
"""

var stage: Node3D
var random := RandomNumberGenerator.new()
var extent: Vector2
var materials: Dictionary = {}

static func build(parent: Node3D, layout: int, tint: Color, half_extents: Vector2) -> void:
	var scene := new()
	scene.stage = Node3D.new()
	scene.stage.name = "Landscape"
	parent.add_child(scene.stage)
	scene.extent = half_extents
	scene.random.seed = 95431 + layout * 42719
	scene._light(layout)
	scene._ground(layout, tint)
	scene._rubble(layout)
	scene._vegetation(layout)
	scene._landmarks(layout)
	var car_z := -half_extents.y * 0.16 if layout == 0 else half_extents.y * 0.42
	if layout == 0:
		scene._wreck(Vector3(-5.0, 0.0, -1.0), 0.0, layout)
	else:
		scene._wreck(Vector3(-half_extents.x - 1.4, 0.02, car_z), -0.52 + float(layout % 5) * 0.15, layout)

	scene._batch_boxes()

# Share one unit cube for untextured architecture; retain local spatial culling.
func _batch_boxes() -> void:
	var cells := {}
	for node: MeshInstance3D in stage.find_children("*","MeshInstance3D",true,false):
		if not node.mesh is BoxMesh or not node.material_override is StandardMaterial3D or node.get_child_count() > 0:
			continue
		var at := stage.to_local(node.global_position)
		var cell := Vector2i(floori(at.x / 12.0), floori(at.z / 12.0))
		if not cells.has(cell): cells[cell] = []
		cells[cell].append(node)
	var cube := BoxMesh.new()
	cube.material = Finish.aged()
	for cell: Vector2i in cells:
		var nodes: Array = cells[cell]
		if nodes.size() < 2: continue
		var batch := MultiMeshInstance3D.new()
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.use_colors = true
		instances.mesh = cube
		instances.instance_count = nodes.size()
		stage.add_child(batch)
		batch.position = Vector3(cell.x * 12.0,0,cell.y * 12.0)
		var inverse := batch.global_transform.affine_inverse()
		for i in nodes.size():
			var node: MeshInstance3D = nodes[i]
			var pose := inverse * node.global_transform
			pose.basis = pose.basis.scaled_local(node.mesh.size)
			instances.set_instance_transform(i,pose)
			instances.set_instance_color(i,node.material_override.albedo_color)
			node.free()
		batch.multimesh = instances

func _light(layout: int) -> void:
	var world := WorldEnvironment.new()
	var ambient := Environment.new()
	ambient.background_mode = Environment.BG_COLOR
	ambient.background_color = Color("#463e39").lerp(Color("#626457"), float(layout % 5) * 0.14)
	ambient.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambient.ambient_light_color = Color("#d3d6dc")
	ambient.ambient_light_energy = 0.59
	ambient.fog_enabled = true
	ambient.fog_light_color = Color("#8e9891")
	ambient.fog_density = .0019
	world.environment = ambient
	stage.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "Evening sun"
	sun.rotation_degrees = Vector3(-26.0 - float(layout % 5), -51.0 + float(layout % 5) * 5.0, 0)
	sun.light_color = Color("#fff1db")
	sun.light_energy = 1.06
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 140.0
	stage.add_child(sun)

static func shore_distance(layout: int, half_depth: float) -> float:
	return half_depth + (6.8 if layout == 0 else (4.4 if layout/5 in [0,3] else 22.0))

func _ground(layout: int, tint: Color) -> void:
	var theme := layout / 5
	var soil_colors := [Color("#62533e"), Color("#5b5143"), Color("#5c554b"), Color("#7d6347")]
	var dust_colors := [Color("#a1865d"), Color("#a0835d"), Color("#9b886d"), Color("#ad8960")]
	var ground_shader := Shader.new()
	ground_shader.code = SOIL
	var surface := ShaderMaterial.new()
	surface.shader = ground_shader
	surface.set_shader_parameter("soil", soil_colors[theme].lerp(tint, 0.14))
	surface.set_shader_parameter("dust", dust_colors[theme].lerp(tint, 0.09))
	surface.set_shader_parameter("bounds", extent)
	surface.set_shader_parameter("district", theme)
	surface.set_shader_parameter("route", float(layout % 5) - 1.5)
	const EARTH_PATH := "res://game/art/dry_earth.jpg"
	if ResourceLoader.exists(EARTH_PATH):
		surface.set_shader_parameter("earth_texture", load(EARTH_PATH))
		surface.set_shader_parameter("use_earth", true)
	var sea_border := theme == 0 or theme == 3
	var back := shore_distance(layout,extent.y)
	var front := extent.y + 155.0
	var terrain := PlaneMesh.new()
	terrain.size = Vector2(extent.x * 2.0 + 310.0, back + front)
	var land := _mesh(terrain, Vector3(0, 0, (front - back) * 0.5), surface)
	land.name = "Dust and old tire tracks"
	var floor_body := StaticBody3D.new()
	floor_body.name = "Arena floor"
	var floor_shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(extent.x * 2.0 + 16.0, 0.18, extent.y * 2.0 + 14.0)
	floor_shape.shape = box_shape
	floor_shape.position.y = -0.09
	floor_body.add_child(floor_shape)
	stage.add_child(floor_body)
	if sea_border:
		var waves := Shader.new()
		waves.code = WATER
		var water := ShaderMaterial.new()
		water.shader = waves
		water.set_shader_parameter("color", Color("#344746").lerp(tint, 0.1))
		var bay := PlaneMesh.new()
		bay.size = Vector2(extent.x*2+310.0,240)
		_mesh(bay, Vector3(0, -0.31, -back - 119.95), water)
		if layout > 0:
			_box(Vector3(0, 0.15, -back), Vector3(extent.x * 2.0 + 21.0, 0.54, 0.68), Color("#666155"))
			var caps := Color("#8a7a60")
			for index in range(-10, 11):
				_box(Vector3(float(index) * 2.15, 0.47, -back), Vector3(2.09, 0.12, 0.79), caps)

func _rubble(layout: int) -> void:
	var stone_mesh := SphereMesh.new()
	stone_mesh.radial_segments = 6
	stone_mesh.rings = 3
	var stones := [Color("#776b57"), Color("#989079"), Color("#595649"), Color("#927c65"), Color("#a48b6d")]
	var rubble := MultiMesh.new()
	rubble.transform_format = MultiMesh.TRANSFORM_3D
	rubble.use_colors = true
	rubble.mesh = stone_mesh
	rubble.instance_count = 480
	var base := StandardMaterial3D.new()
	base.vertex_color_use_as_albedo = true
	base.roughness = 1.0
	var debris := MultiMeshInstance3D.new()
	debris.multimesh = rubble
	debris.material_override = base
	debris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(debris)
	for index in range(rubble.instance_count):
		var point := Vector3(random.randf_range(-extent.x - 5.0, extent.x + 6.0), 0, random.randf_range(-extent.y - 4.0, extent.y + 7.0))
		var scale := random.randf_range(0.055, 0.22)
		var stretch := Vector3(scale * 1.45, scale * 0.39, scale)
		rubble.set_instance_transform(index, Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(stretch), point))
		rubble.set_instance_color(index, stones[random.randi_range(0, stones.size() - 1)])
	for index in range(48 if layout == 0 else 24):
		var point := _rim(index, 1.8, 5.8)
		var size := random.randf_range(0.62, 1.62) if index < 14 else random.randf_range(0.28, 0.76)
		if layout == 0 and index >= 24:
			point = Vector3(random.randf_range(-extent.x * 1.2, extent.x * 1.7), 0, -extent.y - random.randf_range(1.6, 4.3))
			size = random.randf_range(0.68, 1.98)
		var rock := _mesh(stone_mesh, point + Vector3.UP * size * 0.12, _mat(stones[(index + layout) % stones.size()]))
		rock.scale = Vector3(size * 1.23, size * 0.66, size * 0.83)
		rock.rotation = Vector3(random.randf_range(-0.35, 0.35), random.randf() * TAU, random.randf_range(-0.3, 0.3))
		var rock_shape := stone_mesh.create_convex_shape()
		var vertices := rock_shape.points
		for vertex in vertices.size():
			vertices[vertex] *= rock.scale
		rock_shape.points = vertices
		ProjectileSurfaces.add_collider(stage, rock_shape, rock.position, ProjectileSurfaces.STONE, rock.basis.orthonormalized())

func _vegetation(layout: int) -> void:
	var tuft_builder := SurfaceTool.new()
	tuft_builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(6):
		var length := random.randf_range(0.15, 0.44)
		var position := Vector3(random.randf_range(-0.15, 0.15), 0, random.randf_range(-0.14, 0.14))
		var tip := position + position * 0.65 + Vector3.UP * length
		tuft_builder.set_normal(Vector3.UP)
		tuft_builder.add_vertex(position - Vector3.RIGHT * 0.027)
		tuft_builder.set_normal(Vector3.UP)
		tuft_builder.add_vertex(position + Vector3.RIGHT * 0.027)
		tuft_builder.set_normal(Vector3.UP)
		tuft_builder.add_vertex(tip)
	var tufts := MultiMesh.new()
	tufts.transform_format = MultiMesh.TRANSFORM_3D
	tufts.use_colors = true
	tufts.mesh = tuft_builder.commit()
	tufts.instance_count = 720 if layout == 0 else (450 if layout < 5 or layout >= 15 else 280)
	var grass := MultiMeshInstance3D.new()
	grass.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var stalk := StandardMaterial3D.new()
	stalk.vertex_color_use_as_albedo = true
	stalk.cull_mode = BaseMaterial3D.CULL_DISABLED
	stalk.roughness = 1.0
	grass.material_override = stalk
	grass.multimesh = tufts
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(grass)
	var dry := [Color("#aa8a50"), Color("#7c7147"), Color("#ac9b67"), Color("#655d40"), Color("#c4a270")]
	for index in range(tufts.instance_count):
		var point := _rim(index, -0.28, 3.9)
		var size := random.randf_range(0.56, 1.62)
		if index % 5 == 0:
			point = Vector3(random.randf_range(-extent.x, extent.x), 0, random.randf_range(-extent.y, extent.y))
			size *= 0.57
		tufts.set_instance_transform(index, Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * size), point))
		tufts.set_instance_color(index, dry[random.randi_range(0, dry.size() - 1)])
	if layout < 5 or layout >= 10:
		_tree(Vector3(-extent.x - (4.3 if layout == 0 else 2.6), 0.0, -extent.y * 0.17), 1.23 if layout == 0 else 0.92)
		if layout % 5 != 1:
			_tree(Vector3(extent.x * 0.80, 0.0, -extent.y - 2.8), 0.78)

func _landmarks(layout: int) -> void:
	var variation := layout % 5
	var north := -extent.y - 2.35
	match layout / 5:
		0:
			if variation == 0:
				_pier(Vector3(extent.x * 0.88, 0, north - 7.45))
				_crates(Vector3(extent.x * 0.96, 0, north - 2.68))
				return
			var pier_x := -extent.x * 0.52 + variation * 2.1
			_pier(Vector3(pier_x, 0, north - 5.2))
			match variation:
				1:
					_crane(Vector3(pier_x - 3.1, 0.15, north - 1.1), 5.8)
					_container(Vector3(extent.x * 0.66, 0.0, north), Color("#815242"), 0.0)
					_container(Vector3(extent.x * 0.66, 2.10, north - 0.10), Color("#58615b"), 0.04)
					_container(Vector3(-extent.x * 0.69, 0.0, north), Color("#646e68"), 0.0)
				2:
					_shed(Vector3(extent.x * 0.38, 0.0, north), 8.2, 3.45)
					_tank(Vector3(-extent.x * 0.58, 0, north - 0.6), 0.67, 2.85)
					_tank(Vector3(-extent.x * 0.79, 0, north - 0.3), 0.67, 2.85)
				3:
					_shed(Vector3(extent.x * 0.51, 0, north - 0.6), 4.7, 2.9)
					_fence(Vector3(-extent.x * 0.53, 0, north + 0.6), 6.5)
					_pole(Vector3(-extent.x * 0.31, 0, north - 0.63))
				4:
					_rails(north + 0.3)
					_boxcar(Vector3(extent.x * 0.28, 0, north - 0.95), Color("#795541"))
					_pole(Vector3(-extent.x * 0.84, 0, north + 0.7))
			_crates(Vector3(-extent.x + 0.5 + variation, 0.0, north + 0.72))
		1:
			_rails(north)
			match variation:
				0:
					_boxcar(Vector3(-extent.x * 0.35, 0.0, north - 1.26), Color("#77523d"))
					_rails(north - 2.65)
					_pole(Vector3(extent.x * 0.44, 0, north + 0.62))
				1:
					_shed(Vector3(extent.x * 0.40, 0, north - 1.6), 8.4, 4.45)
					_crane(Vector3(-extent.x * 0.62, 0, north - 1.1), 4.5)
				2:
					_tank(Vector3(extent.x * 0.75, 0, north - 2.1), 1.21, 4.8)
					_tank(Vector3(extent.x * 0.97, 0, north - 2.85), 0.92, 3.25)
					_shed(Vector3(-extent.x * 0.45, 0, north), 5.8, 3.3)
				3:
					_portal(Vector3(extent.x * 0.38, 0, north - 1.0), 5.15, false)
					_boxcar(Vector3(-extent.x * 0.59, 0, north - 1.26), Color("#544941"))
				4:
					_portal(Vector3(-extent.x * 0.42, 0, north - 0.85), 6.6, true)
					_fence(Vector3(extent.x * 0.58, 0, north + 0.7), 8.5)
		2:
			_fence(Vector3(extent.x * 0.61, 0, north + 0.31), 6.4)
			_pole(Vector3(extent.x * 0.26, 0, north + 0.8))
			_pole(Vector3(-extent.x * 0.87, 0, north + 1.15))
			match variation:
				0:
					_shed(Vector3(-extent.x * 0.4, 0, north), 5.9, 3.9)
					_wreck(Vector3(extent.x * 0.81, 0, north - 1.8), 1.57, layout + 1)
				1:
					_tank(Vector3(-extent.x * 0.48, 0, north - 0.7), 1.05, 4.45)
					_tank(Vector3(-extent.x * 0.73, 0, north - 0.6), 1.05, 3.92)
					_beam(Vector3(-9.1, 2.9, north), Vector3(-3.2, 2.9, north), 0.19, Color("#686f64"))
				2:
					_portal(Vector3(-extent.x * 0.36, 0, north - 0.75), 6.5, true)
				3:
					_shed(Vector3(-extent.x * 0.44, 0, north), 6.7, 3.78)
					_mast(Vector3(extent.x * 0.44, 0, north - 1.72), 7.1)
				4:
					_transformer(Vector3(-extent.x * 0.42, 0, north - 0.24))
					_transformer(Vector3(extent.x * 0.03, 0, north - 1.25))
		3:
			_pier(Vector3(extent.x * 0.5 + variation * 0.7, 0, north - 4.9))
			_fence(Vector3(-extent.x * 0.71, 0, north + 0.8), 4.25)
			match variation:
				0:
					_shed(Vector3(extent.x * 0.78, 0, north + 0.3), 3.3, 2.55)
					_pole(Vector3(-extent.x * 0.2, 0, north + 0.6))
				1:
					_shed(Vector3(-extent.x * 0.36, 0, north - 0.6), 4.9, 3.15)
					_mast(Vector3(extent.x * 0.18, 0, north - 1.35), 6.75)
				2:
					_lighthouse(Vector3(-extent.x * 0.28, 0, north - 1.5), variation)
					_shed(Vector3(extent.x * 0.77, 0, north - 0.9), 3.8, 2.7)
				3:
					_fence(Vector3(-extent.x * 0.26, 0, north - 1.08), 8.7)
					_crates(Vector3(extent.x * 0.43, 0, north + 0.85))
					_boat(Vector3(extent.x * 0.51, -0.18, north - 8.2))
				4:
					_boat(Vector3(extent.x * 0.31, -0.18, north - 5.6))
					_lighthouse(Vector3(-extent.x * 0.52, 0, north - 1.54), variation)
					_shed(Vector3(extent.x * 0.85, 0, north - 0.6), 3.8, 2.6)

func _rim(index: int, near_gap: float, far_gap: float) -> Vector3:
	var side := index % 4
	var stretch := random.randf_range(-1.0, 1.0)
	var gap := random.randf_range(near_gap, far_gap)
	match side:
		0:
			return Vector3(-extent.x - gap, 0, extent.y * stretch)
		1:
			return Vector3(extent.x + gap, 0, extent.y * stretch)
		2:
			return Vector3(extent.x * stretch, 0, -extent.y - gap)
		_:
			return Vector3(extent.x * stretch, 0, extent.y + gap)

func _container(point: Vector3, coat: Color, heading: float) -> void:
	var root := _group(point, heading)
	var iron := coat.darkened(0.40)
	_box(Vector3(0, 1.06, 0), Vector3(5.05, 2.11, 2.26), iron, root)
	ProjectileSurfaces.add_box(root, Vector3(0, 1.06, 0), Vector3(5.05, 2.11, 2.26), ProjectileSurfaces.METAL)
	_box(Vector3(0, 1.09, 0), Vector3(4.87, 1.91, 2.24), coat, root)
	for side in [-1, 1]:
		for index in range(-11, 12):
			_box(Vector3(float(index) * 0.205, 1.03, side * 1.155), Vector3(0.073, 1.78, 0.095), coat.lightened(0.12), root)
		for level in [0.13, 1.98]:
			_box(Vector3(0, level, side * 1.17), Vector3(5.1, 0.12, 0.13), iron, root)
		for door in [-0.54, 0.54]:
			_box(Vector3(side * 2.55, 1.05, door), Vector3(0.07, 1.82, 1.01), coat, root)
			_box(Vector3(side * 2.60, 1.05, door), Vector3(0.06, 1.68, 0.04), Color("#8c8270"), root)

func _pier(point: Vector3) -> void:
	var wood := Color("#665441")
	for index in range(24):
		var z := -3.25 + index * 0.28
		_box(point + Vector3(0, 0.36, z), Vector3(3.1, 0.17, 0.25), wood.lightened(random.randf_range(-0.12, 0.18)))
	for x in [-1.34, 1.34]:
		for z in [-3.22, -0.60, 2.22]:
			_cylinder(point + Vector3(x, 0.13, z), 0.15, 0.17, 1.66, Color("#493e32"), 8)
	for x in [-1.47, 1.47]:
		_box(point + Vector3(x, 0.43, 0), Vector3(0.07, 0.10, 6.75), wood.darkened(0.23))

func _crane(point: Vector3, height: float) -> void:
	var steel := Color("#927042")
	var dark := Color("#4e4538")
	for offset in [-0.72, 0.72]:
		_box(point + Vector3(offset, height * 0.5, 0), Vector3(0.17, height, 0.31), steel)
		_box(point + Vector3(offset, 0.12, 0), Vector3(0.8, 0.24, 1.55), dark)
	_box(point + Vector3(1.65, height, 0), Vector3(5.9, 0.31, 0.42), steel)
	for index in range(4):
		var lower := height / 4.0 * index
		var upper := lower + height / 4.0
		var side := -1.0 if index % 2 == 0 else 1.0
		_beam(point + Vector3(side * 0.71, lower, 0.0), point + Vector3(-side * 0.71, upper, 0.0), 0.092, dark)
	_beam(point + Vector3(0.70, height * 0.68, 0), point + Vector3(2.88, height, 0), 0.17, steel)
	_cylinder(point + Vector3(4.18, height - 0.77, 0), 0.029, 0.029, 1.57, dark, 6)
	_box(point + Vector3(4.18, height - 1.59, 0), Vector3(0.51, 0.18, 0.26), dark)

func _crates(point: Vector3) -> void:
	for index in range(5):
		var size := random.randf_range(0.55, 0.96)
		var root := _group(point + Vector3(index * 0.63, size * 0.5, random.randf_range(-0.4, 0.4)), random.randf_range(-0.6, 0.6))
		var wood := Color("#8b6948").lerp(Color("#674d37"), random.randf())
		_box(Vector3.ZERO, Vector3.ONE * size, wood, root)
		for side in [-1, 1]:
			_box(Vector3(size * side * 0.34, size * 0.52, 0), Vector3(size * 0.12, 0.041, size * 1.03), wood.lightened(0.15), root)
			_box(Vector3(0, size * side * 0.37, size * 0.52), Vector3(size, size * 0.13, 0.045), wood.darkened(0.25), root)

func _rails(z: float) -> void:
	var sleeper := Color("#4f4436")
	for index in range(-20, 21):
		_box(Vector3(float(index) * 0.72, 0.06, z - 1.25), Vector3(0.34, 0.12, 2.26), sleeper)
	for track in [-0.77, 0.77]:
		var rail := Vector3(0, 0.18, z - 1.25 + track)
		var size := Vector3(29, 0.15, 0.12)
		_box(rail, size, Color("#80746a"))
		ProjectileSurfaces.add_box(stage, rail, size, ProjectileSurfaces.METAL)

func _boxcar(point: Vector3, color: Color) -> void:
	var base := Color("#423e37")
	_container(point + Vector3.UP * 0.67, color, 0.0)
	_box(point + Vector3.UP * 0.56, Vector3(5.25, 0.22, 2.29), base)
	for end in [-1, 1]:
		_box(point + Vector3(end * 2.78, 0.54, 0), Vector3(0.40, 0.17, 0.27), base)
		for axle in [-0.43, 0.43]:
			for track in [-0.77, 0.77]:
				var wheel := point + Vector3(end * 1.58 + axle, 0.36, track)
				_cylinder(wheel, 0.24, 0.24, 0.18, base, 10).rotation.x = PI * 0.5

func _portal(point: Vector3, width: float, shutter: bool) -> void:
	var concrete := Color("#827465")
	var trim := Color("#59564d")
	var height := 3.5
	for side in [-1, 1]:
		var column := point + Vector3(width * side * 0.455, height * 0.50, 0)
		_box(column, Vector3(0.78, height, 1.66), concrete)
		ProjectileSurfaces.add_box(stage, column, Vector3(0.78, height, 1.66), ProjectileSurfaces.CONCRETE)
		_box(column + Vector3(0, -1.61, 0.04), Vector3(0.91, 0.26, 1.82), trim)
		_box(column + Vector3(side * -0.425, 0.57, 0.84), Vector3(0.16, 0.19, 0.055), Color("#b49761"))
	_box(point + Vector3(0, height, 0), Vector3(width, 0.67, 1.76), concrete)
	ProjectileSurfaces.add_box(stage, point + Vector3(0, height, 0), Vector3(width, 0.67, 1.76), ProjectileSurfaces.CONCRETE)
	_box(point + Vector3(0, height + 0.34, 0), Vector3(width + 0.2, 0.16, 1.98), trim)
	_box(point + Vector3(0, 1.55, -0.72), Vector3(width - 0.64, 3.1, 0.34), trim.darkened(0.48))
	if shutter:
		ProjectileSurfaces.add_box(stage, point + Vector3(0, 1.485, -0.47), Vector3(width - 0.69, 2.857, 0.13), ProjectileSurfaces.METAL)
		for index in range(16):
			var level := 0.135 + index * 0.18
			_box(point + Vector3(0, level, -0.47), Vector3(width - 0.69, 0.157, 0.13), trim.lightened(float(index % 3) * 0.041))

func _mast(point: Vector3, height: float) -> void:
	var steel := Color("#726b60")
	for side in [-1, 1]:
		_beam(point + Vector3(side * 0.58, 0, 0), point + Vector3(side * 0.15, height, 0), 0.10, steel)
	for index in range(7):
		var low := height * float(index) / 7.0
		var high := height * float(index + 1) / 7.0
		var spread := 0.58 - index * 0.06
		_beam(point + Vector3(-spread, low, 0), point + Vector3(spread, low, 0), 0.075, steel)
		_beam(point + Vector3(-spread, low, 0), point + Vector3(spread - 0.05, high, 0), 0.063, steel)
	_box(point + Vector3.UP * (height - 0.35), Vector3(2.08, 0.072, 0.096), steel)
	for tip in [-0.89, 0.89]:
		_box(point + Vector3(tip, height - 0.37, 0), Vector3(0.14, 0.62, 0.09), Color("#af9c7a"))
	_cylinder(point + Vector3.UP * (height + 0.12), 0.09, 0.12, 0.23, Color("#ad6141"), 8)

func _transformer(point: Vector3) -> void:
	var shell := Color("#696b59")
	var porcelain := Color("#867158")
	_box(point + Vector3.UP * 0.14, Vector3(2.95, 0.28, 1.90), Color("#7a7062"))
	_box(point + Vector3.UP * 0.92, Vector3(2.55, 1.49, 1.51), shell)
	_box(point + Vector3.UP * 1.67, Vector3(2.68, 0.17, 1.64), shell.darkened(0.20))
	for index in range(14):
		_box(point + Vector3(-1.11 + index * 0.17, 0.92, 0.80), Vector3(0.075, 1.21, 0.19), shell.darkened(0.18))
	for x in [-0.85, 0.0, 0.85]:
		_cylinder(point + Vector3(x, 2.08, 0.13), 0.085, 0.085, 0.70, porcelain, 8)
		for level in [1.85, 2.04, 2.23]:
			_cylinder(point + Vector3(x, level, 0.13), 0.16, 0.16, 0.07, porcelain.darkened(0.18), 8)

func _boat(point: Vector3) -> void:
	var hull := Color("#6f5d47")
	var deck := Color("#897a60")
	var cabin := Color("#a69b7f")
	_box(point + Vector3.UP * 0.25, Vector3(5.32, 0.66, 2.28), hull)
	_box(point + Vector3.UP * 0.59, Vector3(5.35, 0.10, 2.28), deck)
	for side in [-1, 1]:
		var prow := _box(point + Vector3(-2.73, 0.29, side * 0.57), Vector3(1.42, 0.65, 0.19), hull)
		prow.rotation.y = side * -0.87
		_box(point + Vector3(0.05, 0.76, side * 1.10), Vector3(5.25, 0.11, 0.07), hull.lightened(0.09))
		_box(point + Vector3(0.61, 1.35, side * 0.70), Vector3(1.53, 0.34, 0.047), Color("#3c4540"))
	_box(point + Vector3(0.63, 1.09, 0), Vector3(1.96, 0.89, 1.36), cabin)
	_box(point + Vector3(0.63, 1.62, 0), Vector3(2.17, 0.16, 1.60), deck)
	_pole(point + Vector3(0.88, -1.16, 0.17))

func _tank(point: Vector3, radius: float, height: float) -> void:
	var finish := Color("#6a7066")
	_cylinder(point + Vector3.UP * (height * 0.5), radius, radius, height, finish, 16)
	_cylinder(point + Vector3.UP * (height + 0.18), radius * 0.53, radius, 0.36, finish.lightened(0.14), 16)
	for y in [0.28, height * 0.52, height - 0.42]:
		_cylinder(point + Vector3.UP * y, radius * 1.025, radius * 1.025, 0.11, Color("#84674d"), 16)
	for index in range(int(height / 0.36)):
		_box(point + Vector3(radius * 0.69, index * 0.36 + 0.29, radius * 0.76), Vector3(0.34, 0.05, 0.10), Color("#423b33"))

func _shed(point: Vector3, width: float, height: float) -> void:
	var plaster := Color("#776a58")
	var trim := Color("#49463e")
	_box(point + Vector3(0, height * 0.5, 0), Vector3(width, height, 2.57), plaster)
	_box(point + Vector3(0, height + 0.09, 0), Vector3(width + 0.29, 0.21, 2.82), trim)
	_box(point + Vector3(0, 0.23, 0), Vector3(width + 0.08, 0.25, 2.64), trim)
	var door_center := point + Vector3(-width * 0.12, 1.08, 1.31)
	_box(door_center, Vector3(width * 0.43, 1.89, 0.11), trim)
	for index in range(16):
		_box(door_center + Vector3(0, index * 0.108 - 0.8, 0.077), Vector3(width * 0.4, 0.026, 0.043), plaster.darkened(0.27))
	for offset in [-width * 0.37, width * 0.36]:
		var window := point + Vector3(offset, height * 0.77, 1.33)
		_box(window, Vector3(width * 0.17, 0.51, 0.12), Color("#302f29"))
		_box(window + Vector3(0, 0, 0.074), Vector3(0.06, 0.51, 0.06), trim)
		_box(window + Vector3(0, -0.27, 0.072), Vector3(width * 0.20, 0.08, 0.23), plaster.lightened(0.15))

func _fence(point: Vector3, length: float) -> void:
	var metal := Color("#736b5c")
	var height := 1.54
	for offset in [-length / 2.0, 0.0, length / 2.0]:
		_box(point + Vector3(offset, height * 0.5, 0), Vector3(0.11, height, 0.11), metal.darkened(0.26))
	for level in [0.27, height - 0.13]:
		_box(point + Vector3(0, level, 0), Vector3(length, 0.065, 0.065), metal)
	for index in range(int(length / 0.29)):
		var x := index * 0.29 - length * 0.46
		_beam(point + Vector3(x - 0.15, 0.27, 0), point + Vector3(x + 0.15, height - 0.13, 0), 0.018, metal)
		_beam(point + Vector3(x + 0.15, 0.27, 0), point + Vector3(x - 0.15, height - 0.13, 0), 0.018, metal)

func _pole(point: Vector3) -> void:
	var metal := Color("#575148")
	_cylinder(point + Vector3.UP * 1.85, 0.070, 0.12, 3.7, metal, 8)
	_beam(point + Vector3(0, 3.5, 0), point + Vector3(0.75, 3.67, 0.32), 0.072, metal)
	_box(point + Vector3(0.76, 3.62, 0.33), Vector3(0.41, 0.11, 0.29), metal)
	_box(point + Vector3(0.76, 3.55, 0.33), Vector3(0.29, 0.034, 0.21), Color("#d4b47c"))

func _lighthouse(point: Vector3, variant: int) -> void:
	var masonry := Color("#b9a383")
	var paint := Color("#6c4031")
	var dark := Color("#3f4239")
	_cylinder(point + Vector3.UP * 0.18, 1.30, 1.47, 0.36, dark, 14)
	for index in range(5):
		var offset := float(index) * 1.14
		_cylinder(point + Vector3.UP * (offset + 0.90), 1.10 - index * 0.092, 1.19 - index * 0.092, 1.14, masonry if (index + variant) % 3 != 1 else paint, 16)
	_cylinder(point + Vector3.UP * 6.14, 0.97, 1.04, 0.28, dark, 16)
	_cylinder(point + Vector3.UP * 6.66, 0.63, 0.68, 0.89, dark, 10)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("#e6b76b")
	glow.emission_enabled = true
	glow.emission = Color("#f8a943")
	glow.emission_energy_multiplier = 0.7
	var glass := CylinderMesh.new()
	glass.top_radius = 0.664
	glass.bottom_radius = 0.686
	glass.height = 0.63
	glass.radial_segments = 10
	_mesh(glass, point + Vector3.UP * 6.69, glow)
	for index in range(10):
		var angle := TAU * index / 10.0
		var edge := Vector3(cos(angle), 0, sin(angle))
		_cylinder(point + Vector3.UP * 6.68 + edge * 0.67, 0.035, 0.035, 0.83, dark, 6)
	_cylinder(point + Vector3.UP * 7.27, 0.10, 0.88, 0.57, paint, 16)
	_box(point + Vector3(0, 0.97, 1.13), Vector3(0.49, 1.19, 0.14), dark)

func _wreck(point: Vector3, heading: float, variant: int) -> void:
	var paint_variants := [Color("#aea78f"), Color("#a18d68"), Color("#75817a"), Color("#9c715a"), Color("#a19b81")]
	var paint: Color = paint_variants[variant % paint_variants.size()]
	var rust := Color("#8e573e")
	var trim := Color("#4f463a")
	var glass := Color("#343e3b")
	var root := _group(point, heading)
	root.name = "Abandoned station wagon"
	if variant == 0:
		root.add_to_group(&"solid_wagon", true)
	ProjectileSurfaces.add_box(root, Vector3(0.61, 1.13, 0), Vector3(1.8, 0.69, 1.25), ProjectileSurfaces.METAL)
	_box(Vector3(0, 0.43, 0), Vector3(3.43, 0.53, 1.51), paint.darkened(0.19), root)
	ProjectileSurfaces.add_box(root, Vector3(0, 0.43, 0), Vector3(3.43, 0.53, 1.51), ProjectileSurfaces.METAL)
	_box(Vector3(-0.93, 0.73, 0), Vector3(1.32, 0.16, 1.47), paint, root)
	ProjectileSurfaces.add_box(root, Vector3(-0.93, 0.73, 0), Vector3(1.32, 0.16, 1.47), ProjectileSurfaces.METAL)
	_box(Vector3(0.56, 0.86, 0), Vector3(1.98, 0.24, 1.42), paint, root)
	ProjectileSurfaces.add_box(root, Vector3(0.56, 0.86, 0), Vector3(1.98, 0.24, 1.42), ProjectileSurfaces.METAL)
	_box(Vector3(0.61, 1.12, 0), Vector3(1.78, 0.56, 1.16), glass, root)
	_box(Vector3(0.61, 1.42, 0), Vector3(1.80, 0.12, 1.25), paint, root)
	_box(Vector3(-0.40, 1.10, 0), Vector3(0.095, 0.61, 1.16), glass, root).rotation.z = -0.36
	_box(Vector3(-1.74, 0.58, 0), Vector3(0.073, 0.18, 0.73), trim, root)
	for slot in range(8):
		_box(Vector3(-1.784, 0.59, float(slot) * 0.083 - 0.29), Vector3(0.016, 0.127, 0.024), paint.darkened(0.38), root)
	for x in [-1.04, 1.06]:
		for side in [-1, 1]:
			var wheel := Vector3(x, 0.29, side * 0.73)
			_cylinder(wheel, 0.285, 0.285, 0.24, Color("#302f2a"), 12, root).rotation.x = PI / 2.0
			_cylinder(wheel + Vector3(0, 0, side * 0.12), 0.156, 0.156, 0.039, Color("#7e7461"), 10, root).rotation.x = PI / 2.0
	for side in [-1, 1]:
		for x in [-0.31, 0.46, 1.49]:
			_box(Vector3(x, 1.12, side * 0.60), Vector3(0.055, 0.54, 0.058), paint, root)
		_box(Vector3(0.53, 1.51, side * 0.47), Vector3(1.64, 0.035, 0.036), trim, root)
		_box(Vector3(0.36, 0.82, side * 0.724), Vector3(0.18, 0.032, 0.023), trim, root)
		_box(Vector3(-1.72, 0.57, side * 0.53), Vector3(0.065, 0.17, 0.22), Color("#cdb480"), root)
		_box(Vector3(1.74, 0.63, side * 0.65), Vector3(0.062, 0.14, 0.14), Color("#9d5040"), root)
	for x in [-1.74, 1.74]:
		_box(Vector3(x, 0.38, 0), Vector3(0.17, 0.13, 1.58), trim, root)
	for index in range(22):
		var spot := Vector3(random.randf_range(-1.19, 1.22), 0.60, 0.762 if index % 2 == 0 else -0.762)
		_box(spot + Vector3.UP * random.randf_range(-0.14, 0.14), Vector3(random.randf_range(0.025, 0.18), random.randf_range(0.023, 0.074), 0.012), rust.lerp(trim, random.randf()), root)
	if variant == 0:
		_box(Vector3(0.07, 0.91, 0.596), Vector3(0.63, 0.36, 0.055), trim.darkened(0.23), root)
		var door := _group(Vector3(-0.36, 0.69, 0.74), -0.92, root)
		_box(Vector3(0.35, 0, 0), Vector3(0.71, 0.45, 0.089), paint, door)
		_box(Vector3(0.34, 0.025, 0.052), Vector3(0.64, 0.32, 0.039), paint.darkened(0.18), door)
		_box(Vector3(0.52, 0.32, 0), Vector3(0.039, 0.29, 0.042), paint, door)
		_box(Vector3(0.04, 0.33, 0), Vector3(0.042, 0.31, 0.042), paint, door).rotation.z = -0.29
		_box(Vector3(0.31, 0.46, 0), Vector3(0.44, 0.037, 0.046), paint, door)

func _tree(point: Vector3, size: float) -> void:
	var bark := Color("#544537")
	var trunk := point + Vector3(0.25, 1.53, -0.08) * size
	_beam(point, trunk, 0.26 * size, bark)
	_beam(trunk, point + Vector3(-0.11, 2.84, -0.11) * size, 0.17 * size, bark)
	var leaf := SphereMesh.new()
	leaf.radial_segments = 6
	leaf.rings = 2
	var ochre := [Color("#756039"), Color("#8d7240"), Color("#aa8345"), Color("#b68945"), Color("#c89a4d")]
	for index in range(7):
		var angle := index * TAU / 7.0
		var crown := point + Vector3(cos(angle) * 1.28, 2.52 + random.randf_range(-0.1, 0.56), sin(angle) * 1.09) * size
		_beam(trunk, crown, 0.089 * size, bark)
		for branch in range(4):
			var patch_angle := angle + float(branch) * TAU * 0.25
			var tip := crown + Vector3(cos(patch_angle) * 0.56, random.randf_range(-0.14, 0.29), sin(patch_angle) * 0.43) * size
			_beam(crown, tip, 0.052 * size, bark)
			for detail in range(3):
				var patch := tip + Vector3(random.randf_range(-0.24, 0.24), random.randf_range(0.0, 0.16), random.randf_range(-0.20, 0.20)) * size
				var cluster := _mesh(leaf, patch, _mat(ochre[(index + branch + detail) % ochre.size()]))
				cluster.scale = Vector3(0.52, 0.18, 0.39) * size * random.randf_range(0.75, 1.19)
				cluster.rotation.y = patch_angle

func _group(point: Vector3, heading: float, parent: Node3D = null) -> Node3D:
	var group := Node3D.new()
	group.position = point
	group.rotation.y = heading
	var target := parent if parent != null else stage
	target.add_child(group)
	return group

func _mat(color: Color) -> StandardMaterial3D:
	if not materials.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.87
		materials[color] = material
	return materials[color]

func _mesh(geometry: Mesh, point: Vector3, material: Material, parent: Node3D = null) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = geometry
	instance.material_override = material
	instance.position = point
	var target := parent if parent != null else stage
	target.add_child(instance)
	return instance

func _box(point: Vector3, size: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var geometry := BoxMesh.new()
	geometry.size = size
	return _mesh(geometry, point, _mat(color), parent)

func _cylinder(point: Vector3, top: float, bottom: float, height: float, color: Color, sides: int, parent: Node3D = null) -> MeshInstance3D:
	var geometry := CylinderMesh.new()
	geometry.top_radius = top
	geometry.bottom_radius = bottom
	geometry.height = height
	geometry.radial_segments = sides
	return _mesh(geometry, point, _mat(color), parent)

func _beam(start: Vector3, finish: Vector3, width: float, color: Color) -> void:
	var delta := finish - start
	var beam := _box((start + finish) * 0.5, Vector3(width, width, delta.length()), color)
	beam.look_at(stage.to_global(finish), Vector3.UP)
