extends RefCounted
## An RPG-7 built from turned and boxed parts, in metres, muzzle toward -Z.
## Original geometry: the launcher's general layout (tube, flared venturi, wooden heat guard,
## two grips, side optic) with a PG-7 style warhead in the muzzle.

const TUBE := [
	Vector2(-0.475, 0.0185), Vector2(-0.475, 0.0238), Vector2(-0.452, 0.0238), Vector2(-0.448, 0.0207),
	Vector2(0.185, 0.0207), Vector2(0.192, 0.0236), Vector2(0.252, 0.0236), Vector2(0.262, 0.0222),
	Vector2(0.300, 0.0262), Vector2(0.462, 0.0455), Vector2(0.468, 0.0478), Vector2(0.477, 0.0478),
	Vector2(0.477, 0.0440), Vector2(0.300, 0.0205), Vector2(0.262, 0.0168), Vector2(-0.475, 0.0185),
]
# The warhead: tail boom, rear cone, body, front ogive. The fuze nose is a separate part.
const WARHEAD := [
	Vector2(-0.430, 0.0), Vector2(-0.430, 0.0172), Vector2(-0.528, 0.0172), Vector2(-0.540, 0.0215),
	Vector2(-0.574, 0.0420), Vector2(-0.584, 0.0428), Vector2(-0.652, 0.0428), Vector2(-0.662, 0.0410),
	Vector2(-0.704, 0.0330), Vector2(-0.760, 0.0205), Vector2(-0.792, 0.0130), Vector2(-0.792, 0.0),
]
const FUZE := [
	Vector2(-0.790, 0.0), Vector2(-0.790, 0.0128), Vector2(-0.806, 0.0112), Vector2(-0.812, 0.0090),
	Vector2(-0.858, 0.0078), Vector2(-0.866, 0.0062), Vector2(-0.872, 0.0030), Vector2(-0.874, 0.0),
]
# Sustainer motor and fin root behind the warhead: hidden in the tube until the rocket leaves.
const MOTOR := [
	Vector2(-0.432, 0.0), Vector2(-0.432, 0.0168), Vector2(-0.250, 0.0168), Vector2(-0.236, 0.0150),
	Vector2(-0.214, 0.0150), Vector2(-0.205, 0.0112), Vector2(-0.205, 0.0),
]

static var _materials := {}


