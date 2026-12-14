extends RefCounted
## Fixed seed and separate random stream. Ground details never alter wave RNG.
const Plants := preload("res://game/plant_kit.gd")
const Models := preload("res://game/model_kit.gd")
const Photos := preload("res://game/ground_photos.gd")
const FOLIAGE := {"tint": Color("526348"), "tint_amount": 0.81, "response": 1.08, "brightness": 0.96, "sway": 0.075}
const UNDERSTORY := {"tint": Color("657847"), "tint_amount": 0.76, "response": 1.06, "brightness": 1.0, "sway": 0.025}
const GRASS := {"tint": Color("839c58"), "tint_amount": 0.88, "response": 1.08, "brightness": 1.17, "sway": 0.03, "lean_up": 0.78}
var rng := RandomNumberGenerator.new()
var groups := {}
var canopy := FastNoiseLite.new()
var density := 1.0
static var terrain: Mesh
static var blossom: Mesh
static var meadow_cache := {}


func plant(root: Node3D, quality: int) -> void:
	var meadow := Node3D.new()
	meadow.name = "Understory"
	root.add_child(meadow)
	_floor(meadow)
	if not meadow_cache.has(quality):
		density = [0.34, 0.76, 1.0][clampi(quality, 0, 2)]
		canopy.seed = 2121
		canopy.frequency = 0.19
		canopy.fractal_octaves = 3
		rng.seed = 734002
		_woodland()
		_rocks()
		_grasses()
		_flowers()
		meadow_cache[quality] = _batches()
	for batch: Array in meadow_cache[quality]:
		var node := MultiMeshInstance3D.new()
		node.multimesh = batch[0]
		if batch[1] != null:
			node.material_override = batch[1]
		if not batch[2]:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		meadow.add_child(node)


func _floor(root: Node3D) -> void:
	if terrain == null:
		var shader := ShaderMaterial.new()
		shader.shader = preload("res://game/grove_floor.gdshader")
		for pair in [["blades", "grass004"], ["soil", "ground088"], ["litter", "ground042"]]:
			var maps := Photos.material(pair[1])
			if not maps.is_empty():
				shader.set_shader_parameter(pair[0], maps[0])
				if pair[0] != "litter":
					shader.set_shader_parameter(pair[0] + "_n", maps[1])
		var plane := PlaneMesh.new()
		plane.size = Vector2(210, 148)
		plane.subdivide_depth = 2
		plane.subdivide_width = 3
		plane.material = shader
		terrain = plane
	var tile := MeshInstance3D.new()
	tile.name = "PilgrimTrail"
	tile.mesh = terrain
	root.add_child(tile)


func _add(key: String, at: Vector3, scale: Vector3, tint := Color.WHITE, tilt := Vector2.ZERO) -> void:
	# The tunnel is completely sheltered. Let the verge stop at the door.
	if at.z < -4.54 and absf(at.x - 11.0) < 3.25 and at.z > -13.5 and not key.begins_with("olive"):
		return
	var light := smoothstep(-0.38, 0.40, canopy.get_noise_2d(at.x,at.z))
	var exposure := lerpf(0.50, 1.08, light)
	if key.begins_with("olive") or key.begins_with("bush"):
		exposure *= 0.81
	if key == "blossom":
		exposure = lerpf(.72, .98, light)
	tint = Color(tint.r*exposure, tint.g*exposure, tint.b*exposure, 1.0)
	# Cull whole bands beyond the camera instead of drawing the full valley.
	key += ":" + str(floori((at.x + 9.0) / 18.0))
	if not groups.has(key):
		groups[key] = []
	var b := Basis.from_euler(Vector3(tilt.x, rng.randf_range(0, TAU), tilt.y))
	groups[key].append([Transform3D(b.scaled_local(scale), at), tint])


