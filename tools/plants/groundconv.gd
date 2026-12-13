extends Node
## Poly Haven 2k ground sets (tex/<id>/Diffuse, AO, Displacement, nor_gl, Rough) -> game/ground
## maps at GC_SIZE px: <id>_albedo.webp (rgb = colour x AO, a = height), <id>_normal.webp
## (rg = normal, b = roughness). GC_GRASS: "<diff>|<dry diff>|<alpha>|<arm>|<dst folder>" packs the
## grass card texture (rgb = colour x AO, a = cut-out) for game/plants.

func _ready() -> void:
	var src := OS.get_environment("GC_SRC")
	var dst := OS.get_environment("GC_DST")
	var size := int(OS.get_environment("GC_SIZE"))
	for name in OS.get_environment("GC_LIST").split(",", false):
		var base := src.path_join(name)
		var color := _load(base.path_join("Diffuse.jpg"), size)
		var ao := _load(base.path_join("AO.jpg"), size)
		var height := _load(base.path_join("Displacement.jpg"), size)
		var normal := _load(base.path_join("nor_gl.jpg"), size)
		var rough := _load(base.path_join("Rough.jpg"), size)
		var albedo := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var packed := Image.create(size, size, false, Image.FORMAT_RGB8)
		for y in size:
			for x in size:
				var c := color.get_pixel(x, y)
				var o := ao.get_pixel(x, y).r
				albedo.set_pixel(x, y, Color(c.r * o, c.g * o, c.b * o, height.get_pixel(x, y).r))
				var n := normal.get_pixel(x, y)
				packed.set_pixel(x, y, Color(n.r, n.g, rough.get_pixel(x, y).r))
		albedo.save_webp(dst.path_join(name + "_albedo.webp"), true, 0.9)
		packed.save_webp(dst.path_join(name + "_normal.webp"), true, 0.9)
		print("GC2 ", name)
	var grass := OS.get_environment("GC_GRASS").split("|", false)
	if grass.size() == 5:
		var arm := _load(grass[3], 1024)
		var alpha := _load(grass[2], 1024)
		for i in 2:
			var color := _load(grass[i], 1024)
			var out := Image.create(1024, 1024, false, Image.FORMAT_RGBA8)
			for y in 1024:
				for x in 1024:
					var c := color.get_pixel(x, y)
					var o := lerpf(1.0, arm.get_pixel(x, y).r, 0.7)
					out.set_pixel(x, y, Color(c.r * o, c.g * o, c.b * o, alpha.get_pixel(x, y).r))
			_bleed(out)
			out.save_webp(grass[4].path_join(["tuft_green", "tuft_dry"][i] + "_albedo.webp"), true, 0.9)
		var flat := Image.create(64, 64, false, Image.FORMAT_RGB8)
		flat.fill(Color(0.5, 0.5, 0.85))
		flat.save_webp(grass[4].path_join("tuft_surface.webp"), true, 0.9)
		print("GC2 grass")
	print("GC2_DONE")
	get_tree().quit()


func _load(path: String, size: int) -> Image:
	var image := Image.load_from_file(path)
	if image.is_compressed():
		image.decompress()
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(size, size, Image.INTERPOLATE_LANCZOS)
	return image


func _bleed(image: Image) -> void:
	var w := image.get_width()
	for pass_i in 5:
		var copy := image.duplicate() as Image
		for y in w:
			for x in w:
				if copy.get_pixel(x, y).a >= 0.5:
					continue
				var sum := Color(0, 0, 0, 0)
				var n := 0
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q := Vector2i(x, y) + d * (1 << pass_i)
					if q.x < 0 or q.y < 0 or q.x >= w or q.y >= w:
						continue
					var c := copy.get_pixel(q.x, q.y)
					if c.a >= 0.5 or is_equal_approx(c.a, 0.01):
						sum += c
						n += 1
				if n > 0:
					var c := sum / n
					var a := image.get_pixel(x, y).a
					image.set_pixel(x, y, Color(c.r, c.g, c.b, a if a > 0.02 else 0.01))
