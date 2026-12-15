extends SceneTree
## Run against a v25.1 pack or a project with its licensed cast meshes installed.
const Wardrobe := preload("res://game/wardrobe.gd")


func _initialize() -> void:
	var failed := false
	for tag in ["survivor", "heavy"]:
		var mesh := Wardrobe._load_character(tag)
		if mesh == null:
			printerr("Missing cast mesh: ", tag)
			failed = true
			continue
		var data := mesh.surface_get_arrays(0)
		var uvs: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		# With a shared atlas, every triangle must belong entirely to the
		# garment or the seam island. A mixed triangle interpolates between them.
		var seams := 0
		var mixed := 0
		for first in range(0, indices.size(), 3):
			var seam_corners := 0
			for corner in 3:
				if uvs[indices[first + corner]].x > 2.0:
					seam_corners += 1
			if seam_corners == 3:
				seams += 1
			elif seam_corners > 0:
				mixed += 1
		print(tag, " seam triangles=", seams, " mixed triangles=", mixed)
		if seams == 0 or mixed > 0:
			failed = true
	quit(1 if failed else 0)
