extends RefCounted
## Scanned plants from Poly Haven (CC0, see game/plants/CREDITS.md): trees, shrubs and grass.
##
## Each plant is made from the Poly Haven 1k glTF:
##   <name>.res    ArrayMesh in metres, foot of the trunk at the origin; one surface per part
##   <name>.json   {"parts": [{"tex": texture name, "kind": "solid" | "leaf"}], "height", "radius"}
##   <tex>_albedo.webp   rgb = colour x ambient occlusion, a = cut-out (leaves)
##   <tex>_surface.webp  rg = OpenGL tangent normal, b = roughness
## Trunks and branches keep the scan, reduced. A tree's leaves are cards that show its own leaves,
## rendered from the scan into an atlas; grass and shrubs keep a share of their own blade cards.
## Leaf parts sway in the wind and can be tinted toward a map's foliage colour.

const Assets := preload("res://game/asset_io.gd")
const FOLDER := "res://game/plants/"

const SOLID_SHADER := """
shader_type spatial;
uniform sampler2D albedo_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_map : filter_linear_mipmap_anisotropic, repeat_enable;
void fragment() {
	vec4 a = texture(albedo_map, UV);
	vec3 s = texture(surface_map, UV).rgb;
	// Read raw: the compatibility renderer does not linearise run-time loaded textures.
	ALBEDO = pow(a.rgb, vec3(2.2)) * COLOR.rgb;
	ROUGHNESS = s.b;
	NORMAL_MAP = vec3(s.rg, 1.0);
}
"""

