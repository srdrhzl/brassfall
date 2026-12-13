extends Node
## Poly Haven plant glTF -> game/plants format (see game/plant_kit.gd).
## PB_JOBS: path to a JSON list of jobs; PB_SRC: folder holding the Poly Haven downloads; PB_DST: output folder; PB_PREVIEW: folder for preview PNGs.
## Job: {"out": name, "gltf": path, "height": metres (0 keeps the scan's size), "turn": degrees about Y,
##       "parts": {material name: {"mode": "solid"|"cluster"|"cards", "tex": suffix, "size": px,
##                 "tris": target (solid), "voxel": m (cluster), "keep": fraction (cards), "alpha": png}}}
## Output: <out>.res (one surface per part, in the order the parts are listed), <out>.json (part
## list: texture name and kind), and per part <out>_<tex>_albedo.webp (rgb = colour x AO, a = alpha)
## and <out>_<tex>_surface.webp (rg = OpenGL normal, b = roughness).

var stage: Node3D

func _ready() -> void:
	# "{src}" in a job file stands for the folder the Poly Haven downloads are in (PB_SRC).
	var jobs: Array = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("PB_JOBS")).replace("{src}", OS.get_environment("PB_SRC")))
	for job: Dictionary in jobs:
		await _bake(job)
	print("PB_DONE")
	get_tree().quit()


class Part:
	var name: String
	var spec: Dictionary
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var material: BaseMaterial3D


func _bake(job: Dictionary) -> void:
	var dst := OS.get_environment("PB_DST")
	var out: String = job.out
	var path: String = job.gltf
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	var scene := doc.generate_scene(state) as Node3D
	if scene == null:
		print("PB ", out, " LOAD FAILED ", err)
		return
	add_child(scene)
	var all_mi := scene.find_children("*", "MeshInstance3D", true, false)
	if bool(job.get("split", false)):
		# Every node of the glTF (each grass clump) becomes its own variant: <out>_<n>, sharing
		# one set of textures named after <out>.
		for i in all_mi.size():
			await _bake_set(job, "%s_%d" % [out, i], out, [all_mi[i]], dst, i == 0)
	else:
		await _bake_set(job, out, out, all_mi, dst, true)
	scene.queue_free()


