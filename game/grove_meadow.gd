extends RefCounted
## Fixed seed and separate random stream. Ground details never alter wave RNG.
const Plants := preload("res://game/plant_kit.gd")
const Models := preload("res://game/model_kit.gd")
const Photos := preload("res://game/ground_photos.gd")
const FOLIAGE := {"tint": Color("52634f"), "tint_amount": 0.81, "response": 1.10, "brightness": 0.95, "sway": 0.075}
const UNDERSTORY := {"tint": Color("6b8750"), "tint_amount": 0.68, "response": 1.06, "brightness": 1.13, "sway": 0.025}
const GRASS := {"tint": Color("89a966"), "tint_amount": 0.88, "response": 1.06, "brightness": 1.19, "sway": 0.03, "lean_up": 0.78}
var rng := RandomNumberGenerator.new()
var groups := {}
var canopy := FastNoiseLite.new()
var density := 1.0
static var terrain: Mesh
static var verge: Mesh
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
		_fern_banks()
		_wild_meadow()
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
		for pair in [["blades", "grass004"], ["soil", "ground088"], ["litter", "ground042"], ["slab", "rock061"]]:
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
	if verge == null:
		verge = _raised_ground()
	var bank := MeshInstance3D.new()
	bank.name = "AbbeyBank"
	bank.mesh = verge
	root.add_child(bank)


# The collapsed hillside ends before the playable north edge. This same
# function grounds the rocks, flowers and grass placed on the new surface.
static func bank_height(x: float, z: float) -> float:
	if z >= -3.15 or z <= -19.0 or absf(x) >= 32.0:
		return 0.0
	var west := 2.55 * exp(-pow((x+15.5)/5.4,2) - pow((z+10.9)/5.1,2))
	var east := 1.74 * exp(-pow((x-2.95)/4.1,2) - pow((z+7.72)/2.55,2))
	var fold := 0.16 * sin(x*1.91+z*.94) + 0.13*cos(z*2.1-x*.46) + .08*sin(x*4.3+z*2.4)
	var edge := smoothstep(-19.,-15.,z)*(1.-smoothstep(-5.9,-3.15,z))
	edge *= (1.-smoothstep(24.0,32.0,absf(x))) * smoothstep(2.0,4.5,absf(x-11.0))
	return maxf(0., west+east+.20+fold) * edge


func _raised_ground() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns := 257
	for row in 65:
		var z := -19.15 + row*.25
		for col in columns:
			var x := -32.0 + col*.25
			st.set_uv(Vector2(x,z)*.25)
			st.add_vertex(Vector3(x,bank_height(x,z)-.04,z))
			if col and row:
				var n := row*columns + col
				for idx: int in [n-columns-1,n-columns,n,n-columns-1,n,n-1]:
					st.add_index(idx)
	st.generate_normals()
	st.generate_tangents()
	st.set_material(terrain.material)
	return st.commit()


