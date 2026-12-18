extends RefCounted
## The whole set is one opaque, non-colliding surface. A negative U denotes
## rigid geometry, with V encoding metal content or the illuminated lens.
const STEEL := Color(0.047, 0.063, 0.073)
const BRONZE := Color(0.34, 0.17, 0.053)
const SNOW := Color(0.76, 0.84, 0.91)
const MARKER_SHADER := """
shader_type spatial;
render_mode cull_disabled;
varying float lightness;

void vertex() {
	lightness = 1.0;
	if (UV.x >= 0.0) {
		float u = UV.x;
		float v = (UV.y - .5)*(1.-u);
		float swing = 3.0*TIME - 8.3*u + 6.283*COLOR.a;
		float fold = sin(swing + 1.3*v);
		float ripple = cos(1.83*swing - 2.1*v);
		float lift = .048*fold + .012*ripple;
		VERTEX.y += u*(lift - .063*u);
		VERTEX.z += u*(.113*fold + .021*ripple + v*.39);
		NORMAL = normalize(vec3(.57*u*cos(swing + 1.3*v),.65*u,1.));
		lightness = .89 + .17*fold + .065*ripple;
	} else {
		// Slightly uneven finish on the steel and the fractured slate.
		lightness = .90 + .10*sin(dot(VERTEX,vec3(19.4,33.2,13.8)));
	}
}

void fragment() {
	vec3 tone = COLOR.rgb * lightness;
	if (UV.x >= 0.) {
		// Reinforced linen at the hoist, darker double fabric at the edges.
		float hem = min(UV.y,1.-UV.y);
		tone *= .71+.29*smoothstep(.0,.115,hem);
		tone = mix(tone,vec3(.52,.39,.23),1.-smoothstep(.046,.082,UV.x));
		EMISSION = tone*.19;
		ROUGHNESS = .93;
	} else if (UV.y > 1.) {
		EMISSION = vec3(1.65,.41,.045)*(.77+.23*lightness);
		ROUGHNESS = .26;
	} else {
		METALLIC = UV.y;
		ROUGHNESS = .94-.59*UV.y;
	}
	ALBEDO = tone;
	NORMAL = normalize(NORMAL*(FRONT_FACING ? 1. : -1.));
}
"""


static func build(root: Node3D, quality: int, spots: Array) -> void:
	if spots.is_empty():
		return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = MARKER_SHADER
	surface.set_material(material)
	var rng := RandomNumberGenerator.new()
	rng.seed = 29071
	for at: Vector3 in spots:
		_stake(surface, at, 10 if quality > 0 else 6)
		_pennant(surface, at, rng, 14 if quality > 0 else 8)
		var offset := rng.randf_range(0., TAU)
		for i in 4:
			var angle := offset + i*PI*.5 + rng.randf_range(-.25,.25)
			var span := rng.randf_range(.16,.24) if i < 2 else rng.randf_range(.08,.14)
			var point := at + Vector3(cos(angle),0.,sin(angle))*(span+.047)
			_slate(surface, point, rng, span)
	var part := MeshInstance3D.new()
	part.name = "Glacier survey stakes"
	part.mesh = surface.commit()
	part.extra_cull_margin = .24
	if quality <= 0:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(part)