func _bake_set(job: Dictionary, out: String, tex_base: String, mesh_nodes: Array, dst: String, write_textures: bool) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(float(job.get("turn", 0.0))))
	var parts := {}
	var specs: Dictionary = job.parts
	for key: String in specs:
		var p := Part.new()
		p.name = key
		p.spec = specs[key]
		parts[key] = p
	for mi: MeshInstance3D in mesh_nodes:
		var xf := Transform3D(turn, Vector3.ZERO) * mi.global_transform
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			var mname := m.resource_name if m != null else ""
			if not parts.has(mname):
				print("PB ", out, " skipping material ", mname)
				continue
			var p: Part = parts[mname]
			if p.material == null and m is BaseMaterial3D:
				p.material = m
			var st := SurfaceTool.new()
			st.create_from(mi.mesh, s)
			var raw := mi.mesh.surface_get_arrays(s)
			if raw[Mesh.ARRAY_TANGENT] == null:
				st.generate_tangents()
			var a := st.commit_to_arrays()
			var base := p.positions.size()
			for v: Vector3 in a[Mesh.ARRAY_VERTEX]:
				p.positions.append(xf * v)
			for n: Vector3 in a[Mesh.ARRAY_NORMAL]:
				p.normals.append((xf.basis * n).normalized())
			var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
			for i in range(0, t.size(), 4):
				var tv := (xf.basis * Vector3(t[i], t[i + 1], t[i + 2])).normalized()
				p.tangents.append_array([tv.x, tv.y, tv.z, t[i + 3]])
			p.uvs.append_array(a[Mesh.ARRAY_TEX_UV])
			if a[Mesh.ARRAY_INDEX] == null:
				for i in (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
					p.indices.append(base + i)
			else:
				for index: int in a[Mesh.ARRAY_INDEX]:
					p.indices.append(base + index)
	# Whole-plant bounds: base at y = 0, centred on the trunk (the bounds of the solid parts,
	# or of everything when there are none), scaled to the wanted height.
	var all := AABB()
	var first := true
	for p: Part in parts.values():
		for v in p.positions:
			if first:
				all = AABB(v, Vector3.ZERO)
				first = false
			else:
				all = all.expand(v)
	var foot := Vector3(all.get_center().x, all.position.y, all.get_center().z)
	# The trunk's foot: mean of the solid vertices in the lowest 15 cm.
	var low_sum := Vector3.ZERO
	var low_n := 0
	for p: Part in parts.values():
		if p.spec.mode != "solid":
			continue
		for v in p.positions:
			if v.y < all.position.y + 0.15:
				low_sum += v
				low_n += 1
	if low_n > 0:
		foot = Vector3(low_sum.x / low_n, all.position.y, low_sum.z / low_n)
	var k := float(job.get("height", 0.0)) / all.size.y if float(job.get("height", 0.0)) > 0.0 else 1.0
	for p: Part in parts.values():
		for i in p.positions.size():
			p.positions[i] = (p.positions[i] - foot) * k
	var mesh := ArrayMesh.new()
	var info := []
	var report := []
	for key: String in specs:
		var p: Part = parts[key]
		if p.indices.is_empty():
			continue
		var tex: String = tex_base + "_" + str(p.spec.tex)
		var arrays: Array
		match str(p.spec.mode):
			"solid":
				arrays = _reduce(p, int(p.spec.get("tris", 3000)))
				if write_textures: _textures(p, dst, tex, false)
			"cards":
				arrays = _thin(p, float(p.spec.get("keep", 1.0)), float(p.spec.get("widen", 1.0)))
				if write_textures: _textures(p, dst, tex, true)
			"cluster":
				arrays = await _cluster(p, float(p.spec.get("voxel", 0.4)), dst, tex, 1.0)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		info.append({"tex": tex, "kind": "solid" if p.spec.mode == "solid" else "leaf"})
		report.append("%s %s %d->%d" % [key, p.spec.mode, p.indices.size() / 3, (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3])
	ResourceSaver.save(mesh, dst.path_join(out + ".res"), ResourceSaver.FLAG_COMPRESS)
	var bounds := mesh.get_aabb()
	var file := FileAccess.open(dst.path_join(out + ".json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"parts": info, "height": bounds.size.y, "radius": maxf(bounds.size.x, bounds.size.z) * 0.5}, "\t"))
	file.close()
	print("PB %s scale=%.3f size=%s %s" % [out, k, bounds.size, report])


func _arrays(p: Part, chosen: PackedInt32Array) -> Array:
	var remap := {}
	var op := PackedVector3Array(); var on := PackedVector3Array(); var ot := PackedFloat32Array(); var ou := PackedVector2Array(); var oi := PackedInt32Array()
	for index in chosen:
		if not remap.has(index):
			remap[index] = op.size()
			op.append(p.positions[index]); on.append(p.normals[index])
			ot.append_array([p.tangents[index * 4], p.tangents[index * 4 + 1], p.tangents[index * 4 + 2], p.tangents[index * 4 + 3]])
			ou.append(p.uvs[index])
		oi.append(remap[index])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = op; a[Mesh.ARRAY_NORMAL] = on; a[Mesh.ARRAY_TANGENT] = ot; a[Mesh.ARRAY_TEX_UV] = ou; a[Mesh.ARRAY_INDEX] = oi
	return a


func _reduce(p: Part, target: int) -> Array:
	var chosen := p.indices
	if p.indices.size() / 3 > target:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = p.positions; arrays[Mesh.ARRAY_NORMAL] = p.normals
		arrays[Mesh.ARRAY_TANGENT] = p.tangents; arrays[Mesh.ARRAY_TEX_UV] = p.uvs; arrays[Mesh.ARRAY_INDEX] = p.indices
		var importer := ImporterMesh.new()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		importer.generate_lods(25.0, 60.0, [])
		for level in importer.get_surface_lod_count(0):
			var lod := importer.get_surface_lod_indices(0, level)
			if lod.size() / 3 >= target:
				chosen = lod
	return _arrays(p, chosen)


# Grass and shrubs: each blade or leaf card is a connected piece; keep a share of them, widened
# about their own middle so the clump keeps its cover.
func _thin(p: Part, keep: float, widen: float) -> Array:
	var parent := PackedInt32Array()
	parent.resize(p.positions.size())
	for i in parent.size():
		parent[i] = i
	# Vertices at the same spot belong together even when the UV seam splits them.
	var spot := {}
	for i in p.positions.size():
		var key := Vector3i((p.positions[i] * 2000.0).round())
		if spot.has(key):
			_union(parent, i, spot[key])
		else:
			spot[key] = i
	for t in range(0, p.indices.size(), 3):
		_union(parent, p.indices[t], p.indices[t + 1])
		_union(parent, p.indices[t], p.indices[t + 2])
	var groups := {}
	for t in range(0, p.indices.size(), 3):
		var root := _find(parent, p.indices[t])
		var list: PackedInt32Array = groups.get(root, PackedInt32Array())
		list.append_array([p.indices[t], p.indices[t + 1], p.indices[t + 2]])
		groups[root] = list
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var chosen := PackedInt32Array()
	var moved := {}
	for root in groups:
		if rng.randf() > keep:
			continue
		var tri: PackedInt32Array = groups[root]
		chosen.append_array(tri)
		if widen != 1.0:
			var middle := Vector3.ZERO
			var seen := {}
			for index in tri:
				if not seen.has(index):
					seen[index] = true
					middle += p.positions[index]
			middle /= seen.size()
			for index in seen:
				if not moved.has(index):
					moved[index] = true
					var off := p.positions[index] - middle
					p.positions[index] = middle + Vector3(off.x * widen, off.y, off.z * widen)
	print("PB   cards: %d pieces, kept %d tris" % [groups.size(), chosen.size() / 3])
	return _arrays(p, chosen)


func _find(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


func _union(parent: PackedInt32Array, a: int, b: int) -> void:
	var ra := _find(parent, a)
	var rb := _find(parent, b)
	if ra != rb:
		parent[ra] = rb


func _load(path: String, size: int, fallback: Color) -> Image:
	var image: Image
	if path != "" and FileAccess.file_exists(path):
		image = Image.load_from_file(path)
	if image == null:
		image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
		image.fill(fallback)
	if image.is_compressed():
		image.decompress()
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(size, size, Image.INTERPOLATE_LANCZOS)
	return image


# The material's textures by Poly Haven's file naming: <base>_diff, _arm (AO, rough, metal), _nor_gl.
func _texture_paths(p: Part) -> Dictionary:
	var diff := ""
	if p.material != null and p.material.albedo_texture != null:
		diff = p.material.albedo_texture.resource_path
	var found := {}
	var stem: String = p.spec.get("stem", "")
	if stem != "":
		found["diff"] = stem + "_diff_1k.jpg"
		found["arm"] = stem + "_arm_1k.jpg"
		found["nor"] = stem + "_nor_gl_1k.jpg"
	found["alpha"] = str(p.spec.get("alpha", ""))
	if p.spec.has("diff"):
		found["diff"] = str(p.spec.diff)
	return found


func _textures(p: Part, dst: String, tex: String, cut: bool) -> void:
	var size := int(p.spec.get("size", 512))
	var paths := _texture_paths(p)
	var color := _load(paths.get("diff", ""), size, Color(0.4, 0.4, 0.4))
	var arm := _load(paths.get("arm", ""), size, Color(1, 0.8, 0))
	var normal := _load(paths.get("nor", ""), size, Color(0.5, 0.5, 1))
	var alpha := _load(paths.get("alpha", ""), size, Color(1, 1, 1)) if cut else null
	var albedo := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var surface := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var c := color.get_pixel(x, y)
			var m := arm.get_pixel(x, y)
			var o := lerpf(1.0, m.r, 0.8)
			albedo.set_pixel(x, y, Color(c.r * o, c.g * o, c.b * o, alpha.get_pixel(x, y).r if alpha != null else 1.0))
			var n := normal.get_pixel(x, y)
			surface.set_pixel(x, y, Color(n.r, n.g, m.g))
	if cut:
		_bleed(albedo)
	albedo.save_webp(dst.path_join(tex + "_albedo.webp"), true, 0.9)
	surface.save_webp(dst.path_join(tex + "_surface.webp"), true, 0.9)


# Colour under cut-out texels is taken from the nearest kept texel, so mipmaps do not pull a
# dark or white fringe into the leaf edges.
func _bleed(image: Image) -> void:
	var w := image.get_width()
	var h := image.get_height()
	for pass_i in 6:
		var copy := image.duplicate() as Image
		for y in h:
			for x in w:
				if copy.get_pixel(x, y).a >= 0.5:
					continue
				var sum := Color(0, 0, 0, 0)
				var n := 0
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q := Vector2i(x, y) + d * (1 << pass_i)
					if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h:
						continue
					var c := copy.get_pixel(q.x, q.y)
					if c.a >= 0.5 or c.a == 0.01:
						sum += c
						n += 1
				if n > 0:
					var a := image.get_pixel(x, y).a
					var c := sum / n
					image.set_pixel(x, y, Color(c.r, c.g, c.b, a if a > 0.02 else 0.01))


# Leaves: the canopy becomes cards. The real leaves are rendered into four tiles (two from above,
# two from the side) of one atlas; every voxel that holds leaves gets two crossed cards showing a
# tile, with normals pointing out of the canopy so it shades as one rounded mass.
func _cluster(p: Part, voxel: float, dst: String, tex: String, k: float) -> Array:
	var size := int(p.spec.get("size", 1024))
	var paths := _texture_paths(p)
	var color := _load(paths.get("diff", ""), 1024, Color(0.3, 0.4, 0.2))
	var alpha := _load(paths.get("alpha", ""), 1024, Color(1, 1, 1))
	for y in 1024:
		for x in 1024:
			var c := color.get_pixel(x, y)
			color.set_pixel(x, y, Color(c.r, c.g, c.b, alpha.get_pixel(x, y).r))
	color.generate_mipmaps()
	var leaf_tex := ImageTexture.create_from_image(color)
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	leaf_mat.albedo_texture = leaf_tex
	leaf_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	leaf_mat.alpha_scissor_threshold = 0.5
	leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var full := _arrays(p, p.indices)
	var leaves := ArrayMesh.new()
	leaves.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, full)
	# Occupancy.
	var counts := {}
	var box := AABB(p.positions[p.indices[0]], Vector3.ZERO)
	for t in range(0, p.indices.size(), 3):
		var c := (p.positions[p.indices[t]] + p.positions[p.indices[t + 1]] + p.positions[p.indices[t + 2]]) / 3.0
		box = box.expand(c)
		var cell := Vector3i((c / voxel).floor())
		counts[cell] = int(counts.get(cell, 0)) + 1
	var centre := box.get_center()
	var cells := counts.keys()
	cells.sort_custom(func(a, b): return counts[a] > counts[b])
	var threshold: int = counts[cells[mini(cells.size() - 1, int(cells.size() * 0.85))]]
	# Atlas: the densest blocks near the top for the top tiles, near the rim for the side tiles.
	var block := voxel * 2.6
	var atlas := Image.create(size, size, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	var view := SubViewport.new()
	view.size = Vector2i(size / 2, size / 2)
	view.transparent_bg = true
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var holder := MeshInstance3D.new()
	holder.mesh = leaves
	holder.material_override = leaf_mat
	view.add_child(holder)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = block
	view.add_child(cam)
	var top_cells := cells.slice(0, 60).filter(func(c): return (Vector3(c) + Vector3.ONE * 0.5).y * voxel > centre.y)
	var side_cells := cells.slice(0, 120).filter(func(c): return Vector2((Vector3(c).x + 0.5) * voxel - centre.x, (Vector3(c).z + 0.5) * voxel - centre.z).length() > box.size.x * 0.25)
	if top_cells.size() < 2: top_cells = cells.slice(0, 2)
	if side_cells.size() < 2: side_cells = cells.slice(2, 4)
	var picks := [[top_cells[0], Vector3.UP], [top_cells[top_cells.size() / 2], Vector3.UP], [side_cells[0], Vector3.ZERO], [side_cells[side_cells.size() / 2], Vector3.ZERO]]
	for i in 4:
		var cell: Vector3i = picks[i][0]
		var at := (Vector3(cell) + Vector3.ONE * 0.5) * voxel
		var dir: Vector3 = picks[i][1]
		if dir == Vector3.ZERO:
			dir = Vector3(at.x - centre.x, 0, at.z - centre.z).normalized()
		# Only the leaves inside a ball around the block: the tile is a round cluster whose edge
		# is made of whole leaves.
		var ball := PackedInt32Array()
		var reach := block * 0.5
		for t in range(0, p.indices.size(), 3):
			var c := (p.positions[p.indices[t]] + p.positions[p.indices[t + 1]] + p.positions[p.indices[t + 2]]) / 3.0
			if c.distance_to(at) < reach:
				ball.append_array([p.indices[t], p.indices[t + 1], p.indices[t + 2]])
		var tile_mesh := ArrayMesh.new()
		tile_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays(p, ball))
		holder.mesh = tile_mesh
		var dist := block * 4.0
		cam.near = dist - block
		cam.far = dist + block
		cam.look_at_from_position(at + dir * dist, at, Vector3.FORWARD if dir == Vector3.UP else Vector3.UP)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var shot := view.get_texture().get_image()
		shot.convert(Image.FORMAT_RGBA8)
		atlas.blit_rect(shot, Rect2i(Vector2i.ZERO, shot.get_size()), Vector2i((i % 2) * size / 2, (i / 2) * size / 2))
	view.queue_free()
	var coverage := 0
	for y in range(0, size, 4):
		for x in range(0, size, 4):
			if atlas.get_pixel(x, y).a > 0.5:
				coverage += 1
	print("PB   atlas coverage %.0f%%" % (100.0 * coverage / float(size * size / 16)))
	_bleed(atlas)
	atlas.save_webp(dst.path_join(tex + "_albedo.webp"), true, 0.9)
	var flat := Image.create(size / 4, size / 4, false, Image.FORMAT_RGB8)
	flat.fill(Color(0.5, 0.5, 0.75))
	flat.save_webp(dst.path_join(tex + "_surface.webp"), true, 0.9)
	atlas.save_png(OS.get_environment("PB_PREVIEW").path_join(tex + "_atlas.png"))
	# Cards.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var op := PackedVector3Array(); var on := PackedVector3Array(); var ot := PackedFloat32Array(); var ou := PackedVector2Array(); var oi := PackedInt32Array()
	var half := voxel * k * 1.05
	var shape := Vector3(box.size.x, box.size.y * 1.3, box.size.z) * 0.5
	for cell: Vector3i in cells:
		if counts[cell] < maxi(2, threshold / 3):
			continue
		var at := (Vector3(cell) + Vector3.ONE * 0.5) * voxel
		var out_n := ((at - centre) / shape).normalized()
		for layer in 2:
			var normal: Vector3
			if layer == 0:
				normal = (out_n + Vector3.UP * 0.6 + Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4))).normalized()
			else:
				normal = Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.6), rng.randf_range(-1, 1)).normalized()
			var side := normal.cross(Vector3.UP if absf(normal.y) < 0.95 else Vector3.RIGHT).normalized()
			side = side.rotated(normal, rng.randf() * TAU)
			var up := side.cross(normal).normalized()
			var tile := rng.randi() % 4
			if absf(normal.y) > 0.6 and tile >= 2:
				tile -= 2
			var uv0 := Vector2((tile % 2) * 0.5, (tile / 2) * 0.5)
			var base := op.size()
			var s := half * rng.randf_range(0.9, 1.25)
			var jitter := Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3)) * voxel * k
			var c := at * k + jitter
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				op.append(c + side * corner.x * s + up * corner.y * s)
				on.append((out_n * 0.75 + normal * 0.25).normalized())
				ot.append_array([side.x, side.y, side.z, 1.0])
				ou.append(uv0 + Vector2((corner.x + 1.0) * 0.25, (1.0 - corner.y) * 0.25))
			oi.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = op; a[Mesh.ARRAY_NORMAL] = on; a[Mesh.ARRAY_TANGENT] = ot; a[Mesh.ARRAY_TEX_UV] = ou; a[Mesh.ARRAY_INDEX] = oi
	return a
