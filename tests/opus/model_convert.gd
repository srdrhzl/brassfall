extends Node
## Rebuilds game/models from Poly Haven glTF downloads (1k). Run from the test launcher with:
##   MC_SRC=<folder of <id>/<id>.gltf>  MC_DST=<game/models folder>
##   MC_JOBS="out|poly haven id|node1+node2|target triangles|texture size;..."
## Writes <out>.res (ArrayMesh, one surface, base at y = 0, centred), <out>_albedo.webp
## (rgb = diffuse x AO, a = metallic) and <out>_surface.webp (rg = GL normal, b = roughness).
## The jobs used for the shipped models are listed in reviews/OPUS.md (round 7).

func _ready() -> void:
	var src := OS.get_environment("MC_SRC")
	var dst := OS.get_environment("MC_DST")
	for job in OS.get_environment("MC_JOBS").split(";", false):
		var f := job.split("|")
		_convert(src, dst, f[0], f[1], f[2].split("+"), int(f[3]), int(f[4]))
	print("MC_DONE")
	get_tree().quit()


func _convert(src: String, dst: String, out: String, source: String, nodes: PackedStringArray, target: int, size: int) -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(src.path_join(source).path_join(source + ".gltf"), state) != OK:
		print("MC ", out, " LOAD FAILED"); return
	var scene := doc.generate_scene(state)
	add_child(scene)
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var material: BaseMaterial3D
	var source_tris := 0
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if not nodes.has(String(mi.name)):
			continue
		var xf := mi.global_transform
		for s in mi.mesh.get_surface_count():
			var st := SurfaceTool.new()
			st.create_from(mi.mesh, s)
			if (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_TANGENT]) == null:
				st.generate_tangents()
			var a := st.commit_to_arrays()
			if material == null:
				material = mi.mesh.surface_get_material(s)
			var base := positions.size()
			for p: Vector3 in a[Mesh.ARRAY_VERTEX]:
				positions.append(xf * p)
			for n: Vector3 in a[Mesh.ARRAY_NORMAL]:
				normals.append((xf.basis * n).normalized())
			var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
			for i in range(0, t.size(), 4):
				var tv := (xf.basis * Vector3(t[i], t[i + 1], t[i + 2])).normalized()
				tangents.append_array([tv.x, tv.y, tv.z, t[i + 3]])
			uvs.append_array(a[Mesh.ARRAY_TEX_UV])
			for index: int in a[Mesh.ARRAY_INDEX]:
				indices.append(base + index)
	source_tris = indices.size() / 3
	# Simplify: the coarsest level that still has at least the target triangle count.
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var chosen := indices
	if source_tris > target:
		var importer := ImporterMesh.new()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		importer.generate_lods(25.0, 60.0, [])
		for level in importer.get_surface_lod_count(0):
			var lod := importer.get_surface_lod_indices(0, level)
			if lod.size() / 3 >= target:
				chosen = lod
	# Keep only the vertices the chosen triangles use.
	var remap := {}
	var out_p := PackedVector3Array()
	var out_n := PackedVector3Array()
	var out_t := PackedFloat32Array()
	var out_uv := PackedVector2Array()
	var out_i := PackedInt32Array()
	for index in chosen:
		if not remap.has(index):
			remap[index] = out_p.size()
			out_p.append(positions[index])
			out_n.append(normals[index])
			out_t.append_array([tangents[index * 4], tangents[index * 4 + 1], tangents[index * 4 + 2], tangents[index * 4 + 3]])
			out_uv.append(uvs[index])
		out_i.append(remap[index])
	# Base on the ground, centred over the origin.
	var box := AABB(out_p[0], Vector3.ZERO)
	for p in out_p:
		box = box.expand(p)
	var shift := Vector3(-(box.position.x + box.size.x * 0.5), -box.position.y, -(box.position.z + box.size.z * 0.5))
	for i in out_p.size():
		out_p[i] += shift
	var final := []
	final.resize(Mesh.ARRAY_MAX)
	final[Mesh.ARRAY_VERTEX] = out_p
	final[Mesh.ARRAY_NORMAL] = out_n
	final[Mesh.ARRAY_TANGENT] = out_t
	final[Mesh.ARRAY_TEX_UV] = out_uv
	final[Mesh.ARRAY_INDEX] = out_i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, final)
	ResourceSaver.save(mesh, dst.path_join(out + ".res"), ResourceSaver.FLAG_COMPRESS)
	_textures(material, dst, out, size)
	print("MC %s from %s: %d -> %d tris, %d verts, size %s" % [out, source, source_tris, out_i.size() / 3, out_p.size(), box.size])
	scene.queue_free()


func _textures(material: BaseMaterial3D, dst: String, out: String, size: int) -> void:
	var diffuse := _image(material.albedo_texture, size, Color(1, 1, 1))
	var normal := _image(material.normal_texture, size, Color(0.5, 0.5, 1))
	# glTF metallic-roughness: occlusion r, roughness g, metallic b (one ORM map in Poly Haven).
	var orm := _image(material.roughness_texture if material.roughness_texture else material.metallic_texture, size, Color(1, 0.8, 0))
	var occlusion := _image(material.ao_texture, size, Color(1, 1, 1)) if material.ao_enabled and material.ao_texture else orm
	var albedo := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var surface := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var c := diffuse.get_pixel(x, y)
			var o := occlusion.get_pixel(x, y).r
			var m := orm.get_pixel(x, y)
			albedo.set_pixel(x, y, Color(c.r * o, c.g * o, c.b * o, m.b))
			var n := normal.get_pixel(x, y)
			surface.set_pixel(x, y, Color(n.r, n.g, m.g))
	albedo.save_webp(dst.path_join(out + "_albedo.webp"), true, 0.9)
	surface.save_webp(dst.path_join(out + "_surface.webp"), true, 0.92)


func _image(texture: Texture2D, size: int, fallback: Color) -> Image:
	var image: Image
	if texture != null:
		image = texture.get_image()
	if image == null:
		image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
		image.fill(fallback)
	if image.is_compressed():
		image.decompress()
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(size, size, Image.INTERPOLATE_LANCZOS)
	return image