func _add(key: String, at: Vector3, scale: Vector3, tint := Color.WHITE, tilt := Vector2.ZERO) -> void:
	# The tunnel is completely sheltered. Let the verge stop at the door.
	if at.z < -4.54 and absf(at.x - 11.0) < 3.25 and at.z > -13.5 and not key.begins_with("olive"):
		return
	var light := smoothstep(-0.38, 0.40, canopy.get_noise_2d(at.x,at.z))
	var exposure := lerpf(0.61, 1.10, light)
	# Broad pools of direct light alternate with cool canopy shadows.
	var clearing := exp(-pow((at.x+12.6)/4.6,2)-pow((at.z+7.6)/3.6,2))
	var open_sky := maxf(clearing, smoothstep(-10.,-.5,at.z))
	exposure *= lerpf(.53,1.06,open_sky)
	if at.x < -17.0 and at.z < 0.0:
		exposure *= 1.-.32*smoothstep(17.,23.,-at.x)
	if not key.begins_with("olive"):
		at.y += bank_height(at.x,at.z)
	if key.begins_with("olive"):
		exposure = maxf(exposure,.49) * (.82 if at.z < -14. else 1.08)
	elif key.begins_with("bush"):
		exposure *= .92
	if key == "blossom":
		exposure = lerpf(.43, .9, light) * (.42+.58*open_sky)
	tint = Color(tint.r*exposure, tint.g*exposure, tint.b*exposure, 1.0)
	# Cull whole bands beyond the camera instead of drawing the full valley.
	if key.begins_with("reed") or key.begins_with("grass"):
		key += ":" + str(floori((at.x+5.)/10.)) + ":" + str(floori((at.z+6.)/12.))
	elif key.begins_with("bush") or key.begins_with("shrub") or key.begins_with("rock"):
		key += ":" + str(floori((at.x+7.)/14.)) + ":" + str(floori((at.z+7.)/14.))
	else:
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
		if key.begins_with("reed"):
			if blade_material == null:
				blade_material = ShaderMaterial.new()
				blade_material.shader = preload("res://game/meadow_blades.gdshader")
			geom = _tuft(int(key.right(1)))
			mat = blade_material
			shadow = false
		elif key.begins_with("rock"):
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
	# Small-scale ground cover uses the lightest scans. Reserve the full
	# branching silhouette for plants that extend well above the grass.
	if h < 1.10:
		kind = "bush_4" if kind.begins_with("bush") else "shrub_1"
	elif kind == "bush_0" and h < 1.6:
		kind = "bush_3"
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
	for at in [Vector3(-24,9.1,-6),Vector3(-21.5,3.1,-15),Vector3(20,8,-7),Vector3(-26,8,-6),Vector3(19.35,5.6,-4.6),Vector3(7.2,9,-24)]:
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
	for group in [Vector3(-21,2.5,-5),Vector3(17,2.7,-5),Vector3(-11,.8,-12),Vector3(-9.3,1.2,-11.2),Vector3(-12,.66,-10),Vector3(6.6,0.9,-5.3),Vector3(14.9,1.2,-5.1),Vector3(-4.3,1.3,-7.9),Vector3(2,0.95,-7.3),Vector3(-1.2,0.8,-8.5),Vector3(-8,0.9,-5.5)]:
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
		var strata := Photos.material("rock061")
		if not strata.is_empty():
			mat.set_shader_parameter("strata", strata[0])
			mat.set_shader_parameter("relief", strata[1])
		rock_cache[kind] = mat
	return rock_cache[kind]


func _outcrop(x: float, z: float, w: float, height: float) -> void:
	var kind: String = ["rock_a", "rock_b", "rock_c"][rng.randi_range(0,2)]
	if Models.mesh(kind) == null:
		return
	var bounds := Models.size(kind)
	var s := w / maxf(bounds.x, bounds.z)
	var tint := Color("454a41").lerp(Color("969484"),rng.randf())
	var sink := .54 if z < -3.5 else .24
	_add(kind,Vector3(x,-height*sink,z),Vector3(s, height/bounds.y, s),tint,Vector2(rng.randf_range(-.28,.28),rng.randf_range(-.26,.26)))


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
	for i in int(5350 * density):
		var x := rng.randf_range(-46,46)
		var z := rng.randf_range(-14,19)
		var path := _trail(x,z)
		if path < .86 or (path < 1.45 and rng.randf() < .58):
			continue
		var s := rng.randf_range(.40,1.17) * (.64 if density>.7 else 1.) * smoothstep(.47,1.4,path)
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
			var size := rng.randf_range(.33,.84)
			_add("blossom", Vector3(x,0,z),Vector3(size,rng.randf_range(.62,1.17),size),color)