## The launcher with a round loaded; "Rocket" is the loaded round, "Muzzle" its centre and
## "Exhaust" the venturi mouth where the back blast leaves.
static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "RPG7"
	var steel := material(&"steel")
	var dark := material(&"dark")
	var wood := material(&"wood")
	_part(root, lathe(TUBE, 24), steel)
	# Heat guard: two wooden halves with clamp bands and turned grooves.
	_part(root, lathe(_heat_guard(), 24), wood)
	for z in [-0.106, 0.178]:
		_part(root, lathe(_band(z, 0.0362, 0.012), 24), dark)
	# Trigger housing, pistol grip, trigger and guard.
	_box(root, Vector3(0, -0.032, -0.118), Vector3(0.026, 0.026, 0.118), dark)
	var grip := _grip(root, Vector3(0, -0.092, -0.092), 0.104, 0.034, material(&"grip"))
	grip.rotation.x = -0.30
	_box(root, Vector3(0, -0.060, -0.142), Vector3(0.005, 0.022, 0.006), steel).rotation.x = 0.35
	_box(root, Vector3(0, -0.076, -0.152), Vector3(0.012, 0.005, 0.050), dark)
	_box(root, Vector3(0, -0.060, -0.176), Vector3(0.012, 0.034, 0.005), dark)
	# Forward grip on a clamp ring.
	_part(root, lathe(_band(-0.268, 0.0245, 0.022), 20), dark)
	var fore := _grip(root, Vector3(0, -0.068, -0.262), 0.090, 0.030, material(&"grip"))
	fore.rotation.x = -0.12
	# Iron sights: folding front post near the muzzle, rear leaf above the trigger housing.
	_part(root, lathe(_band(-0.404, 0.0232, 0.016), 20), dark)
	_box(root, Vector3(0, 0.032, -0.404), Vector3(0.016, 0.018, 0.010), dark)
	_box(root, Vector3(0, 0.050, -0.404), Vector3(0.004, 0.022, 0.004), dark)
	_box(root, Vector3(0, 0.030, -0.128), Vector3(0.018, 0.016, 0.014), dark)
	_box(root, Vector3(0, 0.044, -0.128), Vector3(0.012, 0.014, 0.003), dark)
	# Side optic on the left: bracket, body, objective and rubber eyecup.
	_box(root, Vector3(-0.030, 0.012, 0.050), Vector3(0.022, 0.016, 0.060), dark)
	_box(root, Vector3(-0.054, 0.034, 0.042), Vector3(0.030, 0.050, 0.130), material(&"optic"))
	var objective := _part(root, lathe([Vector2(-0.040, 0.0), Vector2(-0.040, 0.0150), Vector2(-0.024, 0.0172), Vector2(-0.018, 0.0172), Vector2(-0.018, 0.0)], 16), material(&"optic"))
	objective.position = Vector3(-0.054, 0.040, 0.0)
	var lens := _part(root, lathe([Vector2(-0.0405, 0.0), Vector2(-0.0405, 0.0118), Vector2(-0.039, 0.0118), Vector2(-0.039, 0.0)], 16), material(&"lens"))
	lens.position = objective.position
	var eyecup := _part(root, lathe([Vector2(0.104, 0.0), Vector2(0.104, 0.0140), Vector2(0.128, 0.0168), Vector2(0.146, 0.0200), Vector2(0.146, 0.0150), Vector2(0.110, 0.0)], 16), material(&"rubber"))
	eyecup.position = Vector3(-0.054, 0.040, 0.0)
	_box(root, Vector3(-0.071, 0.040, 0.030), Vector3(0.006, 0.016, 0.016), dark)
	# Sling swivels.
	_box(root, Vector3(0.0, -0.026, 0.210), Vector3(0.006, 0.014, 0.020), dark)
	_box(root, Vector3(0.0, -0.028, -0.330), Vector3(0.006, 0.014, 0.020), dark)
	root.add_child(rocket(false))
	var muzzle := Node3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, 0, -0.62)
	root.add_child(muzzle)
	# Where the hands go: the wrist just behind and below each grip, and the muzzle for loading.
	for marker in [["RightGrip", Vector3(0.0, -0.11, -0.035)], ["LeftGrip", Vector3(-0.01, -0.095, -0.235)], ["Loading", Vector3(-0.02, -0.02, -0.52)]]:
		var hand := Node3D.new()
		hand.name = marker[0]
		hand.position = marker[1]
		root.add_child(hand)
	var exhaust := Node3D.new()
	exhaust.name = "Exhaust"
	exhaust.position = Vector3(0, 0, 0.48)
	root.add_child(exhaust)
	return root


## The round: warhead and fuze; in flight also the sustainer motor and its four fins.
static func rocket(flight: bool) -> Node3D:
	var shell := Node3D.new()
	shell.name = "Rocket"
	_part(shell, lathe(_reversed(WARHEAD), 22), material(&"warhead"))
	_part(shell, lathe(_reversed(FUZE), 14), material(&"fuze"))
	_part(shell, lathe(_band(-0.612, 0.0432, 0.010), 22), material(&"dark"))
	if flight:
		_part(shell, lathe(_reversed(MOTOR), 16), material(&"steel"))
		for index in 4:
			var hinge := Node3D.new()
			hinge.rotation.z = index * TAU / 4.0 + PI / 4.0
			shell.add_child(hinge)
			_box(hinge, Vector3(0, 0.032, -0.222), Vector3(0.003, 0.034, 0.034), material(&"dark"))
	return shell


# Profiles written nose-first run toward -Z; the lathe wants them tail-first for outward normals.
static func _reversed(profile: Array) -> Array:
	var copy := profile.duplicate()
	copy.reverse()
	return copy


static func material(kind: StringName) -> StandardMaterial3D:
	if _materials.has(kind):
		return _materials[kind]
	var made := StandardMaterial3D.new()
	made.cull_mode = BaseMaterial3D.CULL_DISABLED
	match kind:
		&"steel":
			made.albedo_color = Color("#3c4139")
			made.metallic = 0.55
			made.roughness = 0.48
		&"dark":
			made.albedo_color = Color("#232523")
			made.metallic = 0.45
			made.roughness = 0.55
		&"grip":
			made.albedo_color = Color("#2a2622")
			made.roughness = 0.82
		&"wood":
			made.albedo_texture = _wood_grain()
			made.roughness = 0.58
		&"warhead":
			made.albedo_color = Color("#4a5234")
			made.metallic = 0.2
			made.roughness = 0.6
		&"fuze":
			made.albedo_color = Color("#a8823f")
			made.metallic = 0.8
			made.roughness = 0.35
		&"optic":
			made.albedo_color = Color("#2f3a2c")
			made.metallic = 0.25
			made.roughness = 0.62
		&"lens":
			made.albedo_color = Color("#16202a")
			made.metallic = 0.9
			made.roughness = 0.08
			made.emission_enabled = true
			made.emission = Color("#1d3550")
			made.emission_energy_multiplier = 0.4
		&"rubber":
			made.albedo_color = Color("#141414")
			made.roughness = 0.95
	_materials[kind] = made
	return made


