extends RefCounted
## The wall's buried sentry. Original geometry built in metres around the
## snow line, facing +Z. One shared draw surface, no collision or physics.

const BONE := Color("807868")
const OLD := Color("685e51")
const IRON := Color("434241")
const TRIM := Color("79614a")
const SHADE := Color("2c2926")
const HEAD := Vector3(-0.55, 5.97, 1.87)

static var _mesh: ArrayMesh

static func build(parent: Node3D) -> void:
	if _mesh == null:
		_mesh = Sculpt.new().make()
	var model := MeshInstance3D.new()
	model.name = "BuriedSentry"
	model.mesh = _mesh
	parent.add_child(model)


class Sculpt:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var palette := PackedColorArray()
	var indices := PackedInt32Array()
	var noise := FastNoiseLite.new()
	var skull := Basis.from_euler(Vector3(0.084, 0.327, 0.03))

	func make() -> ArrayMesh:
		noise.seed = 50614
		noise.frequency = 2.95
		noise.fractal_octaves = 3
		_cranium()
		_jaw()
		_chest()
		_arms()
		_armour()
		_remnants()
		for i in normals.size():
			normals[i] = normals[i].normalized()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = palette
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := ShaderMaterial.new()
		mat.shader = Shader.new()
		mat.shader.code = SURFACE
		mesh.surface_set_material(0, mat)
		return mesh

	func _vertex(p: Vector3, color: Color, size: float) -> void:
		var grain := noise.get_noise_3dv(p)
		points.append(p + size * Vector3(grain, noise.get_noise_3dv(p + Vector3.UP), noise.get_noise_3dv(p + Vector3.LEFT)))
		normals.append(Vector3.ZERO)
		palette.append(color.darkened(maxf(0, grain * 0.36)))

	func _tri(a: int, b: int, c: int) -> void:
		var n := (points[c] - points[a]).cross(points[b] - points[a])
		if n.length_squared() < 0.00000000001:
			return
		normals[a] += n
		normals[b] += n
		normals[c] += n
		indices.append(a)
		indices.append(b)
		indices.append(c)

	# Join neighbouring cross sections, closing the angular seam.
	func _join(n: int) -> void:
		var start := points.size() - n * 2
		for j in n:
			var i := start + j
			var k := start + (j + 1) % n
			_tri(i, i + n, k)
			_tri(k, i + n, k + n)

	# Sweep a tapered oval section along the bone's centreline.
	func _bone(path: Array, widths: Array, col: Color, flat := 1.0, sides := 8, up := Vector3.UP) -> void:
		var start := points.size()
		for i in path.size():
			var t: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
			var axis := t.cross(up).normalized()
			if axis.is_zero_approx():
				axis = t.cross(Vector3.RIGHT).normalized()
			var lateral := t.cross(axis)
			var radius: float = widths[i]
			for j in sides:
				var theta := TAU * j / sides
				var offset := axis * cos(theta) * flat + lateral * sin(theta)
				_vertex(path[i] + offset * radius, col, minf(0.067, radius * 0.28))
			if i:
				_join(sides)
		var end := points.size() - sides
		for j in range(1, sides - 1):
			_tri(start, start + j, start + j + 1)
			_tri(end, end + j + 1, end + j)

	func _bulge(p: Vector3, r: Vector3, col: Color, spin := Basis.IDENTITY, sides := 10) -> void:
		for i in 7:
			var v := lerpf(-1.47, 1.47, i / 6.0)
			for j in sides:
				var u := TAU * j / sides
				var q := Vector3(sin(u) * cos(v), sin(v), cos(u) * cos(v))
				_vertex(p + spin * (q * r), col, minf(r.length() * 0.072, 0.08))
			if i:
				_join(sides)
		var base := points.size() - sides * 7
		for j in range(1, sides - 1):
			_tri(base, base + j, base + j + 1)
			_tri(base + sides * 6, base + sides * 6 + j + 1, base + sides * 6 + j)

	func _head(x: float, y: float, z: float) -> Vector3:
		return HEAD + skull * Vector3(x, y, z)*.93

	func _cranium() -> void:
		# Each section defines height, half width, occiput and face depth.
		# More rings at the cheek, brow and temples hold the orbital rims.
		const PROFILE := [
			Vector4(-1.17,0.48,0.62,1.30), Vector4(-1.08,0.62,0.50,1.38),
			Vector4(-0.88,0.67,0.34,1.36), Vector4(-0.75,0.87,-0.24,1.31),
			Vector4(-0.62,1.12,-0.74,1.28), Vector4(-0.48,1.15,-1.03,1.30),
			Vector4(-0.20,1.14,-1.30,1.32), Vector4(0.07,1.16,-1.43,1.36),
			Vector4(0.31,1.23,-1.53,1.32), Vector4(0.61,1.26,-1.49,1.23),
			Vector4(0.90,1.19,-1.37,1.10), Vector4(1.17,1.01,-1.12,0.91),
			Vector4(1.36,0.76,-0.87,0.65), Vector4(1.48,0.44,-0.58,0.35),
			Vector4(1.54,0.10,-0.21,0.00)]
		const N := 84
		for row in 58:
			var y := lerpf(-1.17, 1.54, row / 57.0)
			var band := 1
			while band < PROFILE.size() - 1 and PROFILE[band].x < y:
				band += 1
			var section: Vector4 = PROFILE[band - 1].lerp(PROFILE[band], inverse_lerp(PROFILE[band - 1].x, PROFILE[band].x, y))
			for j in N:
				var phi := TAU * j / N - PI
				phi *= 0.54 + absf(phi) * 0.46 / PI
				var x := section.y * sin(phi)
				var mid := (section.w + section.z) * 0.5
				var z := mid + (section.w - mid) * cos(phi)
				var tint := BONE
				if cos(phi) > 0:
					var ax := absf(x)
					var eye := Vector2((ax - 0.542) / 0.392, (y + 0.228 - (ax - 0.54) * 0.093) / 0.345)
					var rim := pow(absf(eye.x), 2.4) + pow(absf(eye.y), 2.4)
					var nose := Vector2(ax / clampf(0.076 - (y + 0.39) * 0.306, 0.048, 0.22), (y + 0.665) / 0.273)
					var pit := minf(rim, nose.length_squared())
					var hollow := 1.0 - smoothstep(0.39, 1.18, pit)
					var brow := exp(-pow((y - 0.12) * 7.0, 2)) * (1.0 - smoothstep(0.79, 1.08, ax))
					var bridge := exp(-pow(x * 5.6, 2) - pow((y + 0.30) * 2.7, 2))
					var cheek := exp(-pow((ax - 0.89) * 5.7, 2) - pow((y + 0.54) * 5.6, 2))
					var temple := exp(-pow((ax - 1.05) * 7.0, 2) - pow((y + 0.06) * 3.1, 2))
					z += 0.095 * brow + 0.215 * bridge + 0.228 * cheek - 0.106 * temple
					z -= hollow * (0.62 if rim < nose.length_squared() else 0.46)
					tint = tint.darkened(0.96 * (1.0 - smoothstep(0.62, 1.3, pit)))
				_vertex(_head(x, y, z), tint, 0.042)
			if row:
				_join(N)
		var end := points.size() - N
		for j in range(1, N - 1):
			_tri(0, j, j + 1)
			_tri(end, end + j + 1, end + j)

	func _jaw() -> void:
		_bulge(_head(0,-1.29,0.87), Vector3(0.50,0.23,0.32), SHADE, skull)
		for s in [-1.0, 1.0]:
			# Zygomatic arch, ascending ramus and mandible.
			_bone([_head(0.84*s,-0.53,1.04),_head(1.10*s,-0.54,0.76),_head(1.20*s,-0.46,0.38),
				_head(1.15*s,-0.37,-0.06)], [0.146,0.151,0.091,0.12], BONE,0.77)
			_bone([_head(0.91*s,-0.65,0.09),_head(0.96*s,-0.87,0.21),_head(0.87*s,-1.36,0.27),
				_head(0.71*s,-1.54,0.68),_head(0.44*s,-1.62,1.06),_head(0,-1.64,1.24)],
				[0.11,0.17,0.19,0.15,0.16,0.184], OLD,0.78,10,Vector3.BACK)
			for i in 6:
				var a := (0.5 + i) * 0.237
				var w := 0.091 - 0.014 * sin(a)
				if not (s < 0 and i == 2):
					_bulge(_head(s * 0.59 * sin(a),-1.18,0.73+0.578*cos(a)),
						Vector3(w,0.138 + 0.015 * cos(a*5),0.095), Color("ad9e86"),skull,6)
				if not (s > 0 and i == 1):
					_bulge(_head(s * 0.54 * sin(a),-1.441+0.038*sin(a),0.68+0.601*cos(a)),
						Vector3(w,0.102,0.08), BONE,skull,6)

	func _chest() -> void:
		# The spine leans back, the rib cage slumps toward the left shoulder.
		for i in 14:
			var t := i / 13.0
			_bulge(Vector3(-0.38*t, -0.35+5.44*t, 1.48-0.53*t),Vector3(0.395,0.254,0.41), OLD)
		for s in [-1.0,1.0]:
			_bone([Vector3(-0.18,4.07,2.93),Vector3(0.64*s-0.20,4.34,2.88),Vector3(1.42*s-0.19,4.45,2.47),
				Vector3(2.22*s-0.20,4.30+0.21*s,2.21),Vector3(2.71*s-0.20,4.18+0.22*s,1.71)],
				[0.20,0.16,0.118,0.144,0.23],BONE,0.95)
			_bulge(Vector3(1.69*s-0.18,3.25,0.989),Vector3(1.02,1.47,0.41),SHADE,Basis(Vector3.BACK,-0.24*s))
			for j in 9:
				var h := 4.34 - j * 0.454
				var width := 1.33 + 1.09 * sin(0.49 + 0.274 * j)
				var path := []
				var radii := []
				var broken: bool = (j == 4 and s < 0) or (j == 3 and s > 0) or j > 5
				var arc := (0.72 + 0.105 * sin(j + s)) if broken else 0.98
				for i in 19:
					var u := float(i) / 18.0
					var a := arc * PI * u
					var down := 0.67 * (0.5 - 0.5*cos(a)) + 0.29*sin(a) - 0.34*pow(u,5)
					var p := Vector3(-0.056*h + s * width * sin(a), h - down + s*0.20*sin(a),
						2.52 - 0.124*h - (1.11 + 0.365*sin(0.22*j))*cos(a))
					if not broken and i >= 15:
						var f := smoothstep(14.0,18.0,i)
						p.z = lerpf(p.z,3.89 - 0.202*p.y,f)
						p.x = lerpf(p.x,-0.056*h+0.032*s,f)
						p.y += f*maxf(0, (j - 4) * 0.30)
					p.y += sin(3.1*a + j*1.33 + s)*.051
					if broken:
						p.y -= .24*pow(u,4.)
					path.append(p)
					radii.append(0.137 + 0.043*sin(a) + 0.027*sin(j + 1.47*a) + 0.044*pow(u,4))
				_bone(path, radii, BONE if j%3 else Color("897e6d"),0.62,7)
		_bone([Vector3(-0.236,4.32,3.00),Vector3(-0.213,3.87,3.17),Vector3(-0.17,3.45,3.31),
			Vector3(-0.15,2.65,3.53),Vector3(-0.13,2.14,3.69),Vector3(-0.10,1.58,3.76)],
			[0.32,0.314,0.208,0.228,0.175,0.069],BONE,0.41,10,Vector3.RIGHT)

	func _arms() -> void:
		for s in [-1.0,1.0]:
			var shoulder := Vector3(2.67*s-0.2,4.06+0.2*s,1.75)
			var elbow := Vector3(3.24*s-0.20,0.62+0.37*s,2.24+0.313*s)
			var wrist := Vector3(2.93*s-0.72,-1.65+0.23*s,3.94)
			_bulge(shoulder,Vector3(0.515,0.468,0.48), OLD)
			_bone([shoulder,shoulder+Vector3(-0.28*s,-0.25,-0.45),
				shoulder+Vector3(-0.83*s,-0.63,-0.88)], [0.282,0.213,0.22],OLD)
			_bone([shoulder, shoulder.lerp(elbow,0.13),shoulder.lerp(elbow,0.28),shoulder.lerp(elbow,0.66),
				shoulder.lerp(elbow,0.89),elbow], [0.397,0.365,0.25,0.207,0.278,0.358], BONE,0.92,11,Vector3.BACK)
			for k in [-1.0,1.0]:
				var d := Vector3(0.168*k, 0.082*k, 0)
				_bulge(elbow + d,Vector3(0.248,0.251,0.22),OLD)
				_bone([elbow+d,elbow.lerp(wrist,0.195)+1.12*d,elbow.lerp(wrist,0.68)+d,wrist+d],
					[0.201,0.141,0.116,0.194],BONE,0.84)
			# The hands are buried below the snow line. Remnants of a mantle
			# lodge between the clavicles, trailing down to the elbows.
			for j in (3 if s < 0.0 else 8):
				var f := float(j)/7.0
				var d := Vector3(.33*s*cos(f*PI),.15*sin(f*17.),.43*sin(f*PI))
				var p := shoulder + d
				var fall := lerpf(.45,1.23, f*f) if s > 0. else .39+.29*sin(f*11.2)
				var path := [p + Vector3(-1.64*s,.27,-.29),p + Vector3(-.99*s,.38,.05),
					p + Vector3(-.15*s,.31,.09),p + Vector3(.35*s,-.12,.20)]
				for k in range(1,7):
					var t := float(k)*fall/6.
					path.append(p.lerp(elbow+d,t) + Vector3(s*(.33+.16*sin(t*11. + f*4.3)),.0,.37+.23*sin(f*8. + t*6.)))
				_bone(path,[.12,.18,.24,.21,.27,.20,.24,.16,.17,.057],IRON.lerp(OLD,.27*f),.54,7)
			# Ragged skirts of iron plates run from the broken shoulder to the
			# snow. Their widths overlap even where the elbow has fallen out.
			for j in (2 if s < 0. else 4):
				var u := float(j)/5.
				var rim := shoulder + Vector3(s*(u-.31)*1.27,.14*sin(11.3*u),.54 + .53*sin(u*PI))
				var hem := elbow + Vector3(s*(u-.67)*1.86,-.91-u,.63+1.38*sin(u*PI))
				if s < 0.0:
					hem = rim.lerp(hem,.29+.07*j)
				var path := []
				for i in 9:
					var t := float(i)/8.
					path.append(rim.lerp(hem,t)+ Vector3(.17*sin(5.8*t+12.*u),.17*cos(t*14+u),.23*sin(t*13.+u*7.)))
				_bone(path,[.24,.35,.38,.27,.37,.32,.38,.24,.07],IRON.lerp(OLD,.51*u),.48,8,Vector3.RIGHT)

	func _remnants() -> void:
		# Rusted strips hanging beside the bare arm, and the folded,
		# crushed lower plate protruding through the drift at the hip.
		for i in 5:
			var x := -3.67 + .173*i
			var tip := .18+.17*sin(i*8.13)
			_bone([Vector3(x+.45,3.79,1.85),Vector3(x+.09,2.95,2.01),
				Vector3(x-.13,1.96,2.16),Vector3(x-.24,tip,2.43+.13*i)],
				[.157,.099,.081,.026],IRON.lerp(OLD,i*.16),.52,6,Vector3.RIGHT)
		var rng := RandomNumberGenerator.new()
		rng.seed = 17984
		for j in 8:
			var path := []
			var widths := []
			for k in 9:
				var t := float(k)/8.0
				var x := -.66+.28*j+.091*sin(j+2.*t)-.47*t
				var bulge := 1.-pow((j-3.5)/3.5,2.)
				var p := Vector3(x,2.36-2.49*t-.64*t*t+.47*bulge,3.64-.26*x+(1.79+.74*bulge)*t)
				p.y += .21*sin(t*6.+j*.75)+rng.randf_range(-.09,.09)
				p.z += .25*cos(j*1.84+t*4.)
				path.append(p)
				widths.append(rng.randf_range(.17,.28))
			_bone(path,widths,IRON.lerp(OLD,rng.randf_range(.12,.63)),.53,8,Vector3.RIGHT)
			for k in [2,5]:
				_bulge(path[k]+Vector3(0.,.19,.08),Vector3(.097,.096,.09),TRIM,Basis.IDENTITY,6)
		# The fluted fauld buckled when it hit the snow. Fold its lower
		# end under the drift and break away the outside corner.
		for band in 7:
			var t := band/6.
			var fold := []
			var thickness := []
			for i in 12:
				var u := i/11.
				var crest := sin(u*PI)
				var p := Vector3(-.96+u*1.86-.73*t,1.88-2.08*t+.54*crest,4.34+1.42*t+.17*crest)
				p.y -= .69*t*maxf(0.,1.-3.6*absf(u-.81))
				p.z -= .43*t*pow(u,3.)
				p += Vector3(.09,.13,.12)*rng.randf_range(-1.,1.)
				fold.append(p)
				thickness.append(.24+rng.randf_range(.0,.13))
			_bone(fold,thickness,IRON.lerp(OLD,.25+.11*band),.77,9,Vector3.BACK)
			for i in [2,4,8]:
				_bulge(fold[i]+Vector3(0.,.20,.21),Vector3(.079,.094,.14),TRIM,Basis.IDENTITY,6)
		# Broken links of the mantle clasp run across the clavicle.
		for j in 22:
			var t := float(j)/21.
			var link := Vector3(-2.58+4.65*t,4.19-.45*sin(t*PI)+.36*t,2.78+.61*sin(t*PI))
			var loop := []
			var width := []
			for i in 9:
				var angle := TAU*i/8.
				loop.append(link+Vector3(.147*cos(angle),.064*sin(angle),.087*sin(angle+PI*.5*(j%2))))
				width.append(.041)
			_bone(loop,width,TRIM.lerp(IRON,rng.randf()),1.,5,Vector3.UP)

	func _armour() -> void:
		# Remnants of a riveted, overlapping iron pauldron on one shoulder.
		var center := Vector3(2.41,3.94,1.72)
		for tier in 4:
			var edge := []
			var trim := []
			for row in 5:
				var a := 0.12 + tier*0.44 + row*0.148
				var span := 1.19 - tier*0.06 + 0.039*sin(a*5)
				for i in 27:
					var phi := -0.97 + i * 0.169
					var ring := Vector3(0.959*sin(phi)*sin(a),0.977*cos(a),1.14*cos(phi)*sin(a))
					var p := center + ring*span + Vector3(0.123*tier,-0.073*tier,0)
					if i == 0 or i == 26:
						p.y -= 0.145*sin(i*3.0 + tier*2.27 + row*5.91)
					_vertex(p, IRON.lightened(0.035 * (tier % 2)), 0.109)
					if row == 4:
						edge.append(p)
						trim.append(0.055)
					if row and i:
						var k := points.size() - 1
						_tri(k-28,k-27,k)
						_tri(k-28,k,k-1)
			_bone(edge,trim,TRIM,0.89,6)
			for i in range(2,26,5):
				_bulge(edge[i], Vector3(0.097,0.090,0.089),TRIM,Basis.IDENTITY,6)
		# Bent iron bands still hang from the opposite upper arm.
		for j in 3:
			var path := []
			var radii := []
			for i in 17:
				var a := -1.91 + i*0.318
				path.append(Vector3(-3.12 - j*0.128 + 0.457*sin(a),3.28-j*0.36+0.143*sin(a),1.86+0.449*cos(a)))
				radii.append(0.157)
			_bone(path,radii,IRON,0.44)