func _batches() -> Array:
	var out := []
	for band: String in groups:
		var key := band.get_slice(":", 0)
		var geom: Mesh
		var mat: Material
		var shadow := true
		if key.begins_with("rock"):
			geom = Models.mesh(key)
			mat = _mossy_rock(key)
			shadow = false
		elif key.begins_with("grass"):
			geom = Plants.grass_patch("green", int(key.right(1)), GRASS)
			shadow = false
		elif key == "blossom":
			geom = _flower_mesh()
			shadow = false
		else:
			geom = Plants.mesh_with_materials(key, FOLIAGE if key.begins_with("olive") else UNDERSTORY)
		if geom == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = geom
		var list: Array = groups[band]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			mm.set_instance_color(i, list[i][1])
		out.append([mm, mat, shadow])
	return out


func _tree(x: float, z: float, h: float, value := 0.74) -> void:
	var kind: String = ["olive_a", "olive_b", "olive_c"][rng.randi_range(0,2)]
	var s := h / float(Plants.info(kind).height)
	_add(kind, Vector3(x, -0.3, z), Vector3(s, s * 1.17, s), Color(value, value, value), Vector2(rng.randf_range(-0.1,0.1),rng.randf_range(-0.16,0.16)))


func _shrub(x: float, z: float, h: float) -> void:
	var kind := "bush_%d" % rng.randi_range(0, 4) if rng.randf() < 0.72 else "shrub_%d" % rng.randi_range(0, 3)
	var s := h / float(Plants.info(kind).height)
	var v := rng.randf_range(0.55, 1.0)
	_add(kind, Vector3(x, -0.04, z), Vector3(s*1.22, s, s), Color(v, v, v*.87))


func _woodland() -> void:
	# Distant rows of tall, shaded crowns fill in the gaps in the arcade.
	for i in 23:
		_tree(i*6.3-71, rng.randf_range(-30,-24), rng.randf_range(9,21), 0.36)
	for i in 17:
		var x := rng.randf_range(16.0,58) * (-1 if i%2 else 1)
		_tree(x,rng.randf_range(-19,-11),rng.randf_range(5.4,12.0),rng.randf_range(0.34,0.68))
	for at in [Vector3(-19,8.8,-7),Vector3(-15.5,3.4,-12),Vector3(18,7,-8),Vector3(-25,8,-6),Vector3(21.5,8.3,-7),Vector3(5.4,9,-20)]:
		_tree(at.x, at.z, at.y)
	# Avoid tall foreground objects anywhere on the live floor. The southern
	# bank starts several metres beyond the player boundary.
	for i in 24:
		_tree(-63.0+i*5.4+rng.randf_range(-2,2),rng.randf_range(26,33),rng.randf_range(4.0,6.1),.68)
	for i in 18:
		_tree(-55+i*6.5+rng.randf_range(-2.7,2.7),rng.randf_range(22.5,26),rng.randf_range(2.7,3.9),.62)
	for i in int(185 * density):
		var x := rng.randf_range(-52,52)
		var z := rng.randf_range(-16.0,-4.2)
		if absf(x - 11) < 2.4 or (absf(x) < 6.5 and z < -8.3):
			continue
		_shrub(x,z,rng.randf_range(0.42, 1.82))
	for group in [Vector3(-15,2,-5),Vector3(17,2.7,-5),Vector3(-11,1.4,-12),Vector3(-9.3,2.2,-11.2),Vector3(-12,1.8,-10),Vector3(6.6,0.9,-5.3),Vector3(14.9,1.2,-5.1),Vector3(-4.3,1.3,-7.9),Vector3(2,0.95,-7.3),Vector3(-1.2,0.8,-8.5),Vector3(-8,0.9,-5.5)]:
		for i in 9:
			_shrub(group.x+rng.randf_range(-1.65,1.65),group.z+rng.randf_range(-1,1),group.y*rng.randf_range(.36,1.12))
	for i in 83:
		_shrub(rng.randf_range(-50,50),rng.randf_range(17.3,23),rng.randf_range(.74,1.6))


static var rock_cache := {}


func _mossy_rock(kind: String) -> Material:
	if not rock_cache.has(kind):
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://game/grove_rock.gdshader")
		var original := Models.material(kind)
		for key in ["albedo_map", "surface_map"]:
			mat.set_shader_parameter(key, original.get_shader_parameter(key))
		var moss := Photos.material("grass004")
		if not moss.is_empty():
			mat.set_shader_parameter("lichen", moss[0])
		rock_cache[kind] = mat
	return rock_cache[kind]