func _fern_banks() -> void:
	# Distinct plant communities on the two slopes. Keep sight lines through
	# the gate and the centre of the glade, including on the low preset.
	for clump: Vector3 in [Vector3(-21,2.4,-6), Vector3(-18,.55,-9),
			Vector3(-12,.62,-6.1),Vector3(-10,.48,-4.6),Vector3(-14,.37,-11),
			Vector3(-1.15,1.14,-6.8),Vector3(1.62,.72,-6.1),Vector3(4.4,1.2,-7.5),
			Vector3(6.6,.56,-6.3),Vector3(17.3,1.71,-5.8),
			Vector3(-10.05,1.07,-7.64),Vector3(-2.2,1.37,-7.65)]:
		for i in int(9*density):
			var x := rng.randfn(clump.x,1.1)
			var z := minf(-4.0,rng.randfn(clump.z,.67))
			_shrub(x,z,clump.y*rng.randf_range(.43,1.15))
	for i in int(730*density):
		var x := rng.randf_range(-18.4,6.)
		var z := rng.randf_range(-12.7,-3.5)
		var light := canopy.get_noise_2d(x*.63,z*.63)
		var s := rng.randf_range(.50,1.02)
		_add("grass%d"%(i%4),Vector3(x,-.04,z),Vector3(s,s*1.33,s),Color(.83,.9,.72))
		if light > -.03 and i%2 == 0:
			_add("blossom",Vector3(x,0,z),Vector3(.7,.86,.7),Color("fffbe8"))
	for at: Vector3 in [Vector3(-17.2,1.2,-9.0),Vector3(-15,.83,-5.7),
			Vector3(-13.6,.87,-11.),Vector3(-10.5,1.02,-11.3),Vector3(-1.5,1.24,-6.1),
			Vector3(2.4,1.33,-5.2),Vector3(5.9,.72,-6.9)]:
		_outcrop(at.x,at.z,at.y*1.73,at.y)
	# Low drifts of oxeye daisies mark the sunnier edge of the banks.
	for patch: Vector2 in [Vector2(-15.5,-8.1),Vector2(-12.2,-9.5),Vector2(-14.,-6.7),
			Vector2(-6.8,-1.1),Vector2(-3.1,-2.9),Vector2(3.2,-3.37),Vector2(-1.5,-.2)]:
		for i in int(45*density):
			var spot := Vector3(rng.randfn(patch.x,.83),0,rng.randfn(patch.y,.52))
			var s := rng.randf_range(.55,1.02)
			_add("blossom",spot,Vector3(s,rng.randf_range(1.01,1.54),s),Color("fffae9"))


func _flower_mesh() -> Mesh:
	if blossom != null:
		return blossom
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(.058,.348,.03)
	st.set_normal(Vector3.UP)
	st.set_color(Color(.21,.34,.07))
	for j in 3:
		var lo := float(j)/3.
		var hi := float(j+1)/3.
		var side := Vector3(.004,0,.002)
		var base := top*lo+Vector3(.018*sin(PI*lo),0,0)
		var upper := top*hi+Vector3(.018*sin(PI*hi),0,0)
		for p: Vector3 in [base-side,base+side,upper-side,upper-side,base+side,upper+side]:
			st.add_vertex(p)
	for i in 12:
		var angle := TAU*i/12.
		var radial := Vector3(cos(angle),.18*sin(i*3.2),sin(angle))
		var side := Vector3(-sin(angle),0,cos(angle))
		var end := top+radial*(.061+.006*cos(i*2.))
		var middle := top+radial*.042+Vector3.UP*.009
		st.set_color(Color(.96,.66,.09))
		st.add_vertex(top+Vector3.UP*.012)
		st.add_vertex(top+radial*.020)
		st.add_vertex(top+radial*.017+side*.011)
		st.set_color(Color(.93,.89,.73))
		st.add_vertex(top+radial*.013)
		st.set_color(Color(1.,.98,.94))
		for p: Vector3 in [middle-side*.011,middle+side*.011,middle-side*.011,end-side*.007,middle+side*.011,middle+side*.011,end-side*.007,end+side*.007]:
			st.add_vertex(p)
	blossom = st.commit()
	var material := StandardMaterial3D.new()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material.roughness = .78
	blossom.surface_set_material(0,material)
	return blossom

static var blade_material: ShaderMaterial
static var tufts := {}

static func follow_walker(at: Vector3) -> void:
	if blade_material != null:
		blade_material.set_shader_parameter("walker",Vector2(at.x,at.z))