# Weathering is evaluated in object space so it remains fixed even when the
# endless level is re-centered. Vertex tint includes the cavities' occlusion.
const SURFACE := """
shader_type spatial;
render_mode cull_disabled;
varying vec3 local;
varying float slope;
float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}
float grain(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f*f*(3.0-2.0*f);
	vec3 k = vec3(0., 1., 0.);
	return mix(mix(mix(hash3(i),hash3(i+k.yxx),f.x),
		mix(hash3(i+k.xyx),hash3(i+k.yyx),f.x),f.y),
		mix(mix(hash3(i+k.xxy),hash3(i+k.yxy),f.x),
		mix(hash3(i+k.xyy),hash3(i+vec3(1.)),f.x),f.y),f.z);
}
void vertex() {
	local = VERTEX;
	slope = (MODEL_NORMAL_MATRIX * NORMAL).y;
}
void fragment() {
	float a = grain(local*2.5);
	float b = grain(local*9.5);
	float c = grain(local*27.5);
	float grit = 0.49*a + 0.33*b + 0.18*c;
	float stain = smoothstep(0.22,0.62,grit);
	float fissure = smoothstep(0.005,0.063,abs(a+0.19*b+0.035*c-0.581));
	float dust = smoothstep(1.004,1.312,slope+grit*0.42 + (b-0.42)*0.37);
	dust *= smoothstep(0.17,0.335,COLOR.r);
	float recess = smoothstep(0.52,2.63,local.z);
	vec3 dry = COLOR.rgb * (0.44+0.59*stain+0.35*(c-0.5)) * (0.73 + 0.27*fissure);
	dry *= 1.-.26*smoothstep(4.7,5.8,local.y)*(1.-smoothstep(-.8,.5,local.x));
	dry *= mix(0.56,1.0,max(recess, smoothstep(4.25,5.5,local.y)));
	dry *= .67 + .33*smoothstep(.44,2.78,local.y);
	dry *= .83 + .17*smoothstep(3.7,5.4,local.y);
	float crown = smoothstep(5.4,7.24,local.y);
	float rime = smoothstep(.29,.83,slope+.25*b)*smoothstep(.52,.84,b+.26*c);
	vec3 worn = dry*vec3(.84,.872,.903);
	float rust = (1.-smoothstep(.24,.42,COLOR.r)) * smoothstep(.41,.73,grit);
	worn *= mix(vec3(1.),vec3(1.29,.97,.77),rust);
	worn *= mix(.79,1.04,smoothstep(-.55,.60,local.x+grit*.39))*mix(1.,1.24,crown);
	ALBEDO = mix(worn,vec3(0.73,0.79,0.851) * (0.89+0.12*c),dust*0.33);
	EMISSION = dry*.094 + rime*vec3(.17,.19,.22)*(1.-crown);
	ROUGHNESS = 0.73 + 0.19*b;
	SPECULAR = 0.22;
}
"""
