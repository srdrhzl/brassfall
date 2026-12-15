extends RefCounted
## The chancel, roofless arcade and ruined entry are permanently outside the arena.
## Geometry and material are reused between the menu flyover and a live run.

const Photos := preload("res://game/ground_photos.gd")
static var abbey: ArrayMesh


static func build(parent: Node3D) -> void:
	if abbey == null:
		abbey = Mason.new().build_mesh()
		var material := ShaderMaterial.new()
		material.shader = preload("res://game/grove_stone.gdshader")
		var rock := Photos.material("rock061")
		var grass := Photos.material("grass004")
		if not rock.is_empty():
			material.set_shader_parameter("cliff", rock[0])
			material.set_shader_parameter("relief", rock[1])
		if not grass.is_empty():
			material.set_shader_parameter("turf", grass[0])
		abbey.surface_set_material(0, material)
	var shell := MeshInstance3D.new()
	shell.name = "SunkenAbbey"
	shell.mesh = abbey
	parent.add_child(shell)


class Mason:
	var rng := RandomNumberGenerator.new()
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var origin := Vector3.ZERO
	var frame := Basis.IDENTITY

	func build_mesh() -> ArrayMesh:
		rng.seed = 374259
		origin = Vector3(11,0,-5.58)
		frame = Basis(Vector3.UP, -.217)
		_entry()
		# A back wall in partial shadow behind the arches, with a collapsed west wing.
		rng.seed = 185406
		for i in 12:
			var x := -44.0 + i * 7.8
			origin = Vector3(x,0,-24.8+sin(x*.21)*1.15)
			frame = Basis(Vector3.UP, rng.randf_range(-.19,.22))
			var h := rng.randf_range(7.4,15.6) if i not in [1,3,9] else 3.8
			_wall(-4.4,4.4,0.0,h,1.2,.53)
		for i in 13:
			var x := -43.8 + 7.25*i
			origin = Vector3(x,0,-20.7+sin(x*.25)*1.25)
			frame = Basis(Vector3.UP, -.22*cos(x*.25))
			_arcade(i)
		# Broken outlying piers disappear into the forest on either side.
		for remnant: Vector4 in [
			Vector4(-39,-8.1,5.3,-.33),Vector4(-28,-12.3,8.3,.4),
			Vector4(-24.1,-7.6,9.3,-.52),Vector4(20.7,-12.3,7.7,.46),
			Vector4(25.9,-7.6,4.6,.39),Vector4(37.3,-11.3,6.1,-.61)]:
			origin = Vector3(remnant.x,0,remnant.y)
			frame = Basis(Vector3.UP, remnant.w)
			_wall(-2.5,2.5,0,remnant.z*.59,1.4,.78)
			_pier(-.55,remnant.z,.65,false)
		_west_wing()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh

	func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
		var start := points.size()
		var n := frame * (b-a).cross(c-a).normalized()
		for p: Vector3 in [a,b,c,d]:
			points.append(origin+frame*p)
			normals.append(n)
			colors.append(tint)
		indices.append_array(PackedInt32Array([start,start+2,start+1,start,start+3,start+2]))

	func _entry() -> void:
		# The recessed portal has a floor, a deep light trap, and cylindrical reveals.
		_stone(Vector3(0,3.02,-4.7),Vector3(6.3,6.52,1.),.092,0.)
		_stone(Vector3(0,.014,-2.74),Vector3(4.95,.15,5.02),.13,0.)
		# Diminishing ribs lead the eye from the sill into the dark nave.
		for i in 3:
			var z := -1.45-i*1.22
			var r := 1.75-i*.15
			_arc(r,4.48,.46,z,.62,.42-i*.08,7)
			for side: float in [-1.,1.]:
				_column(side*(r+.05),z,4.51,.21,.42-i*.07)
			_stone(Vector3(0,.14+i*.085,z),Vector3(3.8,.23,1.25),.26-i*.05,.35)
		for side: float in [-1.,1.]:
			_stone(Vector3(side*2.46,3.5,-2.7),Vector3(1.05,8.,4.5),.095,0.)
			for i in 8:
				_stone(Vector3(side*2.57,i*.60+.24,-.79),Vector3(1.29,.62,1.56),.58,.34)
			for i in 3:
				var z := -.77 + i * .46
				var radius := 1.88 + .22*i
				_column(side*radius,z,4.56,.148+.043*i,.30+.26*i)
			_pier(side*3.24,11.65 if side < 0 else 8.14,-.63,true)
			if side < 0:
				_wall(-4.53,-2.53,-1.74,8.4,2.,.84)
			else:
				_wall(2.54,4.83,-1.74,6.16,2.,.81)
		# The spandrels hug the outer arc rather than covering the opening.
		for i in 7:
			var top := 4.5 + i * .58
			var inner := sqrt(maxf(0.,4.38*4.38-(top-4.5)*(top-4.5)))-1.69
			for side: float in [-1.,1.]:
				var w := 3.59-inner
				_stone(Vector3(side*(inner+w*.5),top+.3,-.97),Vector3(w,.65,1.53),.75,.48)
		# The upper vault has collapsed between the two standing pinnacles.
		_wall(-3.08,3.12,-1.21,.77,1.83,.56,8.18)
		_wall(-3.81,-1.49,-1.73,2.24,1.9,.79,8.58)
		_wall(1.28,3.68,-.98,1.22,1.66,.92,8.54)
		for side: float in [-1.,1.]:
			var x := side * (2.91 if side < 0. else 2.25)
			var h := 17.9 if side < 0. else 16.3
			_wall(x-.80,x+.76,-1.62,h-8.9,1.96,.70,8.85)
			_column(x,-.39,h,.33,.91)
			_column(x+.51,-.62,h-.92,.18,.86)
			_column(x-.53,-.73,h*.83,.16,.78)
			for y: float in [10.22,11.94,14.1]:
				_stone(Vector3(x,y,-.70),Vector3(1.56,.31,1.54),.9,.56)
				_stone(Vector3(x,y+.22,-.65),Vector3(1.78,.15,1.73),1.,.84)
				_ivy(Vector3(x+side*.59,y+.29,.19),rng.randf_range(1.9,4.3),4)
			_ivy(Vector3(x-.52,h-.22,-.25),h*.46,4)
			_ivy(Vector3(x*.80,9.29,.26),3.1,5)
		_arc(1.87,4.56,.88,-2.09,3.85,.20,11)
		_arc(1.83,4.56,.25,-.45,.89,.75,10)
		_arc(2.08,4.56,.34,.08,.54,.97,9)
		_arc(2.42,4.56,.14,.05,.58,.86,15)
		_arc(2.57,4.56,.43,-.08,.48,.84,10)
		_stone(Vector3(0.,8.38,.006),Vector3(.66,.96,.89),.83,.62)
		_ivy(Vector3(-2.44,7.33,.29),2.24,5)
		_ivy(Vector3(1.56,7.62,.39),1.91,4)
		_ivy(Vector3(.16,8.9,.44),1.02,3)
		for k in 12:
			_grass(Vector3(rng.randf_range(-.34,.34),8.79,rng.randf_range(-.19,.31)),.23)
		# Buried threshold and the collapsed springer blocks on its flanks.
		rng.seed = 73253
		for i in 6:
			_stone(Vector3(-1.75+.7*i,-.071,-.27),Vector3(.71,.25,1.34),.69,.3)
		for side: float in [-1.,1.]:
			for j in 33:
				var x := side*rng.randf_range(2.35,5.26)
				var z := rng.randf_range(-.49,.92)
				var w := rng.randf_range(.107,.51)
				var h := rng.randf_range(.43,1.08)*w
				_stone(Vector3(x,.19*h,z),Vector3(w,h,w*.92),.91,.71)
				if j%2 == 0:
					_grass(Vector3(x,.31*h,z),.19)
			_stone(Vector3(side*3.75,.42,-.043),Vector3(2.24,.94,1.64),.93,.48)
			_stone(Vector3(side*3.7,1.01,-.08),Vector3(2.46,.34,1.96),.97,.74)
			for i in 19:
				_grass(Vector3(side*rng.randf_range(2.66,4.77),1.08,.74),.23)
		for i in 15:
			var x := rng.randf_range(-2.63,2.47)
			var y := 8.7 + absf(x)*.27 + rng.randf_range(-.21,.18)
			_shard(Vector3(x,y,-.49),Vector3(.74,.58,.84),.92)
			_grass(Vector3(x,y+.23,-.15),.31)
		# The torn buttresses have irregular forward-facing edges. All their
		# stonework ends just before the north edge of the playable ground.
		for k in 2:
			var mirror := -1. if k==0 else 1.
			var center := Vector3(mirror*2.83,0,.72 if k==0 else .77)
			for j in (9 if k==0 else 12):
				var y := .32+j*.60
				var front := center+Vector3(mirror*(.19+sin(j*.56)*.14),y,-.044*j)
				var w := 1.2+rng.randf_range(-.25,.31)
				_shard(front,Vector3(w,.84,1.07),1.03)
				if j%3 == 1:
					_shard(front+Vector3(-mirror*.46,.21,.23),Vector3(.63,.41,.59),1.18)
					_ivy(front+Vector3(-mirror*.33,.4,.59),1.22,4)
			for j in 22:
				var at := center+Vector3(rng.randf_range(-.52,.79),0.,rng.randf_range(-.18,.21))
				_shard(at,Vector3(.84,rng.randf_range(.54,1.52),.87),1.15)
				_grass(at+Vector3.UP*.29,.37)
		for i in 3:
			var z := .53+i*.46
			for j in 5:
				_shard(Vector3(-1.7+j*.8,-.044-i*.058,z),Vector3(.8,.25,.73),.67)
		_portal()
		# Exposed rubble core beside the right jamb, then the shade of the choir
		# on the far side of the opening. Neither plane intersects the walkable strip.
		for j in 10:
			var x := 2.02 + j*.034
			var y := j*.59 + .2
			_shard(Vector3(x,y,.46),Vector3(.87,.73,.85),.91)
			if j%3 == 2:
				_grass(Vector3(x-.23,y+.32,.72),.25)
		origin = Vector3(12.25,0,-14.4)
		frame = Basis(Vector3.UP,-.18)
		_wall(-3.45,6.28,-.8,13.65,1.37,.44)
		_column(-.27,.03,13.8,.38,.56)
		_column(3.14,.03,12.4,.44,.55)
		# The broken east transept recedes into the grove.
		origin = Vector3(18.7,0,-9.11)
		frame = Basis(Vector3.UP,.83)
		_wall(-5.2,4.4,-.19,4.27,1.32,.85)
		_pier(-2.4,5.84,.24,false)

	# Projecting ribs continue down the jambs into broken column bases.
	# Isolate their carving and foliage from the seeded abbey layout.
	func _portal() -> void:
		var resume := rng.state
		rng.seed = 35227
		_arc(1.85,4.56,.135,.25,.67,.92,15)
		_arc(2.31,4.56,.12,.34,.55,.98,17)
		_block([Vector3(-.19,7.37,.43),Vector3(.19,7.37,.43),
				Vector3(.34,8.29,.43),Vector3(-.34,8.29,.43)],.72,.97,.52)
		for side: float in [-1.,1.]:
			var x := side*1.88
			_column(x,.38,4.52,.133,.92)
			for level in [0.,.32,4.17,4.46]:
				_stone(Vector3(x,level+.11,.40),Vector3(.61,.24,.74),.88,.47)
				_stone(Vector3(x,level+.235,.41),Vector3(.72,.074,.82),.97,.66)
			for j in 7:
				var y := rng.randf_range(.46,5.4)
				var p := Vector3(side*rng.randf_range(2.24,2.63),y,.95)
				_ivy(p,rng.randf_range(.21,1.13),3)
		for row in 3:
			for i in 5:
				var p := Vector3((i-2)*.64,.12+row*.16,-row*.56+.47)
				_stone(p,Vector3(.65,.22,.72),.93-row*.17,.42)
		rng.state = resume

	func _west_wing() -> void:
		rng.seed = 118490
		origin = Vector3(-8.24,0,-17.6)
		frame = Basis(Vector3.UP,-.35)
		_wall(-1.89,6.04,-.69,12.04,1.72,.54)
		_pier(.06,11.46,.06,true)
		_column(-.55,.85,10.34,.21,1.05)
		_ivy(Vector3(-.28,9.41,1.11),5.16,4)
		_wall(-5.71,-1.64,-1.19,9.25,1.6,.52)
		# A short, leaning fragment descends towards the sunlit clearing.
		origin = Vector3(-15.87,0,-15.49)
		frame = Basis(Vector3.UP,-.24)
		for i in 8:
			var h := int([2,3,5,8,12,9,8,10][i])
			for j in h:
				var at := Vector3((i-4)*1.13+j*.026,j*.69+.12,.31*sin(i*1.29))
				_shard(at,Vector3(1.52,.98,1.54),.84 if j>=h-2 else .62)
				# The facing has flaked off to expose the core of packed rubble.
				if j > 2:
					var broken := at+Vector3(rng.randf_range(-.57,.34),.31,.88)
					_shard(broken,Vector3(.86,.78,.61),.86 if j>=h-2 else .53)
				if j == h-1:
					for chip in 5:
						var p := at+Vector3(rng.randf_range(-.66,.48),.45,rng.randf_range(-.74,.69))
						_shard(p,Vector3(.74,rng.randf_range(.44,.96),.76),.92)
					_grass(at+Vector3.UP*.44,.37)
					_ivy(at+Vector3(.0,.4,.92),1.65,3)
		for i in 25:
			var w := rng.randf_range(.32,1.34)
			var at := Vector3(rng.randf_range(-4,4),w*.19,rng.randf_range(.95,3.19))
			_shard(at,Vector3(w,.84*w,1.1*w),.85)

	func _shard(p: Vector3, size: Vector3, tone: float) -> void:
		var base := origin
		var orientation := frame
		origin += frame*p
		frame = frame*Basis.from_euler(Vector3(rng.randf_range(-.19,.23),rng.randf_range(-.33,.39),rng.randf_range(-.32,.32)))
		_stone(Vector3.ZERO,size,tone,rng.randf_range(.3,.81))
		frame = orientation
		origin = base

	func _arcade(i: int) -> void:
		var h := 4.8 + sin(i*.82)*1.3
		var broken := i in [0,2,4,9,12]
		_wall(-3.83,3.83,-.75,1.76,1.1,.68)
		_pier(-3.18,h*rng.randf_range(1.13,1.99),.035,false)
		for side: float in [-1.,1.]:
			_stone(Vector3(side*2.59,h*.50,-.69),Vector3(1.19,h,1.4),.58,.36)
			_column(side*2.34,.08,h,.32,.82)
		_arc(2.,h,.75,-.62,1.39,.77,7,broken)
		_arc(2.22,h,.31,.04,.48,.92,8,broken)
		if not broken:
			_column(0.,-.11,h+.49,.159,.73)
			for side: float in [-1.,1.]:
				origin += frame * Vector3(side*1.02,0,0)
				_arc(.86,h+.44,.24,-.2,.44,.78,5)
				origin -= frame * Vector3(side*1.02,0,0)
			_ivy(Vector3(rng.randf_range(-1.,1.),h+3.25,.22),rng.randf_range(1.1,3.8),3)

	# Pointed lancet assembled from cut voussoirs. Vary the radius of each
	# concentric ring about the same two centres so the seams meet at the tip.
	func _arc(r: float, spring: float, width: float, z: float, depth: float,
			tone: float, count: int, broken := false) -> void:
		var centre := .83*r if r < 1. else 1.48
		var inner := r + centre
		var outer := inner + width
		var a := acos(centre/inner) / count
		var b := acos(centre/outer) / count
		for side: float in [-1.,1.]:
			var limit := count
			if broken:
				limit = count/2 if side < 0 else count/3
			for i in limit:
				var ring := PackedVector3Array()
				for index: int in [i,i+1]:
					ring.append(Vector3(side*(inner*cos(index*a)-centre),spring+inner*sin(index*a),z))
					ring.append(Vector3(side*(outer*cos(index*b)-centre),spring+outer*sin(index*b),z))
				if side > 0.:
					_block([ring[0],ring[1],ring[3],ring[2]],depth,tone,.38)
				else:
					_block([ring[1],ring[0],ring[2],ring[3]],depth,tone,.38)

	func _pier(x: float, h: float, z: float, ornate: bool) -> void:
		var y := -.17
		var first := true
		while y < h:
			var height := rng.randf_range(.65,1.18)
			var projection := .19 if y < .9 else 0.
			if h-y < 2.:
				projection = rng.randf_range(-.43,.05)
			var width := 1.84 + projection
			_stone(Vector3(x,y+height*.5,z-.38),Vector3(width,height+.026,1.68+projection),.84,.47)
			if first or (y < 6. and y+height >= 6.) or rng.randf() < .086:
				var at := Vector3(x,y+height,z-.36)
				_stone(at, Vector3(width+.34,.24,2.22),.97,.68)
				_stone(at+Vector3.UP*.17, Vector3(width+.15,.18,2.05),.87,.29)
				if not first:
					_ivy(at+Vector3(rng.randf_range(-.84,.84),.1,1.13),rng.randf_range(.7,3.3),3)
			y += height
			first = false
		_column(x,z+.39,h*.91,.36,.86)
		if ornate:
			_column(x-.54,z+.38,h*.79,.19,.93)
			_column(x+.54,z+.38,h*.74,.21,.85)
			_ivy(Vector3(x-.42,h*.78,z+.69),h*.51,8)
		_ivy(Vector3(x+.19,y+.02,z+.57),h*.51,6)
		for i in 8:
			var size := rng.randf_range(.21,.72)
			_stone(Vector3(x+rng.randf_range(-.55,.66),y-.04,z-rng.randf()),
					Vector3(size,.88*size,.95*size),.92,.76)
		for i in 24:
			_grass(Vector3(x+rng.randf_range(-.72,.69),y-.032,z+rng.randf_range(-.68,.36)),.31)

	func _column(x: float, z: float, h: float, radius: float, tone: float) -> void:
		var levels := [0.,.053,.083,.095,.33,.61,.87,.89,.94,.956,1.]
		var widths := [1.53,1.52,1.31,1.,1.,.98,.91,1.27,1.32,1.61,1.58]
		if origin.z < -17.:
			levels = [0.,.12,.16,.84,.9,1.]
			widths = [1.5,1.5,1.,.92,1.39,1.38]
		var prior := PackedVector3Array()
		var seed_value := rng.randf()
		for level in levels.size():
			var ring := PackedVector3Array()
			var value := tone * rng.randf_range(.84,1.06)
			for i in 9:
				var a := TAU*i/9.
				var r := radius*float(widths[level])*rng.randf_range(.90,1.08)
				ring.append(Vector3(x+sin(a)*r,h*float(levels[level]),z+cos(a)*r))
			if level > 0:
				for i in 9:
					var j := (i+1)%9
					_quad(prior[i],prior[j],ring[j],ring[i],Color(value,.43,seed_value))
			prior = ring
		_stone(Vector3(x,h+.033,z),Vector3(3.35*radius,.18,3.5*radius),tone,.52)

	func _wall(left: float, right: float, z: float, height: float, depth: float,
			tone: float, bottom := -.12) -> void:
		var y := bottom
		var distant := origin.z < -22.
		while y < bottom+height:
			var h := rng.randf_range(.52,.91) * (1.73 if distant else 1.)
			var x := left
			while x+.01 < right:
				var w := rng.randf_range(.97,1.96) * (1.4 if distant else 1.)
				if x+w+.6 > right:
					w = right-x
				var crown := y+h > bottom+height-.42
				var p := Vector3(x+w*.5,y+h*.5,z+rng.randf_range(-.14,.14))
				if crown:
					p.y -= rng.randf_range(-.12,.44)
				_stone(p,Vector3(w+.021,h+.025,depth),tone,.71 if crown else .32)
				if crown and not distant:
					for i in 7:
						_grass(p+Vector3(rng.randf_range(-w*.44,w*.44),h*.5-.05,rng.randf_range(-.31,.37)),.31)
					if rng.randf() < .59:
						_ivy(p+Vector3(0,h*.54,depth*.5),rng.randf_range(.8,2.54),4)
				x += w
			y += h

	func _stone(p: Vector3, size: Vector3, tone: float, damp: float) -> void:
		var u := Vector3.RIGHT*size.x*.5
		var v := Vector3.UP*size.y*.5
		_block([p-u-v,p+u-v,p+u+v,p-u+v],size.z,tone,damp)

	# Chipped corners and a battered bevel on the exposed face of each stone.
	func _block(corners: Array, depth: float, tone: float, damp: float) -> void:
		var tint := Color(tone*rng.randf_range(.78,1.14),damp,rng.randf())
		if origin.z < -17.:
			# Distant arcade silhouettes need the thickness but no chipped bevel.
			var dz := Vector3.BACK*depth*.5
			_quad(corners[0]+dz,corners[1]+dz,corners[2]+dz,corners[3]+dz,tint)
			for i in 4:
				var a: Vector3 = corners[i]
				var b: Vector3 = corners[(i+1)%4]
				_quad(a-dz,b-dz,b+dz,a+dz,tint)
			return
		var back := PackedVector3Array()
		var edge := PackedVector3Array()
		var face := PackedVector3Array()
		var middle: Vector3 = (corners[0]+corners[1]+corners[2]+corners[3])*.25
		var bevel := minf(depth*.11, minf(corners[0].distance_to(corners[1]),corners[0].distance_to(corners[3]))*.13)
		for i in 4:
			var p: Vector3 = corners[i]
			for j: int in [(i+3)%4,(i+1)%4]:
				var cut := p.lerp(corners[j],rng.randf_range(.027,.174))
				var front := cut+Vector3.BACK*depth*.5
				back.append(cut-Vector3.BACK*depth*.5)
				edge.append(front-Vector3.BACK*bevel*rng.randf_range(.41,1.68))
				face.append(front+(middle-cut).normalized()*bevel*rng.randf_range(.43,1.6)
						+ Vector3.BACK*bevel*rng.randf_range(-.42,.36))
		for i in 8:
			var j := (i+1)%8
			_quad(back[i],back[j],edge[j],edge[i],tint)
			var worn := Color(tint.r*1.18,tint.g+.08,tint.b)
			_quad(edge[i],edge[j],face[j],face[i],worn)
		for i in [1,3,5]:
			_quad(face[0],face[i],face[i+1],face[i+2],tint)

	func _ivy(p: Vector3, length: float, strands: int) -> void:
		if origin.z < -17.:
			strands = 2
		for i in strands:
			var q := p + Vector3(rng.randf_range(-.32,.32),.01,rng.randf_range(-.11,.069))
			var count := maxi(4,int(length*rng.randf_range(.38,1.)/.092))
			for j in count:
				var step := Vector3(rng.randf_range(-.053,.056),-.098,rng.randf_range(-.028,.032))
				var w := Vector3.RIGHT*.009
				_quad(q-w,q+w,q+w+step,q-w+step,Color(.107,.144,.053,0.))
				var r := rng.randf_range(.038,.113)*(1.-.43*j/count)
				var leaf := Vector3(r if j%2 else -r,-.024,rng.randf_range(-.06,.11))
				var roll := Vector3(0,r*.59,rng.randf_range(-.039,.033))
				var color := Color(.119,.181,.112).lerp(Color(.447,.499,.243),rng.randf())
				color.a = 0.
				var tip := q+leaf*1.69+Vector3.DOWN*r*.67
				if origin.z > -10.:
					# Two folded lobes share a raised central vein.
					var vein := q+leaf*.92+Vector3.BACK*r*.34
					_quad(q,q+leaf*.62-roll,tip,vein,color*.77)
					_quad(q,vein,tip,q+leaf*.74+roll,color)
				else:
					_quad(q,q+leaf*.79-roll,tip,q+leaf+roll,color)
				q += step

	func _grass(p: Vector3, scale: float) -> void:
		for i in (3 if origin.z < -17. else 9):
			var q := p+Vector3(rng.randf_range(-.52,.52),0,rng.randf_range(-.41,.41))*scale
			var v := Vector3(rng.randf_range(-.59,.59),rng.randf_range(.43,1.32),rng.randf_range(-.69,.69))*scale
			var w := Vector3.RIGHT*scale*.084
			_quad(q-w,q+w,q+v+w*.03,q+v-w*.03,Color(.213,.285,.143,0.)*rng.randf_range(.69,1.56))
