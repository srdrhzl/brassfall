extends RefCounted
## One reusable tree mesh per biome. The world RNG still advances by the same
## draws as the original landmarks so saves keep their obstacle layouts.
static var cache := {}


static func shared(burnt: bool) -> Array:
	if not cache.has(burnt):
		var builder := TreeMesh.new()
		var paint := StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo = true
		paint.vertex_color_is_srgb = true
		paint.roughness = .88
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		cache[burnt] = [builder.build(burnt), paint, true]
	return cache[burnt]


static func pine(batch, at: Vector3, size: float, rng: RandomNumberGenerator) -> void:
	var tint := [Color("f8fcff"), Color("e3eff7"), Color("eff3ef")][rng.randi() % 3] as Color
	var yaw := rng.randf()*TAU
	# Keep the outer needle tips inside the 2.8 m crown allowance.
	var width := lerpf(.80,.856,rng.randf())
	var tall := lerpf(.86,.934,rng.randf())
	var basis := Basis(Vector3.UP,yaw).scaled_local(Vector3(width,tall,width)*size)
	batch.add(&"snow_pine",Transform3D(basis,at),tint)


static func charred(batch, at: Vector3, size: float, height: float,
		lean: Vector3, rng: RandomNumberGenerator) -> void:
	var yaw := rng.randf()*TAU
	var width := 0.0
	var light := 0.0
	var count := rng.randi_range(2,4)
	for i in count:
		# The old branch angles and lengths now control silhouette and tint.
		yaw += rng.randf_range(.45,.9) + TAU*rng.randf()
		light += rng.randf_range(.5,1.2)
		width += rng.randf_range(.8,1.6)
	var span := size*clampf(width/count*.81,.82,1.12)
	var tint := Color.WHITE.darkened(clampf(.48-.35*light/count,0,.30))
	var basis := Basis(Quaternion(Vector3.UP,lean)) * Basis(Vector3.UP,yaw)
	batch.add(&"charred",Transform3D(basis.scaled_local(Vector3(span,height/5.18,span)),at),tint)