const LEAF_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D albedo_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_map : filter_linear_mipmap_anisotropic, repeat_enable;
// Foliage colour the leaves are pulled toward, and how far (olive leaves are grey-green).
uniform vec3 tint = vec3(0.5);
uniform float tint_amount = 0.0;
uniform float sway = 0.04;
uniform float height = 4.0;
// Grass reads better lit like the ground it grows from: its normals lean to straight up.
uniform float lean_up = 0.0;
uniform float cut = 0.45;
uniform float brightness = 1.0;
uniform float response = 2.2;
uniform float wrap_light = 0.5;
uniform float transmit = 0.35;
uniform float shadow_floor = 0.35;
varying float shade;
void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = clamp(VERTEX.y / height, 0.0, 1.0);
	float t = TIME * 1.7 + world.x * 0.21 + world.z * 0.17;
	vec3 push = vec3(sin(t) + 0.4 * sin(t * 2.3 + 1.0), 0.0, cos(t * 0.8) * 0.6) * sway * h * h;
	// Plants have orthogonal (possibly scaled) axes. Reuse reciprocal squared lengths.
	mat3 axes=mat3(MODEL_MATRIX);
	vec3 inv_size=1./max(vec3(.00000001),vec3(dot(axes[0],axes[0]),dot(axes[1],axes[1]),dot(axes[2],axes[2])));
	VERTEX += (push*axes)*inv_size;
	// Inside the canopy is darker than its rim.
	shade = mix(0.72, 1.0, h);
	NORMAL = normalize(mix(NORMAL, (vec3(0.,1.,0.)*axes)*inv_size, lean_up));
}
void fragment() {
	vec4 a = texture(albedo_map, UV);
	vec3 s = texture(surface_map, UV).rgb;
	vec3 photo = pow(a.rgb, vec3(response));
	float lum = dot(photo, vec3(0.30, 0.59, 0.11));
	vec3 tinted = tint * (lum / max(dot(tint, vec3(0.30, 0.59, 0.11)), 0.01));
	ALBEDO = mix(photo, tinted, tint_amount) * COLOR.rgb * shade * brightness;
	ROUGHNESS = max(s.b, 0.6);
	SPECULAR = 0.25;
	ALPHA = a.a;
	ALPHA_SCISSOR_THRESHOLD = cut;
}
// Leaves: light wraps round the canopy, the canopy's own shadow is softened (light scatters
// through it) and leaves lit from behind glow a little.
void light() {
	float facing = dot(NORMAL, LIGHT);
	float wrap = clamp((facing + wrap_light) / (1.0 + wrap_light), 0.0, 1.0);
	float through = clamp(-facing, 0.0, 1.0) * transmit;
	float shadow = mix(shadow_floor, 1.0, ATTENUATION);
	DIFFUSE_LIGHT += LIGHT_COLOR * (wrap + through) * shadow;
}
"""

static var _meshes := {}
static var _infos := {}
static var _materials := {}
static var _textures := {}
static var _solid: Shader
static var _leaf: Shader


static func exists(name: String) -> bool:
	return ResourceLoader.exists(FOLDER + name + ".res")


static func mesh(name: String) -> Mesh:
	if not _meshes.has(name):
		var path := FOLDER + name + ".res"
		_meshes[name] = load(path) as Mesh if ResourceLoader.exists(path) else null
	return _meshes[name]


static func info(name: String) -> Dictionary:
	if not _infos.has(name):
		var path := FOLDER + name + ".json"
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_infos[name] = parsed if parsed is Dictionary else {"parts": [], "height": 1.0, "radius": 0.5}
	return _infos[name]


## One material per surface of the plant's mesh. look: {"tint": Color, "tint_amount", "sway",
## "lean_up", "brightness"}; plants that share a look share materials.
static func materials(name: String, look := {}) -> Array:
	var key := name + str(look)
	if _materials.has(key):
		return _materials[key]
	if _solid == null:
		_solid = Shader.new()
		_solid.code = SOLID_SHADER
		_leaf = Shader.new()
		_leaf.code = LEAF_SHADER
	var result := []
	var plant := info(name)
	for part: Dictionary in plant.parts:
		var material := ShaderMaterial.new()
		var leaf: bool = part.kind == "leaf"
		material.shader = _leaf if leaf else _solid
		material.set_shader_parameter("albedo_map", _texture(FOLDER + str(part.tex) + "_albedo.webp"))
		material.set_shader_parameter("surface_map", _texture(FOLDER + str(part.tex) + "_surface.webp"))
		if leaf:
			var tint: Color = look.get("tint", Color(0.5, 0.5, 0.5))
			material.set_shader_parameter("tint", Vector3(pow(tint.r, 2.2), pow(tint.g, 2.2), pow(tint.b, 2.2)))
			material.set_shader_parameter("tint_amount", float(look.get("tint_amount", 0.0)))
			material.set_shader_parameter("sway", float(look.get("sway", 0.04)))
			material.set_shader_parameter("height", float(plant.height))
			material.set_shader_parameter("response", float(look.get("response", 2.2)))
			material.set_shader_parameter("lean_up", float(look.get("lean_up", 0.0)))
			material.set_shader_parameter("brightness", float(look.get("brightness", 1.0)))
		result.append(material)
	_materials[key] = result
	return result


## The plant as one mesh with its materials baked in, for MultiMesh use.
static func mesh_with_materials(name: String, look := {}) -> Mesh:
	var key := "mm/" + name + str(look)
	if _meshes.has(key):
		return _meshes[key]
	var source := mesh(name)
	if source == null:
		return null
	var copy := source.duplicate() as ArrayMesh
	var list := materials(name, look)
	for i in mini(copy.get_surface_count(), list.size()):
		copy.surface_set_material(i, list[i])
	_meshes[key] = copy
	return copy


## Grass tufts: clumps of real grass photographed on cards (the clump images in Poly Haven's
## Grass Medium 01 texture, in pixels of its 1024 px map). A patch is a few tufts, each three leaning
## cards, about a metre across; kind is "green" or "dry" (the same clumps, dried).
const TUFTS := [Rect2(205, 769, 275, 135), Rect2(605, 774, 195, 102), Rect2(30, 892, 170, 108), Rect2(255, 912, 265, 88), Rect2(590, 882, 210, 118)]
const PATCH_VARIANTS := 6


static func grass_patch(kind: String, variant: int, look := {}) -> Mesh:
	var key := "grass/%s/%d/%s" % [kind, variant, str(look)]
	if _meshes.has(key):
		return _meshes[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + variant * 17 + (0 if kind == "green" else 500)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tufts := rng.randi_range(5, 8)
	for t in tufts:
		var rect: Rect2 = TUFTS[rng.randi() % TUFTS.size()]
		var height := rng.randf_range(0.26, 0.46) * (1.15 if kind == "dry" else 1.0)
		var width := height * rect.size.x / rect.size.y
		var at := Vector3(rng.randf_range(-0.55, 0.55), 0.0, rng.randf_range(-0.55, 0.55))
		var yaw := rng.randf() * TAU
		var uv0 := rect.position / 1024.0
		var uv1 := rect.end / 1024.0
		# Three cards round the tuft, each leaning out from its middle: from above the tuft
		# opens like a real clump instead of showing thin upright cards.
		for card in 3:
			var turn := yaw + card * TAU / 3.0
			var along := Vector3(cos(turn), 0.0, sin(turn))
			var out := Vector3(-along.z, 0.0, along.x)
			var tilt := rng.randf_range(0.45, 0.75)
			var w := width * 0.8
			var base := at + out * 0.03
			var top := Vector3.UP * height * cos(tilt) + out * height * sin(tilt)
			var corners := [base - along * w * 0.5, base + along * w * 0.5, base + along * w * 0.5 + top, base - along * w * 0.5 + top]
			var uvs := [Vector2(uv0.x, uv1.y), Vector2(uv1.x, uv1.y), Vector2(uv1.x, uv0.y), Vector2(uv0.x, uv0.y)]
			for i: int in [0, 1, 2, 0, 2, 3]:
				st.set_normal(Vector3.UP)
				st.set_uv(uvs[i])
				st.add_vertex(corners[i])
	var mesh := st.commit()
	var material := ShaderMaterial.new()
	if _leaf == null:
		materials("__none__")
	material.shader = _leaf
	material.set_shader_parameter("albedo_map", _texture(FOLDER + "tuft_" + kind + "_albedo.webp"))
	material.set_shader_parameter("surface_map", _texture(FOLDER + "tuft_surface.webp"))
	var tint: Color = look.get("tint", Color(0.5, 0.5, 0.5))
	material.set_shader_parameter("tint", Vector3(pow(tint.r, 2.2), pow(tint.g, 2.2), pow(tint.b, 2.2)))
	material.set_shader_parameter("tint_amount", float(look.get("tint_amount", 0.0)))
	material.set_shader_parameter("sway", float(look.get("sway", 0.05)))
	material.set_shader_parameter("height", 0.5)
	material.set_shader_parameter("response", float(look.get("response", 2.2)))
	material.set_shader_parameter("lean_up", float(look.get("lean_up", 0.8)))
	material.set_shader_parameter("brightness", float(look.get("brightness", 1.0)))
	material.set_shader_parameter("shadow_floor", 0.5)
	mesh.surface_set_material(0, material)
	_meshes[key] = mesh
	return mesh


static func _texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = Assets.texture(path)
	return _textures[path]
