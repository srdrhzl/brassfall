extends RefCounted

const Assets = preload("res://game/asset_io.gd")

const BindPose := preload("res://game/reference_skin.gd")
const FILES := ["woman", "lean", "heavy", "survivor"]
const LABELS := ["Infected woman","Lean infected","Heavy infected","Orange survivor"]
static var meshes := {}
static var skins := {}
static var looks := {}
static var counters := [0,0,0,0]
const Trim := preload("res://game/cast_trim.gd")
static func _look(mesh: ArrayMesh,style: int) -> Material:
	var index: int = 0 if style==3 else counters[style]%3
	counters[style]+=1
	var key := style*3+index
	if not looks.has(key):
		var source := mesh.surface_get_material(0) as StandardMaterial3D
		var mat := ShaderMaterial.new()
		# Keep the survivor's dedicated jacket and cap shading untouched.
		mat.shader=preload("res://game/cast_detail.gdshader") if style==3 else preload("res://game/zombie37.gdshader")
		mat.set_shader_parameter("base_map",source.albedo_texture)
		mat.set_shader_parameter("relief_map",source.normal_texture)
		mat.set_shader_parameter("orm",source.roughness_texture)
		mat.set_shader_parameter("style",style)
		mat.set_shader_parameter("variation",float(index)*.367)
		looks[key]=mat
	return looks[key]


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
	layer.lod_bias = 1.6 if style == 3 else 0.89
	layer.set_surface_override_material(0,_look(meshes[style],style))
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
	if style==3: Trim.attach(sk,layer.skin)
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
	# Keep masks in bind space while the skin is animated.
	var flat := PackedVector2Array()
	var depth := PackedColorArray()
	flat.resize(count)
	depth.resize(count)
	for i in count:
		var v: Vector3=data[Mesh.ARRAY_VERTEX][i]
		flat[i]=Vector2(v.x,v.y)
		depth[i]=Color(1.,1.,1.,v.z+.58)
	data[Mesh.ARRAY_TEX_UV2]=flat
	data[Mesh.ARRAY_COLOR]=depth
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

# Repack the artist's first LOD once. The compatibility renderer otherwise
# skins every vertex in the highest LOD even when most indices are unused.
static var crowd_meshes:Dictionary={}
static func crowd_mesh(style:int,settled:=false) -> ArrayMesh:
	var key:=style+(4 if settled else 0)
	if crowd_meshes.has(key):return crowd_meshes[key]
	var source:ArrayMesh=meshes[style]
	var lods:Dictionary=source.get_meta("lods",{})
	var error:=0.035 if settled else 0.015
	if not lods.has(error):return source
	var ids:PackedInt32Array=lods[error].duplicate()
	var a:=source.surface_get_arrays(0)
	var remap:=PackedInt32Array()
	remap.resize(a[Mesh.ARRAY_VERTEX].size())
	remap.fill(-1)
	var kept:=PackedInt32Array()
	for j in ids.size():
		var old:=ids[j]
		if remap[old]==-1:
			remap[old]=kept.size()
			kept.append(old)
		ids[j]=remap[old]
	for attr in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2,Mesh.ARRAY_COLOR,Mesh.ARRAY_TANGENT,Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS]:
		if a[attr]==null:continue
		var src:Variant=a[attr]
		var copy:Variant=src.duplicate()
		var count:=4 if attr in [Mesh.ARRAY_TANGENT,Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS] else 1
		copy.resize(kept.size()*count)
		for k in kept.size():
			var n:=kept[k]
			if count==1:copy[k]=src[n]
			else:
				for j in 4:copy[4*k+j]=src[4*n+j]
		a[attr]=copy
	a[Mesh.ARRAY_INDEX]=ids
	var reduced:=ArrayMesh.new()
	reduced.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	reduced.surface_set_material(0,source.surface_get_material(0))
	reduced.set_meta("lods",{})
	crowd_meshes[key]=reduced
	return reduced