class TreeMesh:
	var rng := RandomNumberGenerator.new()
	var surface := SurfaceTool.new()

	func build(burnt: bool) -> ArrayMesh:
		rng.seed = 34671 if burnt else 7417
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		if burnt:
			_snag()
		else:
			_spruce()
		return surface.commit()

	func _tri(a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
		surface.set_normal((c-a).cross(b-a).normalized())
		surface.set_color(tint)
		surface.add_vertex(a)
		surface.add_vertex(b)
		surface.add_vertex(c)

	func _radial(angle: float) -> Vector3:
		return Vector3(cos(angle),0,sin(angle))

	# Tapered, ridged wood with knotted changes of direction.
	func _wood(path: Array, radii: Array, sides: int, bark: Color) -> void:
		var old := PackedVector3Array()
		var axis: Vector3 = (path[-1]-path[0]).normalized()
		var right := (Vector3.RIGHT if absf(axis.x)<.86 else Vector3.BACK).slide(axis).normalized()
		var front := right.cross(axis)
		for i in path.size():
			var ring := PackedVector3Array()
			for j in sides:
				var a := TAU*float(j)/sides
				var length: float = radii[i]*rng.randf_range(.82,1.18)
				ring.append(path[i] + (right*cos(a)+front*sin(a))*length)
			if i > 0:
				for j in sides:
					var k := (j+1)%sides
					var col := bark.darkened(rng.randf_range(.02,.36) + .19*(j%2))
					_tri(old[j],old[k],ring[j],col)
					_tri(old[k],ring[k],ring[j],col)
			old = ring
		for j in range(1,sides-1):
			_tri(old[0],old[j],old[j+1],bark)

	func _snag() -> void:
		var coal := Color("39312e")
		var ash := Color("695d52")
		var trunk := [Vector3(0,-.09,0),Vector3(0,.24,0),Vector3(.02,1.12,-.02),
			Vector3(-.06,2.12,.03),Vector3(.12,3.17,.05),Vector3(-.05,4.08,.13),Vector3(.08,4.42,.19)]
		_wood(trunk,[.32,.212,.148,.139,.12,.093,.069],11,coal)
		for i in 8:
			var d := _radial(2.4*i)
			_wood([Vector3.UP*.43, d*.23 + Vector3.UP*.09, d*rng.randf_range(.39,.68) - Vector3.UP*.04],
				[.095,.097,.02],5,coal)
		for i in 11:
			var radius := rng.randf_range(.48,1.23)
			var k := 2+i%4
			var start: Vector3 = trunk[k].lerp(trunk[k+1],rng.randf_range(.0,.81))
			var d := _radial(2.4*i+.63)
			var side := d.cross(Vector3.UP)
			var bend := start + d*.37*radius + Vector3.UP*rng.randf_range(.13,.42)
			var fork := bend + d*.39*radius + side*rng.randf_range(-.22,.22) + Vector3.UP*.18
			var tip := fork + d*.23*radius + Vector3.UP*rng.randf_range(.09,.62)
			_wood([start,bend,fork,tip],[.093,.062,.041,.016],6,coal.lerp(ash,.31))
			for j in 3:
				var root := bend.lerp(fork,j*.5)
				var shoot := d*.37 + side*(.32 if j%2 else -.32) + Vector3.UP*rng.randf_range(-.17,.54)
				var joint := root + shoot*rng.randf_range(.42,.74)
				_wood([root,joint,root+shoot+Vector3.UP*.17],[.037,.019,.007],4,ash)
				_wood([joint,joint+d*.19+side*.17+Vector3.UP*.21],[.017,.005],3,coal)
		# Splintered, forked crown.
		for j in 5:
			var d := _radial(j*1.26)
			_wood([trunk[-2],trunk[-1]+d*.06,trunk[-1]+d*.12+Vector3.UP*rng.randf_range(.04,.28)],
				[.041,.032,.005],4,ash)

	func _spruce() -> void:
		_wood([Vector3.DOWN*.08,Vector3.UP*.35,Vector3.UP*2.1,Vector3.UP*4.94],
			[.25,.15,.11,.013],8,Color("654a39"))
		# Staggered whorls. Small pendant fans form the ragged silhouette
		# below each separate cap of snow, including gaps between the boughs.
		for i in 73:
			var t := i/72.0
			var start := Vector3.UP*(1.36+3.59*t+rng.randf_range(-.09,.08))
			var d := _radial(i*2.4 + rng.randf_range(-.25,.25))
			var side := d.cross(Vector3.UP)
			var length := (1.32-1.16*t)*rng.randf_range(.79,1.08)
			var s := .37+.63*(1.-t)
			var tilt := -.53 + .68*t + rng.randf_range(-.17,.08)
			var pine := Color("254536").lerp(Color("385a4f"),rng.randf())
			var snow := Color("d9e6eb").darkened(rng.randf_range(.0,.22)+.09*(1.-t))
			var prev := start
			var ridge := prev + Vector3.UP*.13*s
			for j in 3:
				var u := (j+1)/3.
				var end := start + d*(length*u) + side*rng.randf_range(-.07,.07)*s
				end.y += tilt*u + .13*sin(u*PI) - .08*u*u
				var peak := end + Vector3.UP*s*(.21 if j!=2 else .008)
				for signum in [-1.,1.]:
					var lateral: Vector3 = side*signum*s
					var w := .13 if j==0 else .206
					var a := prev + lateral*w
					var b := end + lateral*(.206 if j<2 else .018)
					if signum > 0.0:
						_tri(ridge,peak,a,snow)
						_tri(a,peak,b,snow.darkened(.08))
					else:
						_tri(peak,ridge,a,snow)
						_tri(peak,a,b,snow.darkened(.08))
					var point := end + lateral*rng.randf_range(.22,.42) + d*.077 - Vector3.UP*rng.randf_range(.15,.38)*s
					_tri(a,b,point,pine)
					_tri(a,point,prev-Vector3.UP*.2*s,pine.darkened(.18))
					_tri(a.lerp(b,.48),b,point + d*.15*s + Vector3.UP*.085*s,pine.lightened(.05))
				prev = end
				ridge = peak
