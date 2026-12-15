extends RefCounted
## A continuous snowbound causeway. All scenery is 3D, independent of the view.
const Cliffs := preload("res://game/frost_cliffs.gd")
const Relic := preload("res://game/frost_relic.gd")
const Photos := preload("res://game/ground_photos.gd")
const OFFSET := Vector3(-27.8, 28.3, 28.4)
const FOCUS := Vector3(8.57, 0.60, 8.43)
const SIZE := 25.0
static var masonry: ArrayMesh
static var platform: ArrayMesh
static var surface: ShaderMaterial


static func build(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "FrostRampart"
	parent.add_child(root)
	if surface == null:
		surface = ShaderMaterial.new()
		surface.shader = preload("res://game/frost_stone.gdshader")
		for pair in [["rock", "rock061"], ["powder", "snow006"], ["ice", "snow012"]]:
			var set_maps := Photos.material(pair[1])
			if not set_maps.is_empty():
				surface.set_shader_parameter(pair[0], set_maps[0])
				surface.set_shader_parameter(pair[0] + "_n", set_maps[1])
	if masonry == null:
		masonry = Builder.new().build_wall()
		platform = Builder.new().build_landing()
		masonry.surface_set_material(0, surface)
		platform.surface_set_material(0, surface)
	for segment in [-1, 0, 1]:
		var tile := Node3D.new()
		tile.position.x = 96.0 * segment
		root.add_child(tile)
		Cliffs.build(tile)
		var wall := MeshInstance3D.new()
		wall.name = "Basalt"
		wall.mesh = masonry
		tile.add_child(wall)
	var bones := Node3D.new()
	# The pelvis is down in the drift. The tilted spine brings the back
	# of the skull to the stone while the lower ribs project out above it.
	bones.position = Vector3(26.32, -11.09, 5.25)
	bones.rotation = Vector3(-0.218, 0.039, 0.151)
	bones.scale = Vector3(1.44, 1.49, 1.48)
	bones.name = "AncientGuard"
	root.add_child(bones)
	Relic.build(bones)
	for at in [-40.0, 50.0]:
		var landing := MeshInstance3D.new()
		landing.mesh = platform
		landing.position = Vector3(at, -10.52, 19.15)
		root.add_child(landing)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("617b97")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("acbdd6")
	env.ambient_light_energy = 0.47
	env.fog_enabled = true
	env.fog_light_color = Color("7d91ac")
	env.fog_light_energy = 0.68
	env.fog_density = 0.00085
	env.fog_sky_affect = 0.1
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world := WorldEnvironment.new()
	world.environment = env
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff4df")
	sun.light_energy = 1.12
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 97.0
	sun.shadow_normal_bias = 0.82
	sun.shadow_bias = 0.16
	sun.shadow_blur = 1.0
	root.add_child(sun)
	sun.look_at(Vector3(-0.96, -1.16, 0.37), Vector3.UP)
	var in_game := "weather_enabled" in parent
	if not in_game or (parent.weather_enabled and parent.cinema.quality > 0):
		_snow(root)


# Wind-tossed travelling cloak. Local +Z trails the hero's facing direction.
static func cloak(hero: Node3D) -> MeshInstance3D:
	var cloth := MeshInstance3D.new()
	cloth.name = "WinterMantle"
	var shape := PlaneMesh.new()
	shape.orientation = PlaneMesh.FACE_Z
	shape.size = Vector2.ONE
	shape.subdivide_width = 52
	shape.subdivide_depth = 32
	var fabric := ShaderMaterial.new()
	fabric.shader = Shader.new()
	fabric.shader.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec2 motion = vec2(0.);
varying float fold;
void vertex() {
	float u = UV.x*2.-1.;
	float t = UV.y;
	float wave = sin(2.15*TIME - t*5.5 + u*1.2);
	fold = sin(16.2*u+t*(.6*wave+1.9));
	float hem = .034*cos(7.*u)+.09*abs(u)+.032*fold;
	float width = .21+.18*smoothstep(0.,.16,t)+.19*t;
	VERTEX.x = width*u + wave*.095*t*t;
	VERTEX.y = 1.92 - t*1.69 + t*hem - .11*u*u;
	VERTEX.z = .07 + .40*smoothstep(0.,.23,t) + (.49+wave*.14)*t*t + .061*fold - .30*u*u;
	float billow=sin(5.3*TIME-9.*t+u*2.6)*.074+sin(8.1*TIME-15.*t-u*4.)*.022;
	VERTEX.xyz+=vec3(.43*motion.x+.5*billow,.32*motion.y+.65*billow,.38*motion.y+billow)*t*t;
	NORMAL = normalize(vec3(-cos(16.2*u+1.9*t)*.87, .34+t*.35+billow, 1.));
}
void fragment() {
	// Woven border with paired brass threads and a small diamond device.
	vec2 p=vec2(abs(UV.x-.5),1.-UV.y);
	float d=min(.5-p.x,p.y*1.39);
	float aa=clamp(fwidth(d),.002,.024);
	float hem=1.-smoothstep(.006,.006+aa,abs(d-.026));
	hem+=1.-smoothstep(.003,.003+aa,abs(d-.058));
	float lozenge=p.x+abs(p.y-.34)*1.21;
	float badge=1.-smoothstep(.009,.009+aa,abs(lozenge-.139));
	badge+=1.-smoothstep(.004,.004+aa,abs(lozenge-.103));
	badge+=1.-smoothstep(.0,.008+aa,abs(p.x*.84+abs(p.y-.34)*.27-.023));
	float thread=sin(732.*UV.x)*cos(690.*UV.y)*(1.-smoothstep(.001,.006,aa));
	float border=clamp(hem+badge,0.,1.);
	vec3 wool=mix(vec3(.265,.027,.025),vec3(.64,.124,.066),.5+.5*fold);
	wool*=.94+.075*thread+.045*sin(59.*UV.y+11.*UV.x);
	vec3 clothcolor=mix(wool,vec3(.92,.616,.263)*(.84+.16*fold),border);
	ALBEDO=clothcolor;
	ROUGHNESS=.90-.45*border;
	SPECULAR=.2+.3*border;
	EMISSION=clothcolor*(.122+.26*border+.066*fold);
	NORMAL=normalize(NORMAL*(FRONT_FACING?1.:-1.));
}
"""
	shape.material = fabric
	cloth.mesh = shape
	cloth.custom_aabb = AABB(Vector3(-.9,0,-.4),Vector3(1.8,2.3,2.2))
	cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	hero.add_child(cloth)
	return cloth


static func _snow(parent: Node3D) -> void:
	var flakes := MultiMesh.new()
	flakes.transform_format = MultiMesh.TRANSFORM_3D
	var quad := QuadMesh.new()
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
varying float alpha;
void vertex(){
	vec3 p = MODEL_MATRIX[3].xyz;
	float s = fract(p.x*17.71 + p.z*2.013);
	p.y = mod(p.y + 13. - TIME*(1.3+2.5*s), 30.)-13.;
	p.x += 2.3*sin(TIME*.6+p.y*.18+p.z) - p.y*.31;
	p.z += .50*cos(p.x+TIME*.51);
	vec4 view = VIEW_MATRIX * vec4(p,1.);
	view.xy += VERTEX.xy*(.033+.136*s*s);
	POSITION = PROJECTION_MATRIX * view;
	alpha = (.17+s*.44)*smoothstep(0.,4.,p.y+13.)*smoothstep(0.,3.,17.-p.y);
}
void fragment(){
	ALBEDO = vec3(.79,.87,.98);
	ALPHA = alpha*(1.-smoothstep(.03,.48,length((UV-.5)*vec2(1.35,1.))));
}"""
	quad.material = material
	flakes.mesh = quad
	flakes.instance_count = 5850
	var rng := RandomNumberGenerator.new()
	rng.seed = 19124
	for i in flakes.instance_count:
		var v := Vector3(rng.randf_range(-95, 95), rng.randf_range(-13, 17), rng.randf_range(-33, 28))
		flakes.set_instance_transform(i, Transform3D(Basis.IDENTITY, v))
	var node := MultiMeshInstance3D.new()
	node.multimesh = flakes
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)


