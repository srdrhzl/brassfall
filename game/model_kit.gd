extends RefCounted
## Scanned props from Poly Haven (CC0, see game/models/CREDITS.md).
##
## Each model is three files made from the Poly Haven 1k glTF, reduced to 700-2600 triangles:
##   <name>.res            ArrayMesh, one surface, real size in metres, base at y = 0, centred
##   <name>_albedo.webp    rgb = diffuse x ambient occlusion, a = metallic
##   <name>_surface.webp   rg = OpenGL tangent normal, b = roughness
## One material per model and tint mode is shared by every prop and MultiMesh that uses it.

const Assets := preload("res://game/asset_io.gd")
const FOLDER := "res://game/models/"

const SHADER := """
shader_type spatial;
uniform sampler2D albedo_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_map : filter_linear_mipmap_anisotropic, repeat_enable;
// 0 shows the scan as photographed. Above 0 the instance colour recolours it while the scan
// keeps its detail: rocks take each map's stone colour, stumps are charred in the ash forest.
uniform float tint = 0.0;
uniform vec3 mean = vec3(0.3);
uniform float wet = 0.0;
void fragment() {
	vec4 a = texture(albedo_map, UV);
	vec3 s = texture(surface_map, UV).rgb;
	// Read raw: the compatibility renderer does not linearise run-time loaded textures.
	vec3 photo = pow(a.rgb, vec3(2.2));
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	vec3 colour = mix(photo, photo / max(mean, vec3(0.02)) * paint, tint);
	float rough = s.b;
	if (wet > 0.0) {
		colour *= mix(1.0, 0.7, wet);
		rough = mix(rough, rough * 0.45, wet);
	}
	ALBEDO = colour;
	METALLIC = a.a;
	ROUGHNESS = rough;
	NORMAL_MAP = vec3(s.rg, 1.0);
}
"""

static var _meshes := {}
static var _materials := {}
static var _textures := {}
static var _means := {}
static var _shader: Shader
# Filled by worker threads in warm(): one slot per file, so no locking is needed.
static var _decoded: Array[Image] = []
static var _decode_paths: PackedStringArray = []


## Decodes the textures of the given models on all cores at once: a WebP decode is
## about 8 ms, so doing them one by one would add half a second to a map start.
static func warm(names: Array) -> void:
	_decode_paths = PackedStringArray()
	for name: String in names:
		for part: String in ["_albedo.webp", "_surface.webp"]:
			var path := FOLDER + name + part
			if not _textures.has(path) and FileAccess.file_exists(path):
				_decode_paths.append(path)
	if _decode_paths.is_empty():
		return
	_decoded.resize(_decode_paths.size())
	var task := WorkerThreadPool.add_group_task(_decode, _decode_paths.size(), -1, true, "model textures")
	WorkerThreadPool.wait_for_group_task_completion(task)
	for i in _decode_paths.size():
		var image := _decoded[i]
		if image != null:
			_textures[_decode_paths[i]] = ImageTexture.create_from_image(image)
			if _decode_paths[i].ends_with("_albedo.webp"):
				_means[_decode_paths[i]] = _mean(image)
	_decoded.clear()
	for name: String in names:
		mesh(name)


static func _decode(index: int) -> void:
	var image := Image.new()
	if image.load(_decode_paths[index]) == OK:
		image.generate_mipmaps()
		_decoded[index] = image


static func _texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = Assets.texture(path)
	return _textures[path]


## The model's mesh, or null when its files are missing.
static func mesh(name: String) -> Mesh:
	if not _meshes.has(name):
		var path := FOLDER + name + ".res"
		_meshes[name] = load(path) as Mesh if ResourceLoader.exists(path) else null
	return _meshes[name]


## Real size of the model in metres.
static func size(name: String) -> Vector3:
	var model := mesh(name)
	return model.get_aabb().size if model else Vector3.ONE


static func material(name: String, tint := 0.0, wet := 0.0) -> ShaderMaterial:
	var key := "%s/%.2f/%.2f" % [name, tint, wet]
	if _materials.has(key):
		return _materials[key]
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var albedo := _texture(FOLDER + name + "_albedo.webp")
	var surface := _texture(FOLDER + name + "_surface.webp")
	var result := ShaderMaterial.new()
	result.shader = _shader
	result.set_shader_parameter("albedo_map", albedo)
	result.set_shader_parameter("surface_map", surface)
	result.set_shader_parameter("tint", tint)
	result.set_shader_parameter("wet", wet)
	if albedo != null and tint > 0.0:
		var path := FOLDER + name + "_albedo.webp"
		if not _means.has(path):
			_means[path] = _mean(albedo.get_image())
		result.set_shader_parameter("mean", _means[path])
	_materials[key] = result
	return result


static func _mean(image: Image) -> Vector3:
	# The smallest useful mip level is already an average; read that instead of resizing.
	var small := image.duplicate() as Image
	if small.is_compressed():
		small.decompress()
	if small.has_mipmaps():
		var level := maxi(small.get_mipmap_count() - 4, 0)
		var start := small.get_mipmap_offset(level)
		var side := maxi(small.get_width() >> level, 1)
		var data := small.get_data().slice(start, start + side * side * (4 if small.get_format() == Image.FORMAT_RGBA8 else 3))
		small = Image.create_from_data(side, side, false, small.get_format(), data)
	small.convert(Image.FORMAT_RGBA8)
	small.resize(16, 16, Image.INTERPOLATE_BILINEAR)
	var sum := Vector3.ZERO
	for y in 16:
		for x in 16:
			var c := small.get_pixel(x, y)
			sum += Vector3(pow(c.r, 2.2), pow(c.g, 2.2), pow(c.b, 2.2))
	return sum / 256.0
