extends RefCounted
## Photographed ground materials from ambientCG (CC0, see game/ground/CREDITS.md).
##
## Each material is two 512 px WebP maps made from the ambientCG 1K set:
##   <name>_albedo.webp  rgb = colour x ambient occlusion, a = height
##   <name>_normal.webp  rg = OpenGL tangent normal, b = roughness
## The ground shader also needs each photo's mean linear colour (decoded with the same
## 2.2 gamma the shader uses), so it can keep the photo's
## detail while the map keeps its own palette.

const Assets := preload("res://game/asset_io.gd")
const FOLDER := "res://game/ground/"

# Decoded once per session and shared by every run.
static var _cache := {}


## [albedo, surface, mean colour] or [] when the files are missing.
static func material(name: String) -> Array:
	if _cache.has(name):
		return _cache[name]
	var albedo := Assets.texture(FOLDER + name + "_albedo.webp")
	var surface := Assets.texture(FOLDER + name + "_normal.webp")
	var result := []
	if albedo != null and surface != null:
		result = [albedo, surface, _mean(albedo.get_image())]
	_cache[name] = result
	return result


static func _mean(image: Image) -> Vector3:
	var small := image.duplicate() as Image
	if small.is_compressed():
		small.decompress()
	small.clear_mipmaps()
	small.resize(16, 16, Image.INTERPOLATE_BILINEAR)
	var sum := Vector3.ZERO
	for y in 16:
		for x in 16:
			var c := small.get_pixel(x, y)
			c = Color(pow(c.r, 2.2), pow(c.g, 2.2), pow(c.b, 2.2))
			sum += Vector3(c.r, c.g, c.b)
	return sum / 256.0