static func _face(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	s.set_normal((c-a).cross(b-a).normalized())
	s.add_vertex(a)
	s.add_vertex(b)
	s.add_vertex(c)


static func _sleeve(s: SurfaceTool, at: Vector3, n: int, base: float, top: float,
		lo: float, hi: float, tone: Color, metal := .62) -> void:
	s.set_color(tone)
	s.set_uv(Vector2(-1., metal))
	var left := Vector3.RIGHT
	for i in n:
		var theta := TAU*(i+1)/n
		var right := Vector3(cos(theta), 0., sin(theta))
		var a := at + Vector3.UP*base + left*lo
		var b := at + Vector3.UP*base + right*lo
		var c := at + Vector3.UP*top + left*hi
		_face(s, a, b, c)
		if hi > 0.:
			_face(s, c, b, at + Vector3.UP*top + right*hi)
		left = right


static func _stake(s: SurfaceTool, at: Vector3, n: int) -> void:
	_sleeve(s, at, n, -.045, 1.83, .048, .035, STEEL)
	_sleeve(s, at, n, .02, .27, .071, .048, STEEL)
	for y in [.57, .94]:
		_sleeve(s, at, n, y, y+.14, .048, .047, Color(.57,.56,.49), .08)
		_sleeve(s, at, n, y+.14, y+.25, .047, .046, Color(.43,.040,.023), .1)
	for y in [1.38, 1.77]:
		_sleeve(s, at, n, y, y+.046, .051, .051, BRONZE)
	# Caged amber lens under a snow-dusted cap. No per-stake lights.
	_sleeve(s, at, n, 1.81, 1.87, .046, .089, STEEL)
	_sleeve(s, at, n, 1.87, 2.0, .074, .070, Color(.89,.24,.024), 2.)
	for x in [-.07, .07]:
		_sleeve(s, at + Vector3(x,0.,.024), 4, 1.86, 2.01, .011, .011, STEEL)
	_sleeve(s, at, n, 1.99, 2.04, .106, .073, STEEL)
	_sleeve(s, at, n, 2.04, 2.075, .074, 0., SNOW, 0.)


static func _pennant(s: SurfaceTool, at: Vector3, rng: RandomNumberGenerator, n: int) -> void:
	# A single shared tip, with the entire left edge pinned to the stake.
	var length := rng.randf_range(.84, 1.04)
	var origin := at + Vector3(.035,1.595,0.)
	s.set_color(Color(rng.randf_range(.34,.46), .009, .027, rng.randf()))
	s.set_normal(Vector3.BACK)
	for i in n:
		var u := float(i)/n
		var next := float(i+1)/n
		for j in 3:
			var v := float(j)/3.
			var lower := float(j+1)/3.
			_thread(s, origin, length, u, v)
			_thread(s, origin, length, next, v)
			_thread(s, origin, length, u, lower)
			if i < n-1:
				_thread(s, origin, length, u, lower)
				_thread(s, origin, length, next, v)
				_thread(s, origin, length, next, lower)


static func _thread(s: SurfaceTool, origin: Vector3, length: float, u: float, v: float) -> void:
	s.set_uv(Vector2(u, .5 if u == 1. else v))
	s.add_vertex(origin + Vector3(length*u, (.5-v)*.39*(1.-u), 0.))


static func _slate(s: SurfaceTool, at: Vector3, rng: RandomNumberGenerator, span: float) -> void:
	var n := rng.randi_range(5,7)
	var height := span*rng.randf_range(.62,1.14)
	var peak := at + Vector3(.10*span,height,-.14*span)
	var foot := PackedVector3Array()
	var edge := PackedVector3Array()
	var crust := PackedVector3Array()
	for i in n:
		var angle := TAU*(i+rng.randf_range(-.22,.22))/n
		var ray := Vector3(cos(angle),0.,.79*sin(angle))*span*rng.randf_range(.79,1.21)
		foot.append(at + ray - Vector3.UP*.041)
		var corner := at + ray*rng.randf_range(.55,.95) + Vector3.UP*height*rng.randf_range(.39,.79)
		edge.append(corner)
		crust.append(corner.lerp(peak,rng.randf_range(.06,.39)) + Vector3.UP*.028)
	s.set_uv(Vector2(-1.,0.))
	for i in n:
		var j := (i+1)%n
		s.set_color(Color(.075,.092,.115).darkened(rng.randf_range(.0,.47)))
		_face(s, foot[i], foot[j], edge[i])
		_face(s, edge[i], foot[j], edge[j])
		_face(s, edge[i], edge[j], crust[i])
		s.set_color(SNOW)
		_face(s, crust[i], edge[j], crust[j])
		_face(s, peak, crust[i], crust[j])
