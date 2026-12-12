extends RefCounted
## A pineapple fragmentation grenade built in code: a segmented olive body, the steel fuze,
## the spoon along its side and the pull ring. Life size in meters, +Y up.

const RPG7 := preload("res://game/rpg7.gd")

const HEIGHT := 0.096
const RADIUS := 0.029
const COLUMNS := 8
const ROWS := 6
# The fuze, as a lathe profile of (height, radius) rising from the top of the body.
const FUZE := [
	Vector2(0.040, 0.0), Vector2(0.040, 0.0122), Vector2(0.052, 0.0122), Vector2(0.054, 0.0104),
	Vector2(0.066, 0.0104), Vector2(0.068, 0.0082), Vector2(0.073, 0.0082), Vector2(0.074, 0.0),
]

static var _materials := {}
static var _body: ArrayMesh
static var _fuze: ArrayMesh


static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "Grenade"
	var body := RPG7._part(root, body_mesh(), material(&"body"))
	body.name = "Body"
	if _fuze == null:
		_fuze = RPG7.lathe(FUZE, 18)
	var fuze := RPG7._part(root, _fuze, material(&"fuze"))
	fuze.rotation.x = -PI * 0.5
	# The spoon: over the fuze head, then down the side of the body, hugging its curve.
	var spoon := material(&"spoon")
	RPG7._box(root, Vector3(0.006, 0.0745, 0.0), Vector3(0.026, 0.003, 0.012), spoon)
	var lever := [[Vector3(0.0200, 0.066, 0.0), 0.0], [Vector3(0.0262, 0.046, 0.0), 0.30], [Vector3(0.0318, 0.020, 0.0), 0.12], [Vector3(0.0332, -0.006, 0.0), -0.05]]
	for index in lever.size():
		var piece := RPG7._box(root, lever[index][0], Vector3(0.003, 0.027, 0.0115), spoon)
		piece.rotation.z = lever[index][1]
	# Pin through the fuze and its ring hanging on the far side.
	var pin := RPG7._box(root, Vector3(-0.004, 0.060, 0.0), Vector3(0.034, 0.0022, 0.0022), material(&"ring"))
	pin.name = "Pin"
	var ring := TorusMesh.new()
	ring.inner_radius = 0.0098
	ring.outer_radius = 0.0122
	ring.rings = 18
	ring.ring_segments = 6
	var loop := RPG7._part(root, ring, material(&"ring"))
	loop.name = "Ring"
	loop.position = Vector3(-0.031, 0.060, 0.0)
	loop.rotation = Vector3(PI * 0.5, 0.0, 0.25)
	return root


## The grenade without its pin and ring, as thrown.
static func armed() -> Node3D:
	var root := build()
	root.get_node(^"Pin").queue_free()
	root.get_node(^"Ring").queue_free()
	return root


## The body: an egg with eight columns and six rows of raised blocks parted by grooves.
static func body_mesh() -> ArrayMesh:
	if _body != null:
		return _body
	var rings := 54
	var sides := 64
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	for row in rings + 1:
		var t := float(row) / rings
		var y := lerpf(-0.052, 0.042, t)
		var base := RADIUS * pow(maxf(sin(PI * clampf(t * 0.94 + 0.03, 0.0, 1.0)), 0.0), 0.62)
		if t > 0.9:
			base = maxf(base, 0.0118)
		var band := (t - 0.13) / 0.74
		var row_groove := 0.0
		if band > 0.0 and band < 1.0:
			var phase := absf(fposmod(band * ROWS, 1.0) - 0.5) * 2.0
			row_groove = smoothstep(0.74, 0.97, phase)
		for side in sides + 1:
			var angle := TAU * side / sides
			var column := absf(fposmod(float(side) / sides * COLUMNS, 1.0) - 0.5) * 2.0
			var groove := maxf(row_groove, smoothstep(0.78, 0.98, column) if band > -0.05 and band < 1.05 else 0.0)
			var radius := base * (1.0 - 0.12 * groove)
			tool.set_uv(Vector2(float(side) / sides, t))
			tool.add_vertex(Vector3(cos(angle) * radius, y, sin(angle) * radius))
	for row in rings:
		for side in sides:
			var a := row * (sides + 1) + side
			var b := a + sides + 1
			for index in [a, b, a + 1, a + 1, b, b + 1]:
				tool.add_index(index)
	tool.generate_normals()
	_body = tool.commit()
	return _body


static func material(kind: StringName) -> StandardMaterial3D:
	if _materials.has(kind):
		return _materials[kind]
	var made := StandardMaterial3D.new()
	made.cull_mode = BaseMaterial3D.CULL_DISABLED
	match kind:
		&"body":
			made.albedo_color = Color("#4d5433")
			made.metallic = 0.25
			made.roughness = 0.62
		&"fuze":
			made.albedo_color = Color("#3a3d38")
			made.metallic = 0.6
			made.roughness = 0.42
		&"spoon":
			made.albedo_color = Color("#585c52")
			made.metallic = 0.65
			made.roughness = 0.4
		&"ring":
			made.albedo_color = Color("#9a9a92")
			made.metallic = 0.85
			made.roughness = 0.3
	_materials[kind] = made
	return made
