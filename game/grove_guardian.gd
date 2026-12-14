extends RefCounted
## Slumbering warden. Original procedural relief in metres, +Z forward.
## Single cached mesh, no collision. Vertex colours encode plate value, brass
## content and polished edges. The microrelief uses existing CC0 ground maps.
const Photos := preload("res://game/ground_photos.gd")
static var _mesh: ArrayMesh

static func build(parent: Node3D) -> void:
	if _mesh == null:
		_mesh = Sculpt.new().make()
	var guardian := MeshInstance3D.new()
	guardian.name = "SlumberingWarden"
	guardian.mesh = _mesh
	parent.add_child(guardian)


class Sculpt:
	const IRON := Color(0.70, 0.02, 0)
	const STEEL := Color(0.87, 0.01, 0.13)
	const BRASS := Color(0.78, 0.88, 0.36)
	const RIM := Color(0.98, 0.09, 0.89)
	const MAIL := Color(0.27, 0, 0)
	const BLACK := Color(0.055, 0, 0)
	const BLADE := Color(0.92, 0, 0.24)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var f := PackedInt32Array()
	var noise := FastNoiseLite.new()

	func make() -> ArrayMesh:
		noise.seed = 43872
		noise.frequency = 1.76
		noise.fractal_octaves = 3
		_cuirass()
		_helm()
		_arm(-1)
		_arm(1)
		_relic()
		_hand()
		for i in n.size():
			n[i] = n[i].normalized()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_COLOR] = c
		arrays[Mesh.ARRAY_INDEX] = f
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://game/grove_armor.gdshader")
		var stone := Photos.material("rock061")
		var grass := Photos.material("grass004")
		if not stone.is_empty() and not grass.is_empty():
			mat.set_shader_parameter("stone", stone[0])
			mat.set_shader_parameter("grain", stone[1])
			mat.set_shader_parameter("moss", grass[0])
			mat.set_shader_parameter("scanned", true)
		mesh.surface_set_material(0, mat)
		return mesh

	func _point(p: Vector3, colour: Color) -> void:
		# Offset all surfaces coherently so seams remain tight where they meet.
		var wear := noise.get_noise_3dv(p)
		v.append(p + Vector3(wear, noise.get_noise_3dv(p + Vector3.UP), noise.get_noise_3dv(p + Vector3.LEFT)) * 0.036)
		n.append(Vector3.ZERO)
		c.append(colour)

	func _face(a: int, b: int, d: int) -> void:
		var normal := (v[d]-v[a]).cross(v[b]-v[a])
		if normal.length_squared() < 0.00000000000001:
			return
		normal = normal.normalized()
		n[a] += normal
		n[b] += normal
		n[d] += normal
		f.append(a)
		f.append(b)
		f.append(d)

	func _join(steps: int) -> void:
		var start := v.size() - 2*steps
		for j in steps:
			var k := start + (j+1)%steps
			var i := start+j
			_face(i, i+steps, k)
			_face(k, i+steps, k+steps)

	func _ends(first: int, steps: int) -> void:
		var last := v.size()-steps
		for j in range(1, steps-1):
			_face(first, first+j, first+j+1)
			_face(last, last+j+1, last+j)

	# Loft elliptical or ridged cross sections. Row = height, half width,
	# half depth, optional forward offset, optional surface override.
	func _shell(t: Transform3D, rows: Array, color: Color, steps := 32, ridge := 0.0, flute := 0.0) -> void:
		var start := v.size()
		for row: Array in rows:
			var z := float(row[3]) if row.size() > 3 else 0.0
			var shade: Color = row[4] if row.size() > 4 else color
			for i in steps:
				var a := TAU*i/steps
				var front := maxf(cos(a),0)
				var fold := 1.0+flute*cos(a*8.0)
				var p := Vector3(row[1]*sin(a)*fold, row[0], row[2]*cos(a)*fold+z)
				p.z += ridge * row[2] * front * pow(1.0-absf(sin(a)), 3.0)
				_point(t*p, shade)
			if v.size() > start+steps:
				_join(steps)
		_ends(start, steps)

	func _frame(at: Vector3, up: Vector3, front := Vector3.BACK) -> Transform3D:
		var y := up.normalized()
		var x := y.cross(front).normalized()
		if x.length_squared() < 0.5:
			x = Vector3.RIGHT
		return Transform3D(Basis(x, y, x.cross(y)), at)

	func _band(t: Transform3D, h: float, x: float, z: float, w: float, shade := BRASS, ridge := 0.0) -> void:
		_shell(t, [[h-w*.5,x-.10,z-.10,0,MAIL],[h-w*.4,x,z],
			[h+w*.35,x,z],[h+w*.5,x-.085,z-.085,0,IRON]], shade, 32, ridge)

	func _boss(at: Vector3, direction: Vector3, r: float, shade := BRASS) -> void:
		_shell(_frame(at,direction,Vector3.UP),[[-r*.38,r,r],[0,r,r],[r*.45,r*.79,r*.79],[r*.61,r*.32,r*.32]],shade,8)

	func _cuirass() -> void:
		var t := Transform3D(Basis.from_euler(Vector3(.21,-.12,-.10)),Vector3(.61,3.9,-.71))
		_shell(t,[[-5,2.8,2.0],[-1,3.23,2.39],[2.2,3.93,2.21],[3.8,2.54,1.53]],MAIL)
		for i in 4:
			var s := 2.88+.15*i
			var p := t.translated_local(Vector3(0,-4.2+i*.94,.05))
			_shell(p,[[0,s-.21,2.4,0,MAIL],[.08,s,2.52,0,RIM],[.18,s,2.57],[.77,s+.21,2.6],[1.12,s,2.4]],IRON,48,.08,.027)
		_shell(t,[[-.63,3.20,2.45,0,MAIL],[-.47,3.5,2.76,0,BRASS],
			[-.33,3.55,2.79],[.61,3.95,2.94],[1.65,4.20,2.78],[2.38,4.16,2.43],
			[3.32,3.62,1.92],[3.66,3.15,1.69],[3.83,2.21,1.52]],IRON,56,.18,.015)
		# Raised collar around the lowered helm.
		var neck := Transform3D(Basis.from_euler(Vector3(.39,-.27,-.15)),Vector3(.43,7.31,.48))
		_shell(neck,[[-1.3,2.42,2.22],[-.65,2.54,2.33],[-.12,2.49,2.26],
			[.54,2.67,2.31],[.61,2.69,2.34,0,RIM],[.68,2.62,2.26,0,BRASS],
			[.68,2.27,1.97,0,MAIL],[.33,2.26,1.97,0,BLACK]],IRON,48)
		_band(neck,-.45,2.58,2.38,.14)

	func _helm() -> void:
		var h := Transform3D(Basis.from_euler(Vector3(.185,-.49,-.25)),Vector3(.41,7.94,2.01))
		_shell(h,[[-1.74,1.04,1.32],[-1.24,1.50,1.64],[-.4,1.77,1.75],
			[.68,1.80,1.74],[1.11,1.58,1.51],[1.51,1.16,1.20],[1.82,.54,.56],[1.88,.17,.21]],BLACK,48)
		# Hood, roll at the brow and deep eye slot.
		_shell(h,[[.29,1.76,1.71,0,BLACK],[.36,1.96,1.97,0,RIM],
			[.47,1.95,1.95,0,STEEL],[.55,1.90,1.82],[.96,1.77,1.72],
			[1.28,1.56,1.51],[1.57,1.26,1.3],[1.81,.83,.94],[1.96,.42,.52],[2.01,.12,.14]],IRON,48,.13)
		# Recess the slot between the brow and the pointed visor.
		_shell(h,[[-.34,1.86,1.91],[-.24,1.86,1.92],[.20,1.84,1.87],[.38,1.81,1.86]],BLACK,48,.31)
		# Pointed visor and layered bevor.
		_shell(h,[[-1.90,.99,1.09,.13,MAIL],[-1.71,1.39,1.45,.1,BRASS],
			[-1.61,1.45,1.61,.08],[-.97,1.71,1.79,.05],[-.50,1.82,1.90,.08],
			[-.35,1.87,1.91,.11,STEEL],[-.26,1.88,1.96,.09,RIM],[-.20,1.77,1.89,.06,MAIL]],IRON,48,.32)
		_band(h,-1.37,1.64,1.79,.13,STEEL,.23)
		for s in [-1.0,1.0]:
			# Temple plates and circular side hinges.
			var side := _frame(h*Vector3(1.77*s,.09,.02),h.basis.x*s,h.basis.y)
			_shell(side,[[-.33,.99,.69],[-.18,1.04,.78],[.02,.76,.71],[.12,.73,.73,0,BRASS],
				[.19,.60,.60,0,MAIL],[.21,.44,.44],[.31,.39,.39,0,RIM],[.33,.29,.29,0,BRASS]],IRON,24)
			for j in 4:
				var a: float = s*(.28+j*.134)
				_boss(h*Vector3(1.77*sin(a),-.76,1.87*cos(a)+.13+pow(1.0-absf(sin(a)),3)*.58),h.basis*Vector3(sin(a),0,cos(a)),.082,BLACK)
		# A forged crest follows the dome, tapering to the point of the visor.
		for j in 23:
			var a := -.04 + j*.099
			var p := Vector3(0,.40+1.60*sin(a),1.88*cos(a)+.21*maxf(0,cos(a)))
			var w := .08 + .10*maxf(0.0,cos(a))
			for q in [Vector2(-1,-.13),Vector2(-1,.01),Vector2(0,.10),Vector2(1,.01),Vector2(1,-.13)]:
				_point(h*(p+Vector3(q.x*w,q.y*sin(a),q.y*cos(a))),BRASS if q.x == 0 else RIM)
			if j:
				_join(5)

	func _arm(s: float) -> void:
		var shoulder := Vector3(.54+4.34*s,6.43+.31*s,-.75+.56*s)
		var elbow := Vector3(.53+5.36*s,1.28,1.31)
		var arm := _frame(elbow, shoulder-elbow)
		_shell(arm,[[-1.2,1.12,1.14],[0,1.4,1.39],[4.32,1.62,1.64],[5,1.39,1.5]],MAIL)
		for j in 4:
			var r := 1.54 + j*.18
			var t := arm.translated_local(Vector3(0,.58+j*.89,0))
			_shell(t,[[0,r-.16,r-.16,0,MAIL],[.10,r,r*.97,0,STEEL],[.24,r,r],
				[.98,r+.01,r+.03],[1.13,r-.15,r-.12]],IRON,32,.07)
		var shoulder_plate := Transform3D(Basis.from_euler(Vector3(.10+s*.14,s*.14,s*.27)),shoulder)
		_shell(shoulder_plate,[[-1.23,2.29,2.23,0,MAIL],[-1.16,2.61,2.64,0,BRASS],
			[-1.02,2.69,2.68,0,RIM],[-.86,2.55,2.55],[-.13,2.56,2.66],[.46,2.44,2.59],
			[1.05,2.19,2.31],[1.44,1.96,2.06],[1.83,1.55,1.73],[2.14,1.11,1.33],
			[2.31,.55,.84],[2.38,.12,.23]],STEEL,48,.04)
		_band(shoulder_plate,1.23,2.22,2.36,.15,BRASS,.04)
		_band(shoulder_plate,1.03,2.26,2.40,.085,STEEL,.04)
		for j in 9:
			var a := .34*(j-4)
			_boss(shoulder_plate*Vector3(sin(a)*2.59,-.72,2.68*cos(a)+.095*maxf(0,cos(a))),shoulder_plate.basis*Vector3(sin(a),0,cos(a)),.10)
		# Vambrace sweeps from a layered elbow to the wrist.
		var wrist := Vector3(-3.83,4.96,3.39) if s < 0 else Vector3(2.48,.53,3.54)
		var arm_len := wrist.distance_to(elbow)
		var forearm := _frame(elbow,wrist-elbow)
		_shell(forearm,[[-1.20,.43,.62],[-.84,1.05,1.13],[-.54,1.51,1.43],[.24,1.69,1.46],
			[.65,1.57,1.41,0,STEEL],[.79,1.33,1.29,0,MAIL],[arm_len,1.19,1.01]],IRON)
		_shell(forearm,[[.84,1.41,1.38,0,MAIL],[1.03,1.59,1.51,0,BRASS],
			[1.37,1.57,1.48],[arm_len-.73,1.19,1.16],[arm_len,1.24,1.17,0,STEEL]],IRON,40,.10,.039)
		_band(forearm,arm_len-.31,1.33,1.29,.24,BRASS,.10)

	func _relic() -> void:
		# Sunk ceremonial slab. A split fuller and a thin brass line catch the sunlight.
		var lower := Vector3(-8.05,-.56,7.75)
		var upper := Vector3(-3.12,4.67,4.18)
		var length := upper.distance_to(lower)
		var pillar := _frame(lower,upper-lower,Vector3(0,.53,1))
		var profile := [
			[-1,-.10,IRON],[-.99,.03,STEEL],[-.83,.20,RIM],[-.79,.21,RIM],
			[-.75,.23,STEEL],[-.25,.26,BLADE],[-.20,.20,MAIL],[-.15,.13,MAIL],
			[-.06,.13,BLACK],[0,.15,BRASS],[.06,.13,BLACK],[.15,.13,MAIL],[.20,.20,MAIL],
			[.25,.26,BLADE],[.75,.23,STEEL],[.79,.21,RIM],[.83,.20,RIM],[.99,.03,STEEL],
			[1,-.10,IRON],[.79,-.38,IRON],[-.78,-.38,IRON]]
		var start := v.size()
		for row in 25:
			var t := row/24.0
			for pair: Array in profile:
				var x: float = pair[0]*(1.25+t*.35)
				if absf(pair[0]) >= .79:
					x *= 1.0-.07*pow(absf(sin(row*11.43+signf(x))),8)
				_point(pillar*Vector3(x,t*length,pair[1]),pair[2])
			if row:
				_join(profile.size())
		_ends(start,profile.size())
		var quillon := _frame(upper-pillar.basis.y*.64,pillar.basis.x,pillar.basis.z)
		_shell(quillon,[[-2.52,.29,.30,.39,BRASS],[-2.16,.47,.41,.18],[-1.82,.41,.54,.05],
			[-1.45,.44,.49,0,BRASS],[-.63,.41,.49],[0,.66,.62],[.63,.41,.49],
			[1.45,.44,.49,0,BRASS],[1.82,.41,.54,.05],[2.16,.47,.41,.18],[2.52,.29,.30,.39,BRASS]],IRON,12)
		for s in [-1.0,1.0]:
			_band(quillon,1.75*s,.48,.58,.18,BRASS)
		_shell(pillar,[[length-.6,.51,.53],[length,.39,.42],[length+1.62,.39,.4],[length+1.78,.56,.49,0,BRASS]],MAIL,16)

	func _hand() -> void:
		# Fingers curl over the guard. Every joint has a dark liner and overlapping lames.
		var palm := Transform3D(Basis.from_euler(Vector3(.24,.30,-.12)),Vector3(-3.16,5.22,4.27))
		_shell(palm,[[-.85,1.34,.80],[-.61,1.69,1.17],[-.02,1.83,1.23],[.47,1.59,1.11],[.8,1.08,.86],[.90,.35,.27]],IRON,32,.02,.04)
		for j in 4:
			var k := j-1.5
			var root := palm*Vector3(k*.78,.23-.09*absf(k),.87-absf(k)*.14)
			var bend := root+Vector3(.46+k*.085,-.54,.68)
			var mid := bend+Vector3(.28,-.71+.073*absf(k),.15)
			var tip := mid+Vector3(.12,-.64+.10*absf(k),-.28)
			_digit([root,bend,mid,tip],.414-.026*absf(k))
		_digit([palm*Vector3(1.07,.09,-.46),palm*Vector3(1.79,-.24,-.12),palm*Vector3(1.83,-.95,.28)],.47)

	# The other gauntlet has fallen palm-down into the undergrowth.
		var fallen := Transform3D(Basis.from_euler(Vector3(.14,-.93,.17)),Vector3(1.73,.43,4.17))
		_shell(fallen,[[-.66,1.13,.97],[-.33,1.54,1.01],[.24,1.66,1.05],[.59,1.51,1.02],
			[.74,1.49,.94,0,BRASS],[.89,1.14,.73],[.98,.51,.34]],IRON,32)
		for j in 4:
			var k := j-1.5
			var knuckle := fallen*Vector3(k*.77,.32,.56)
			var bend := fallen*Vector3(k*.81,.22,1.33-.17*absf(k))
			var mid := fallen*Vector3(k*.84,-.05,2.04-.21*absf(k))
			var tip := fallen*Vector3(k*.88,-.43,2.57-.29*absf(k))
			_digit([knuckle,bend,mid,tip],.41-.018*absf(k))
		_digit([fallen*Vector3(-1.17,.14,-.32),fallen*Vector3(-1.78,.05,.23),fallen*Vector3(-2.00,-.19,.95)],.47)

	func _digit(joints: Array, r: float) -> void:
		for j in range(1,joints.size()):
			var from: Vector3 = joints[j-1]
			var to: Vector3 = joints[j]
			var joint := _frame(from,to-from)
			var length := from.distance_to(to)
			_shell(joint,[[-.39,r*.81,r*.84,0,MAIL],[-.23,r,r,.04,STEEL],[.02,r,r*1.19,.04],
				[length*.65,r*.88,r*.97,.02],[length*.74,r*.92,r*.97,.02,BRASS],
				[length*.88,r*.78,r*.83,0,IRON],[length,r*.60,r*.65,0,MAIL]],STEEL,12,.09)
			r *= .88

