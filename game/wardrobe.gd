extends RefCounted

const Assets = preload("res://game/asset_io.gd")

const BindPose := preload("res://game/reference_skin.gd")
const FILES := ["woman", "lean", "heavy", "survivor"]
const LABELS := ["Infected woman","Lean infected","Heavy infected","Orange survivor"]
static var meshes := {}
static var skins := {}

static func dress(sk: Skeleton3D, style: int) -> MeshInstance3D:
	if not meshes.has(style):
		meshes[style] = _load_character(FILES[style])
		if meshes[style]==null:
			meshes.erase(style)
			return null
		skins[style] = BindPose.skin(sk,style)
	var layer := MeshInstance3D.new()
	layer.name = LABELS[style]
	layer.mesh = meshes[style]
	layer.lod_bias = 1.0 if style == 3 else 0.55
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	layer.skin = skins[style]
	# Keep anchors and attachment transforms active when replacing the mannequin.
	var rifle := sk.get_parent().find_child("Rifle",true,false)
	for part: MeshInstance3D in sk.find_children("*","MeshInstance3D",true,false):
		if rifle != null and (part == rifle or rifle.is_ancestor_of(part)):
			continue
		part.layers = 0
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.hide()
	sk.add_child(layer)
	layer.skeleton = NodePath("..")
	return layer

static func _texture(path: String) -> Texture2D:
	return Assets.texture(path)

# Corrected maps in game/cast_fix replace the ones in the art pack (see cast_fix/CREDITS.md).
static func _map(tag: String, kind: String) -> Texture2D:
	var fixed := "res://game/cast_fix/"+tag+kind+".webp"
	if FileAccess.file_exists(fixed):
		var texture := _texture(fixed)
		if texture != null: return texture
	return _texture("res://game/art/cast/"+tag+kind+".jpg")

static func _vectors(file: FileAccess, count: int, dimensions: int) -> Variant:
	var header := var_to_bytes(PackedVector3Array()) if dimensions == 3 else var_to_bytes(PackedVector2Array())
	header.encode_u32(4,count)
	header.append_array(file.get_buffer(count*dimensions*4))
	return bytes_to_var(header)

static func _load_character(tag: String) -> ArrayMesh:
	var path := "res://game/art/cast/"+tag
	var file := FileAccess.open(path+".bin",FileAccess.READ)
	if file==null or file.get_length()<8: return null
	var count := file.get_32()
	var indices := file.get_32()
	if count<=0 or file.get_length()<8+count*64+indices*4+12: return null
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _vectors(file,count,3)
	data[Mesh.ARRAY_NORMAL] = _vectors(file,count,3)
	data[Mesh.ARRAY_TEX_UV] = _vectors(file,count,2)
	data[Mesh.ARRAY_BONES] = file.get_buffer(count*16).to_int32_array()
	data[Mesh.ARRAY_WEIGHTS] = file.get_buffer(count*16).to_float32_array()
	data[Mesh.ARRAY_INDEX] = file.get_buffer(indices*4).to_int32_array()
	var lods := {}
	for error: float in [0.015,0.035,0.065]:
		lods[error] = file.get_buffer(file.get_32()*4).to_int32_array()
	data[Mesh.ARRAY_TANGENT] = FileAccess.get_file_as_bytes(path+".tan").to_float32_array()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],lods)
	# Split halves rebuild this surface and reuse the same detail levels.
	mesh.set_meta("lods",lods)
	var material := StandardMaterial3D.new()
	material.albedo_texture = _map(tag,"_color")
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	material.normal_enabled = true
	material.normal_texture = _map(tag,"_normal")
	material.roughness_texture = _texture(path+"_orm.jpg")
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mesh.surface_set_material(0,material)
	return mesh
