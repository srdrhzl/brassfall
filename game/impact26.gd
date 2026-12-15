extends RefCounted

# Three batches shared by all hits. No per-fragment nodes, physics bodies or
# raycasts. Motion is evaluated from age, including the first floor bounce.
const FLOOR := preload("res://game/ground_plane.gd").STAIN
const GRAVITY := 15.8
const CHIP := 0
const SPARK := 1
const DUST := 2

class Piece:
	var origin: Vector3
	var velocity: Vector3
	var spin: Vector3
	var shade: Color
	var radius: float
	var age: float
	var life: float
	var bounce: float
	var retention: float

class Stream:
	var mesh: MultiMesh
	var pool: Array[Piece] = []
	var used := 0

	func _init(batch: MultiMesh) -> void:
		mesh = batch
		for i in batch.instance_count:
			pool.append(Piece.new())

	func retire(i: int) -> void:
		var old := pool[i]
		used -= 1
		pool[i] = pool[used]
		pool[used] = old

var batches: Array[Stream] = []
var rng := RandomNumberGenerator.new()
var budget := 8

func setup(make_batch: Callable) -> void:
	rng.seed = 260312
	var grain := StandardMaterial3D.new()
	grain.vertex_color_use_as_albedo = true
	grain.roughness = 0.83
	var shard := PrismMesh.new()
	shard.left_to_right = 0.33
	shard.size = Vector3(1.35, 0.68, 1.0)
	var ember := ShaderMaterial.new()
	ember.shader = preload("res://game/impact26_spark.gdshader")
	ember.render_priority = 4
	var cloud := ShaderMaterial.new()
	cloud.shader = preload("res://game/impact26_dust.gdshader")
	cloud.render_priority = 1
	batches.append(Stream.new(make_batch.call(shard, grain, 112, false, "Surface chips", true)))
	batches.append(Stream.new(make_batch.call(QuadMesh.new(), ember, 144, false, "Surface sparks", true)))
	batches.append(Stream.new(make_batch.call(QuadMesh.new(), cloud, 40, false, "Surface plumes", true)))

func follow(bounds: AABB) -> void:
	for stream in batches:
		stream.mesh.custom_aabb = bounds

func emit(at: Vector3, normal: Vector3, surface: StringName, hot: bool, snow: bool) -> void:
	if budget <= 0 or batches.is_empty():
		return
	budget -= 1
	var water := surface == &"water"
	var metal := surface == &"metal"
	var soil := surface == &"earth"
	var axis := Vector3.UP if normal.is_zero_approx() else normal.normalized()
	var side := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.85 else Vector3.FORWARD).normalized()
	var base := Color("ada596")
	var haze := Color("d3c7b6")
	if soil:
		base = Color("79573b")
		haze = Color("bb9369")
	if snow:
		base = Color("c2d7ef")
		haze = Color("e1efff")
	if metal:
		base = Color("776d61")
		haze = Color("988e81")
	if water:
		base = Color("c9ecff")
		haze = Color("d0eafa")
	var lights := 0 if soil else (11 if metal else 4)
	if hot:
		lights += 7
	if water:
		lights = 0
	var counts := Vector3i(3 if metal else (10 if water else 7), lights, 1 if metal else 3)
	at += axis * 0.045
	at.y = maxf(at.y, FLOOR + 0.025)
	for kind in 3:
		var stream := batches[kind]
		for i in mini(counts[kind], stream.pool.size() - stream.used):
			var p := stream.pool[stream.used]
			stream.used += 1
			var tangent := side.rotated(axis, rng.randf_range(0.0, TAU))
			p.origin = at + tangent * rng.randf_range(0.0, 0.065)
			p.origin.y = maxf(p.origin.y, FLOOR)
			p.spin = (axis + tangent * 1.5).normalized()
			p.age = 0.0
			p.retention = 0.0 if water else (0.26 if soil else 0.42)
			p.velocity = axis * rng.randf_range(0.95, 3.5) + tangent * rng.randf_range(0.6, 3.0)
			p.velocity.y += rng.randf_range(0.4, 1.7)
			match kind:
				CHIP:
					p.radius = rng.randf_range(0.035, 0.095) * (0.7 if water else 1.0)
					p.life = rng.randf_range(0.49, 0.88)
					p.shade = base.darkened(rng.randf_range(0.0, 0.37))
				SPARK:
					p.radius = rng.randf_range(0.085, 0.16)
					p.life = rng.randf_range(0.2, 0.51)
					p.velocity *= rng.randf_range(1.35, 2.3)
					p.shade = Color(1.0, rng.randf_range(0.62, 0.98), 0.40 if hot else 0.14)
				DUST:
					p.radius = rng.randf_range(0.70, 1.55)
					p.life = rng.randf_range(0.48, 0.85)
					p.velocity *= 0.86
					p.shade = haze
			var vy := p.velocity.y
			p.bounce = (vy + sqrt(vy * vy + 2.0 * GRAVITY * (p.origin.y - FLOOR))) / GRAVITY