class Builder:
	var rng := RandomNumberGenerator.new()
	var weather := RandomNumberGenerator.new()
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func _face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tone: Color) -> void:
		var i := points.size()
		var n := (c-a).cross(b-a).normalized()
		for v in [a,b,c,d]:
			points.append(v)
			normals.append(n)
			colors.append(tone)
		indices.append_array(PackedInt32Array([i,i+1,i+2,i,i+2,i+3]))

	func _finish() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = points
		arr[Mesh.ARRAY_NORMAL] = normals
		arr[Mesh.ARRAY_COLOR] = colors
		arr[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
		return mesh

	# Each chipped block has two non-identical octagonal rings and worn shoulders.
	# Colour channels carry value, snow cover and a local variation seed.
	func block(p: Vector3, size: Vector3, value: float, snow := 0.0, wear := 0.055, tilt := 0.0,
			embedded := false) -> void:
		var tint := Color(clampf(value*rng.randf_range(0.82,1.13),0,1), snow, rng.randf(), 1.0)
		var h := minf(wear, minf(size.z*0.24, size.x*0.23))
		var bevel := minf(size.y*0.23,h*0.7)
		var spin := Basis.from_euler(Vector3(tilt, rng.randf_range(-0.054,0.054), rng.randf_range(-0.023,0.023)))
		var ring := PackedVector3Array()
		for layer in 3:
			var extra := bevel if layer == 2 else 0.0
			var x := size.x*0.5 - extra
			var z := size.z*0.5 - extra
			var y := -size.y*0.5 if layer == 0 else size.y*0.5 - (bevel if layer==1 else 0.0)
			var corners := [Vector2(-x+h,-z), Vector2(x-h,-z), Vector2(x,-z+h), Vector2(x,z-h),
					Vector2(x-h,z), Vector2(-x+h,z), Vector2(-x,z-h), Vector2(-x,-z+h)]
			for pt: Vector2 in corners:
				var jitter := Vector3(rng.randf_range(-0.41,0.41), rng.randf_range(-0.31,0.31), rng.randf_range(-0.44,0.44))
				ring.append(p + spin * (Vector3(pt.x,y,pt.y) + jitter*h))
		for j in 8:
			# On the facade the rear faces are embedded in the bedding.
			# Keep the complete ring for freestanding stones and the steps.
			if embedded and j in [0,1,7]:
				continue
			var k := (j+1)%8
			if embedded and j == 4 and tint.b < .7:
				# A flaked lip between two intact corners. The missing part of
				# the face exposes a dark, inclined plane at the mortar joint.
				var t := .17 + tint.b*.49
				var a := ring[j].lerp(ring[k],t) + Vector3(0,h*.28,-h*.31)
				var b := ring[j].lerp(ring[k],t+.23) + Vector3(0,h*.91,-h*.95)
				var u := ring[j+8].lerp(ring[k+8],t+.09)
				var v := ring[j+8].lerp(ring[k+8],t+.31)
				_face(ring[j],a,u,ring[j+8],tint)
				_face(a,b,v,u,tint)
				_face(b,ring[k],ring[k+8],v,tint)
			else:
				_face(ring[j],ring[k],ring[k+8],ring[j+8],tint)
			_face(ring[j+8],ring[k+8],ring[k+16],ring[j+16],tint)
		for j in [1,3,5]:
			_face(ring[16],ring[16+j],ring[17+j],ring[18+j],tint)

	# Powder wraps over the irregular parapet instead of ending at its bevel.
	# Keep the cover below .97, the material's flag for road paving.
	func _drift(at: Vector3, width: float, depth: float, rise: float) -> void:
		var start := points.size()
		var tint := Color(.94,.96,weather.randf())
		# Two shared rings and a crown. The normals round over the lip
		# even where the outline breaks up against exposed stone.
		for i in 16:
			var angle := TAU*i/16.
			var c := cos(angle)
			var s := sin(angle)
			var dir := Vector3(signf(c)*sqrt(absf(c))*width,0,signf(s)*sqrt(absf(s))*depth)*.5
			dir *= weather.randf_range(.86,1.10)
			var outward := Vector3(c/width,0,s/depth).normalized()
			points.append(at+dir-Vector3.UP*weather.randf_range(.047,.085))
			points.append(at+dir*.77+Vector3.UP*rise*weather.randf_range(.46,.80))
			normals.append((Vector3.UP+outward*1.05).normalized())
			normals.append((Vector3.UP+outward*.27).normalized())
			colors.append(tint)
			colors.append(tint)
		var crown := points.size()
		points.append(at+Vector3.UP*rise)
		normals.append(Vector3.UP)
		colors.append(tint)
		for i in 16:
			var a := start+2*i
			var b := start+2*((i+1)%16)
			indices.append_array(PackedInt32Array([a,b,b+1,a,b+1,a+1,a+1,b+1,crown]))

	func _icicles(at: Vector3, span: float, height: float) -> void:
		var x := -span*.5
		while x < span*.5:
			var r := weather.randf_range(.032,.084)
			var p := at+Vector3(x,0,weather.randf_range(-.038,.002))
			var tip := p+Vector3(.035,-height*weather.randf_range(.22,1.12),.025)
			for i in 5:
				var a := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/5.)*r
				var b := Vector3.RIGHT.rotated(Vector3.UP,TAU*(i+1)/5.)*r
				_face(p+a,p+b,tip+b*.09,tip+a*.09,Color(.98,.96,.17,.50))
			x += r*weather.randf_range(1.63,3.98)

	func build_wall() -> ArrayMesh:
		rng.seed = 85352
		weather.seed = 801457
		# Paved surface and recessed bedding behind the courses.
		_face(Vector3(-48,-0.006,-3.07),Vector3(48,-0.006,-3.07),Vector3(48,-0.006,3.07),Vector3(-48,-0.006,3.07),Color(0.69,1,0.55))
		_face(Vector3(48,-12,2.81),Vector3(-48,-12,2.81),Vector3(-48,-0.01,2.81),Vector3(48,-0.01,2.81),Color(0.13,0,0.2))
		for row in 19:
			var x := -48.0
			var cornice := row == 0 or row == 3 or row == 14
			while x < 47.999:
				var w := rng.randf_range(.74,2.28) if not cornice else rng.randf_range(1.67,2.82)
				if x+w > 47.35:
					w = 48.0-x
				var z := 2.67 + (0.098 if cornice else 0.0)
				var p := Vector3(x+w*.5, -0.30-row*.591,z+rng.randf_range(-.092,.105))
				block(p,Vector3(w-.026,.58,.83),.73,.08,rng.randf_range(.058,.156),0.0,true)
				x += w
		for side in [-1.0,1.0]:
			for j in 96:
				var x := float(j) - 47.5
				var z: float = side*2.79
				var base := rng.randf_range(.23,.51)
				z += rng.randf_range(-.068,.069)
				block(Vector3(x,base*.5-.05,z),Vector3(.99,base+.08,.66),.58,.40,.15)
				var raised := .71*sin(x*1.33 + side) + .45*sin(x*.59+3.25*side) + rng.randf_range(-.69,.69)
				var top := base
				if raised > -.53:
					var tall := rng.randf_range(.26,.56)
					top += tall
					block(Vector3(x,base+tall*.5,z),Vector3(.99,tall,.64),.56,.45,.17,rng.randf_range(-.1,.1))
					if raised > .19:
						var cap := rng.randf_range(.20,.38)
						block(Vector3(x,top+cap*.5,z),Vector3(.99,cap,.76),.59,.49,.15,rng.randf_range(-.146,.146))
						top += cap
				if weather.randf() < .72:
					_drift(Vector3(x,top,z),1.05,.77,weather.randf_range(.065,.16))
				if side > 0. and raised > .1 and weather.randf() < .51:
					_icicles(Vector3(x,top-.04,z+.36),.55,.51)
				for debris in rng.randi_range(1,4):
					var h := rng.randf_range(.13,.38)
					block(Vector3(x+rng.randf_range(-.39,.39),top-.034,z+rng.randf_range(-.24,.24)),
						Vector3(1.45,.76,1.0)*h,.54,.48,.11,rng.randf_range(-.8,.8))
				for debris in rng.randi_range(1,4):
					var scale := rng.randf_range(.08,.34)
					block(Vector3(x+rng.randf_range(-.45,.45),scale*.22,z-side*rng.randf_range(.33,.84)),Vector3(scale,scale*.73,scale*.87),.53,.36,.07)
		for x in [-45.0,-36.0,-27.0,-18.0,-9.0,3.2,13.3,32.1,41.0]:
			for level in 19:
				var y := .84-level*.71
				var relief := maxf(0.0,-y-4.6)
				var width := 1.37 + relief*.091
				var depth := 1.18+minf(5.72,relief)*.85
				var band := level in [0,1,4,11,15]
				if band:
					width += .21
					depth += .17
				block(Vector3(x,y,2.64+depth*.5),Vector3(width,.695,depth),.74 if not band else .87,.54 if level == 0 else .26,.14)
				if relief > 0.0:
					block(Vector3(x,y+.02,2.56+depth),Vector3(width*.98,.98,.90),.63,.51,.094,.95)
			_drift(Vector3(x,1.17,3.30),1.66,1.41,.17)
			_icicles(Vector3(x,1.13,3.97),1.04,.81)
			for i in 6:
				block(Vector3(x+rng.randf_range(-.65,.55),1.23,3.20+rng.randf_range(-.39,.49)),
					Vector3(.3,.18,.31)*rng.randf_range(.48,1.39),.67,.52,.067)
		# Sealed postern and external steps descending into the snow.
		for gx in [-31.0,8.22]:
			for k in 23:
				block(Vector3(gx+(k-11)*.34,-5.75,3.305),Vector3(.32,6.75,.22),.19,.0,.015)
			for y in [-2.7,-4.2,-7.5]:
				block(Vector3(gx,y,3.47),Vector3(7.9,.23,.22),.42,0,.035)
			for x in [-3.5,-.26,.26,3.5]:
				block(Vector3(gx+x,-5.64,3.54),Vector3(.25,6.49,.17),.41,0,.036)
				for rivet in 6:
					block(Vector3(gx+x,-2.82-rivet*1.09,3.67),Vector3(.139,.137,.12),.67,0,.022)
			for side in [-1.,1.]:
				for k in 11:
					block(Vector3(gx+side*3.94,-2.61-k*.634,3.46),Vector3(.62,.63,.98),.63,.18,.075)
			for i in 5:
				block(Vector3(gx+(i-2)*1.75,-1.98,3.42),Vector3(1.74,.82,1.0),.74,.27,.08)
			block(Vector3(gx,-1.44,3.41),Vector3(8.92,.23,1.31),.75,.60,.061)
			for i in 9:
				var x: float = gx + (i-4)*.92
				_drift(Vector3(x,-1.34,3.65),1.39,1.06,weather.randf_range(.08,.17))
				if i in [0,1,3,6,8]:
					_icicles(Vector3(x,-1.39,4.09),.94,weather.randf_range(.62,1.35))
			for step in 10:
				for i in 5:
					block(Vector3(gx+(i-2)*1.58,-8.61-step*.16,3.54+step*.49),Vector3(1.56,.45,.63),.59,.62,.071)
		# The exposed end stones rest on a broad plinth in the drifts.
		for x in [-45.0,-36.0,-27.0,-18.0,-9.0,3.2,13.3,32.1,41.0]:
			block(Vector3(x,-9.65,5.58),Vector3(1.92,4.67,3.71),.64,.27,.096)
			block(Vector3(x,-10.24,7.25),Vector3(1.99,4.63,2.35),.60,.37,.081)
			block(Vector3(x,-8.02,7.34),Vector3(2.05,.51,2.24),.68,.49,.094,.27)
		return _finish()

	func build_landing() -> ArrayMesh:
		rng.seed = 8190
		# Two broken flights with a snow-filled gap. The lower stairs bend
		# away from the cliff, giving the landing an offset silhouette.
		for t in 56:
			var dz := rng.randf_range(-.09,.09)
			var x := -2.6 - t*.389
			var y := 8.45 - t*.228
			if t >= 23:
				x -= 3.93
				y += .79
				dz += smoothstep(23.,39.,t)*2.68
			if t in [24,25,26,27,28,29,30,31]:
				continue
			var height := 6.0 + y
			block(Vector3(x, height*.5-6.44, dz),Vector3(.51,height,3.51),.42,.01,.07)
			for row in 3:
				block(Vector3(x,y,1.23-row*1.23+dz),Vector3(.54,.42,1.24),.54,.74,.078)
			for side in [-1,1]:
				if t%15 < 2 or rng.randf() < .19:
					block(Vector3(x,y+.24,side*1.8+dz),Vector3(.49,.78,.63),.52,.59,.10)
		for j in 96:
			var x := rng.randf_range(-19.5,-15.5)
			var z := rng.randf_range(-2.1,3.35)
			var y := .19 + .33*(x+19.5) + .17*sin(z*1.2)
			var size := rng.randf_range(.27,.79)
			block(Vector3(x,y,z),Vector3(size,1.68,size*.84),.59,.79,.14,rng.randf_range(-.28,.28))
		for at in [Vector3(0,8.43,0),Vector3(-13.15,3.54,0)]:
			# The rubble below the edge sits on the broken retaining wall.
			block(at+Vector3(0.,-5.12,.0),Vector3(4.96,9.94,5.14),.32,.07,.09)
			block(at+Vector3(-2.83,-5.95,.0),Vector3(1.59,8.68,4.63),.38,.37,.14)
			block(at+Vector3(-.74,-6.45,2.38),Vector3(6.91,8.81,1.31),.44,.86,.13)
			for z in 5:
				for x in 5:
					block(at+Vector3(-2.16+x*1.04,0,-2.20+z*1.17),Vector3(1.06,.58,1.19),.44,.53,.10)
			for j in 62:
				var v := rng.randf_range(.16,.69)
				block(at+Vector3(rng.randf_range(-2.5,2.5),.29,rng.randf_range(-2.39,2.35)),
					Vector3(v,v*.49,v*.87),.51,.49,.105,rng.randf_range(-.4,.4))
			for level in 26:
				for x in 5:
					block(at+Vector3(-2.16+x*1.04,-.58-level*.61,2.18),Vector3(1.04,.64,.86),.49,.05,.08)
				for z in 5:
					block(at+Vector3(-2.18,-.58-level*.61,-2.18+z*1.03),Vector3(.86,.64,1.03),.52,.08,.08)
		return _finish()