func _outcrop(x: float, z: float, w: float, height: float) -> void:
	var kind: String = ["rock_a", "rock_b", "rock_c"][rng.randi_range(0,2)]
	if Models.mesh(kind) == null:
		return
	var bounds := Models.size(kind)
	var s := w / maxf(bounds.x, bounds.z)
	var tint := Color("454a41").lerp(Color("969484"),rng.randf())
	_add(kind,Vector3(x,-height*.19,z),Vector3(s, height/bounds.y, s),tint,Vector2(rng.randf_range(-.28,.28),rng.randf_range(-.26,.26)))


func _rocks() -> void:
	for i in 155:
		var x := rng.randf_range(-57,57)
		var z := rng.randf_range(-18,-4.1)
		if absf(x-11)<2.4 or (absf(x)<7.2 and z< -9.5):
			continue
		var size := rng.randf_range(0.4,2.9)
		_outcrop(x,z,size,size*rng.randf_range(.38,.72))
	for point in [Vector3(7.7,1.05,-4.65),Vector3(14.6,1.18,-4.65),Vector3(-10.3,1.4,-5.2),Vector3(2.6,.96,-6.5),Vector3(-15,1.55,-6)]:
		_outcrop(point.x,point.z,point.y*1.86,point.y)
	for i in 96:
		_outcrop(rng.randf_range(-50,50),rng.randf_range(16.9,20.7),rng.randf_range(.6,3.35),rng.randf_range(.36,1.33))
	for i in int(135*density):
		var size := rng.randf_range(.05,.37)
		_outcrop(rng.randf_range(-40,40),rng.randf_range(-3.4,16.0),size,size*.29)


func _trail(x: float, z: float) -> float:
	var d := z + 5.5
	return minf(absf(x-(11.0-.78*d+.48*sin(d*.62))),absf(z-(6.+2.*sin(x*.31)+.82*sin(x*.59)))*1.13+.27)


func _grasses() -> void:
	for i in int(6550 * density):
		var x := rng.randf_range(-46,46)
		var z := rng.randf_range(-11,19)
		var path := _trail(x,z)
		if path < .86 or (path < 1.45 and rng.randf() < .58):
			continue
		var s := rng.randf_range(.43,1.49) * smoothstep(.52,1.7,path)
		var h := s * (1.25 if z < -3.3 or z > 15.3 else .72)
		var tone := rng.randf_range(.64,1.0)
		_add("grass%d" % (i%4),Vector3(x,-.02,z),Vector3(s,h,s),Color(tone,tone,tone*.92))


func _flowers() -> void:
	for i in int(173*density):
		var cx := rng.randf_range(-39,39)
		var cz := rng.randf_range(-8,17)
		var color := Color("fffaf0") if i%7 else Color("ffd479")
		for j in rng.randi_range(9,34):
			var x := cx + rng.randfn(0.,.62)
			var z := cz + rng.randfn(0.,.46)
			if _trail(x,z) < 1.24 or (absf(x - 11.0) < 2.32 and z < -4.5):
				continue
			var size := rng.randf_range(.43,1.08)
			_add("blossom", Vector3(x,0,z),Vector3(size,rng.randf_range(.62,1.17),size),color)


func _flower_mesh() -> Mesh:
	if blossom != null:
		return blossom
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(.065,.34,.04)
	st.set_normal(Vector3.UP)
	st.set_color(Color(.21,.34,.07))
	for p: Vector3 in [Vector3(-.012,0,0),Vector3(.012,0,0),top]:
		st.add_vertex(p)
	for i in 7:
		var a := TAU*i/7.0
		var stem := Vector3(cos(a),.24,sin(a))*.083
		var edge := Vector3(-sin(a),0,cos(a))*.034
		st.set_color(Color(.98,.64,.11))
		st.add_vertex(top)
		st.set_color(Color.WHITE)
		st.add_vertex(top+stem-edge)
		st.add_vertex(top+stem+edge)
	blossom = st.commit()
	var material := StandardMaterial3D.new()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material.roughness = .78
	blossom.surface_set_material(0,material)
	return blossom