## A surface of revolution about Z from (z, radius) points; each profile segment is a flat band.
static func lathe(profile: Array, sides: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in profile.size() - 1:
		var a: Vector2 = profile[index]
		var b: Vector2 = profile[index + 1]
		var along := b - a
		if along.length_squared() < 1e-12:
			continue
		var flat := Vector2(-along.y, along.x).normalized()
		for side in sides:
			var t0 := TAU * side / sides
			var t1 := TAU * (side + 1) / sides
			var c0 := Vector2(cos(t0), sin(t0))
			var c1 := Vector2(cos(t1), sin(t1))
			var n0 := Vector3(c0.x * flat.y, c0.y * flat.y, flat.x)
			var n1 := Vector3(c1.x * flat.y, c1.y * flat.y, flat.x)
			var p00 := Vector3(c0.x * a.y, c0.y * a.y, a.x)
			var p01 := Vector3(c1.x * a.y, c1.y * a.y, a.x)
			var p10 := Vector3(c0.x * b.y, c0.y * b.y, b.x)
			var p11 := Vector3(c1.x * b.y, c1.y * b.y, b.x)
			var u0 := float(side) / sides
			var u1 := float(side + 1) / sides
			for corner in [[p00, n0, Vector2(u0, a.x)], [p10, n0, Vector2(u0, b.x)], [p11, n1, Vector2(u1, b.x)], [p00, n0, Vector2(u0, a.x)], [p11, n1, Vector2(u1, b.x)], [p01, n1, Vector2(u1, a.x)]]:
				tool.set_normal(corner[1])
				tool.set_uv(corner[2] * Vector2(1.0, 3.0))
				tool.add_vertex(corner[0])
	return tool.commit()


static func _heat_guard() -> Array:
	var points := [Vector2(-0.100, 0.0207), Vector2(-0.100, 0.0318), Vector2(-0.094, 0.0340)]
	var z := -0.094
	while z < 0.160:
		points.append(Vector2(z + 0.026, 0.0340))
		points.append(Vector2(z + 0.029, 0.0326))
		points.append(Vector2(z + 0.033, 0.0340))
		z += 0.033
	points.append(Vector2(0.166, 0.0340))
	points.append(Vector2(0.172, 0.0318))
	points.append(Vector2(0.172, 0.0207))
	return points


static func _band(z: float, radius: float, length: float) -> Array:
	var half := length * 0.5
	return [Vector2(z - half, radius - 0.004), Vector2(z - half, radius), Vector2(z + half, radius), Vector2(z + half, radius - 0.004)]


static func _wood_grain() -> ImageTexture:
	var image := Image.create(16, 128, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.09
	for y in 128:
		for x in 16:
			var grain := 0.5 + 0.5 * sin(x * 2.1 + noise.get_noise_2d(x * 0.6, y * 3.0) * 7.0)
			var shade := lerpf(0.78, 1.0, grain) * lerpf(0.9, 1.05, noise.get_noise_2d(x * 4.0, y * 0.4) * 0.5 + 0.5)
			image.set_pixel(x, y, Color(0.36, 0.17, 0.08) * shade)
	return ImageTexture.create_from_image(image)


static func _part(parent: Node3D, mesh: Mesh, surface: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = surface
	parent.add_child(instance)
	return instance


# A rounded grip: a capsule flattened across the hand.
static func _grip(parent: Node3D, at: Vector3, height: float, depth: float, surface: Material) -> MeshInstance3D:
	var shape := CapsuleMesh.new()
	shape.radius = depth * 0.5
	shape.height = height
	shape.radial_segments = 12
	shape.rings = 3
	var instance := _part(parent, shape, surface)
	instance.position = at
	instance.scale = Vector3(0.82, 1.0, 1.0)
	return instance


static func _box(parent: Node3D, at: Vector3, size: Vector3, surface: Material) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	var instance := _part(parent, shape, surface)
	instance.position = at
	return instance