# A few indexed meshes are shared by every clump. UV.y is the bend weight.
func _tuft(kind: int) -> Mesh:
	if tufts.has(kind):
		return tufts[kind]
	var r := RandomNumberGenerator.new()
	r.seed = 321904 + kind
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var herb := kind == 4
	var golden := kind == 3
	var index := 0
	for i in (11 if herb else 21):
		var a := r.randf_range(0.,TAU)
		var dir := Vector3(cos(a),0,sin(a))
		var foot := dir*r.randf_range(.0,.205 if not herb else .047)
		var axis := dir.rotated(Vector3.UP,r.randf_range(-.75,.75))
		var cross_dir := axis.cross(Vector3.UP)
		var length := r.randf_range(.16,.41) if not herb else r.randf_range(.12,.21)
		var curve := r.randf_range(.07,.245)
		var width := r.randf_range(.006,.015) if not herb else r.randf_range(.024,.047)
		var seed_head := golden and i%6 == 0
		if seed_head:
			length = r.randf_range(.46,.65)
			curve *= .57
			width = .005
		var value := r.randf_range(.68,1.17)
		var tint := Color(.34,.48,.172) if not herb else Color(.21,.415,.16)
		if kind == 1: tint = Color(.235,.416,.201)
		if kind == 2: tint = Color(.44,.533,.18)
		if golden: tint = Color(.505,.51,.214)
		if i%13 == 0: tint = Color(.56,.46,.208)
		var dip := r.randf_range(.21,.69) if not seed_head else .05
		var last := foot
		for j in 4:
			var t := float(j)/3.
			var mid := foot+axis*curve*t*t+Vector3.UP*length*(t-dip*t*t*t)
			last = mid
			var half_width := width*((.22+sin(t*PI)*.82) if herb else (1.-.95*t*t))
			if j == 3: half_width = .0004
			var side := cross_dir.rotated(Vector3.UP,t*.52)*half_width
			for k in 2:
				var sign_side := float(k*2-1)
				st.set_normal((Vector3.UP*.75+axis*.35+cross_dir*sign_side*.34).normalized())
				st.set_color(Color(tint.r*value,tint.g*value,tint.b*value))
				st.set_uv(Vector2(float(k),t))
				st.add_vertex(mid+side*sign_side)
			if j>0:
				for m: int in [-2,-1,0,0,-1,1]: st.add_index(index+m)
			index+=2
		if seed_head:
			for j in 6:
				var center := last+Vector3.UP*.016*j+axis*.009*j
				var side := cross_dir*(.014 if j%2 else -.014)
				st.set_normal(Vector3.UP)
				st.set_color(Color(.78,.651,.37))
				st.set_uv(Vector2(.5,1.))
				for q: Vector3 in [center-side*.23,center+side+Vector3.UP*.021,center+Vector3.UP*.032]:
					st.add_vertex(q)
					st.add_index(index)
					index+=1
	tufts[kind]=st.commit()
	return tufts[kind]

func _wild_meadow() -> void:
	if density < .7: return
	rng.seed=841263
	var field := FastNoiseLite.new()
	field.seed=268
	field.frequency=.325
	field.fractal_octaves=3
	# Narrow the front of the clumps on paths and allow taller meadow
	# behind the play area. Do not modify any physical collision surface.
	for i in (30300 if density>.9 else 14600):
		var x := rng.randf_range(-39.,39.)
		var z := rng.randf_range(-11.,17.)
		var path := _trail(x,z)
		var wet := smoothstep(-.44,.42,field.get_noise_2d(x,z))
		var edge := smoothstep(.69,1.52,path+.18*wet)
		if edge<.08 or rng.randf() > .54+.46*wet: continue
		var herb := rng.randf()<.105
		var kind := 4 if herb else (1 if wet>.68 else (2 if wet<.34 else 0))
		if not herb and wet<.55 and rng.randf()<.14: kind=3
		var h := rng.randf_range(.66,1.25)*(.53+.69*wet)*(.20+.80*edge)
		if z < -3.4 or z > 14.: h*=1.37
		var size := rng.randf_range(.67,1.19)*(.53+.47*edge)
		var tone := rng.randf_range(.83,1.14)
		_add("reed%d"%kind,Vector3(x,-.018,z),Vector3(size,h,size),Color(tone,tone,tone))