func advance(delta: float, camera: Camera3D) -> void:
	if batches.is_empty():
		return
	budget = 8
	var view := camera.global_basis.orthonormalized() if is_instance_valid(camera) else Basis.IDENTITY
	for kind in 3:
		var stream := batches[kind]
		if stream.used == 0:
			continue
		var mesh := stream.mesh
		var i := 0
		while i < stream.used:
			var p := stream.pool[i]
			p.age += delta
			var t := p.age
			if t >= p.life or (kind != DUST and p.retention == 0.0 and t >= p.bounce):
				stream.retire(i)
				continue
			var age := t / p.life
			var basis := Basis.IDENTITY
			var tint := p.shade
			var center := p.origin
			if kind == DUST:
				center += p.velocity * (1.0 - exp(-6.0 * t)) / 6.0 + Vector3(0.18, 0.42, -0.06) * t
				center.y = maxf(FLOOR + 0.12, center.y)
				var size := p.radius * (0.26 + 0.96 * sqrt(age))
				basis = view.rotated(view.z, p.spin.x * 6.0 + t * p.spin.z).scaled_local(Vector3(size, size, 1.0))
				tint.a = 0.48 * (1.0 - age) * (1.0 - age)
			else:
				var v := p.velocity
				var flight := minf(t, p.bounce)
				center += v * flight - Vector3.UP * (0.5 * GRAVITY * flight * flight)
				v.y -= GRAVITY * flight
				if t > p.bounce:
					var after := t - p.bounce
					v *= Vector3(0.52, -p.retention, 0.52)
					var skip := minf(after, 2.0 * v.y / GRAVITY)
					center += v * skip - Vector3.UP * (0.5 * GRAVITY * skip * skip)
					v.y -= GRAVITY * skip
					if after > skip:
						v = Vector3.ZERO
				if kind == CHIP:
					var radius := p.radius * (1.0 - smoothstep(0.64, 1.0, age))
					center.y += radius * 0.35
					var turn := minf(t, p.bounce + 0.16) * (19.0 + p.spin.z * 11.0)
					basis = Basis(p.spin, turn).scaled(Vector3.ONE * maxf(radius, 0.0001))
				else:
					var screen_v := v.slide(view.z)
					var heading := screen_v.normalized() if screen_v.length_squared() > 0.0001 else view.x
					var length := minf(0.50, screen_v.length() * 0.036)
					center -= heading * length * 0.4
					basis = Basis(heading * (p.radius + length), view.z.cross(heading) * p.radius, view.z)
					tint.a = 1.0 - smoothstep(0.15, 1.0, age)
			mesh.set_instance_transform(i, Transform3D(basis, center))
			mesh.set_instance_color(i, tint)
			i += 1
		mesh.visible_instance_count = stream.used
