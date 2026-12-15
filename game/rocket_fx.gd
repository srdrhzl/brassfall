extends Node3D
## RPG-7 effects: the round in flight with a flame of fire particles streaming from its motor, the
## white smoke trail it leaves hanging in the air, the launcher's back blast, and the blast area:
## one circle of 20 honeycomb cells (a centre cell, a ring of six, an outer ring of thirteen).
## Smoke and fire are two MultiMeshes of camera-facing cards cut from the fire_fx flipbooks, so a
## long trail is two draw calls.

const RPG7 := preload("res://game/rpg7.gd")

const MAX_SMOKE := 900
const MAX_FIRE := 220
# Dragon has a dedicated draw and budget. It cannot evict another effect.
const MAX_BREATH := 420
const BREATH_BUDGET := 160
# Spacing of trail particles along the flight path, in metres.
const SMOKE_SPACING := 0.13
const FIRE_SPACING := 0.16
# Tail of the round in its own space (the warhead centre is the origin).
const TAIL := 0.42
const WIND := Vector3(0.35, 0.0, 0.18)
# The honeycomb: seeds of 20 cells in a unit circle, relaxed so every inner cell is a hexagon.
const RING_SIX := 0.425
const RING_THIRTEEN := 0.81
const CELL_GAP := 0.028
const CELL_STAGGER := 0.11

const PUFF_SHADER := """
shader_type spatial;
render_mode unshaded, BLEND, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords;

uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(8.0, 8.0);
uniform float shade_bottom = 0.0;
// Smoke cards keep only the flipbook's shape and light: the colour comes from the tint.
uniform float recolor = 0.0;

varying vec4 tint;
varying vec2 cell_uv;
varying float cell;

void vertex() {
	// Per card: INSTANCE_CUSTOM.x size, .y spin, .z flipbook frame. COLOR: tint and opacity.
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec2 corner = vec2(UV.x - 0.5, 0.5 - UV.y);
	float c = cos(INSTANCE_CUSTOM.y);
	float s = sin(INSTANCE_CUSTOM.y);
	vec2 turned = vec2(corner.x * c - corner.y * s, corner.x * s + corner.y * c) * INSTANCE_CUSTOM.x;
	VERTEX = origin + INV_VIEW_MATRIX[0].xyz * turned.x + INV_VIEW_MATRIX[1].xyz * turned.y;
	tint = COLOR;
	cell_uv = UV;
	cell = INSTANCE_CUSTOM.z;
}

void fragment() {
	float row = floor((cell + 0.5) / grid.x);
	float column = cell - row * grid.x;
	vec4 color = texture(sheet, (vec2(column, row) + cell_uv) / grid);
	vec3 rgb = color.rgb;
	float density = color.a;
	if (recolor > 0.5) {
		float light = dot(rgb, vec3(0.3, 0.5, 0.2));
		rgb = vec3(mix(0.74, 1.0, smoothstep(0.05, 0.45, light)));
		density = pow(color.a, 0.75);
	}
	ALBEDO = min(rgb * tint.rgb * mix(1.0, 0.8, cell_uv.y * shade_bottom), vec3(1.0));
	ALPHA = clamp(density * tint.a, 0.0, 1.0);
}
"""

# Use the full 2:1 proportions of each animated flame. Mix the hot core over the
# terrain instead of adding it to white snow. Thin glowing embers share this draw.
const BREATH_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords;

uniform sampler2D sheet : source_color, filter_linear, repeat_disable;
uniform vec2 grid;
varying vec4 tint;
varying vec2 cell;
varying float spark;
varying vec2 phase;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float c = cos(INSTANCE_CUSTOM.y);
	float s = sin(INSTANCE_CUSTOM.y);
	spark = INSTANCE_CUSTOM.w;
	phase = origin.xz * vec2(3.79, 5.13) + vec2(origin.y * 7.03);
	float aspect = mix(0.64, 0.21, spark);
	vec2 corner = vec2((UV.x - 0.5) * aspect, mix(0.78, 0.50, spark) - UV.y);
	vec2 turn = mat2(vec2(c, s), vec2(-s, c)) * corner * INSTANCE_CUSTOM.x;
	VERTEX = origin + INV_VIEW_MATRIX[0].xyz * turn.x + INV_VIEW_MATRIX[1].xyz * turn.y;
	tint = COLOR;
	cell = vec2(mod(INSTANCE_CUSTOM.z, grid.x), floor(INSTANCE_CUSTOM.z / grid.x));
}

void fragment() {
	vec2 st = UV * 2.0 - 1.0;
	if (spark > 0.5) {
		ALBEDO = tint.rgb;
		ALPHA = tint.a * (1.0 - smoothstep(0.18, 1.0, dot(st, st)));
	} else {
		// Break up the bases of neighbouring tongues as the plume spreads.
		vec2 uv = UV;
		uv.x += sin(phase.x + uv.y * 13.0 + TIME * 9.0) * 0.037
				+ sin(phase.y + uv.y * 26.0 - TIME * 17.0) * 0.018;
		uv.y += sin(phase.y + uv.x * 9.0 + TIME * 11.0) * 0.063;
		vec4 f = texture(sheet, (cell + clamp(uv, vec2(0.01), vec2(0.99))) / grid);
		float soft = 1.0 - smoothstep(0.77, 1.0, max(abs(st.x), abs(st.y)));
		vec3 hot = f.rgb * vec3(1.66, 1.19, 0.83);
		ALBEDO = min(vec3(1.0), hot * tint.rgb);
		ALPHA = clamp(f.a * tint.a * soft * 1.18, 0.0, 1.0);
	}
}
"""

const CELL_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// age < 0 draws the aiming preview; from 0 the cells flare from the centre outwards and cool.
uniform float age = -1.0;
uniform float strength = 1.0;
uniform float stagger = 0.11;

varying vec2 info;

void vertex() {
	// COLOR.r: ring (0 centre, 0.5 inner ring, 1 outer ring); COLOR.g: 0 at a cell's centre, 1 on its rim.
	info = COLOR.rg;
}

void fragment() {
	float rim = smoothstep(0.84, 0.93, info.y);
	vec3 rgb;
	if (age < 0.0) {
		rgb = mix(vec3(1.0, 0.62, 0.28) * 0.05, vec3(1.0, 0.82, 0.52) * 0.55, rim);
	} else {
		float t = age - info.x * stagger * 2.0;
		float on = smoothstep(0.0, 0.035, t);
		float cool = exp(-max(t, 0.0) * 1.9);
		vec3 hot = mix(vec3(1.0, 0.36, 0.08), vec3(1.0, 0.86, 0.55), rim * cool);
		rgb = hot * on * cool * mix(0.32, 1.7, rim);
	}
	ALBEDO = rgb * strength;
}
"""


class Puff:
	var ember := false
	var position := Vector3.ZERO
	var velocity := Vector3.ZERO
	var drag := 1.0
	var age := 0.0
	var life := 1.0
	var size := 0.3
	var grow := 1.0
	var growth := 1.6
	var spin := 0.0
	var spin_rate := 0.0
	var frame := 0.0
	var fps := 0.0
	var frames := 64
	var color := Color.WHITE
	var cooled := Color.WHITE
	var cool_time := 0.3
	var peak := 1.0
	var fade_in := 0.04


class Layer:
	var puffs: Array[Puff] = []
	var limit := 0
	var multimesh := MultiMesh.new()
	var buffer := PackedFloat32Array()


## A round in flight. The run moves it each physics tick; particles follow its drawn position.
class Flight:
	var model: Node3D
	var light: OmniLight3D
	var direction := Vector3.FORWARD
	var roll := 0.0
	var last_tail := Vector3.INF
	var smoke_due := 0.0
	var fire_due := 0.0
	var age := 0.0
	# The world scale of the launcher that fired it: the actors are drawn larger than life.
	var size := 1.0


class Burst:
	var node: MeshInstance3D
	var material: ShaderMaterial
	var age := 0.0
	var life := 1.6


class Glow:
	var light: OmniLight3D
	var age := 0.0
	var life := 0.3
	var peak := 6.0


var random := RandomNumberGenerator.new()
var smoke: Layer
var fire: Layer
var breath: Layer
var breath_rng := RandomNumberGenerator.new()
var breath_left := BREATH_BUDGET
var flights: Array[Flight] = []
var bursts: Array[Burst] = []
var glows: Array[Glow] = []
var preview: MeshInstance3D
var cells_mesh: ArrayMesh
var smoke_sheet: Texture2D
var fire_sheet: Texture2D
var ground_y := 0.0


func setup(fire_fx: Node3D, rng: RandomNumberGenerator, floor_y: float) -> void:
	random.seed = hash(str(rng.seed) + "rocket")
	ground_y = floor_y
	smoke_sheet = fire_fx.smoke.texture
	fire_sheet = fire_fx.small.texture
	smoke = _layer(MAX_SMOKE, smoke_sheet, Vector2(8, 8), false)
	fire = _layer(MAX_FIRE, fire_sheet, Vector2(5, 5), true)
	breath_rng.seed = hash(str(rng.seed) + "dragon")
	breath = _layer(MAX_BREATH, fire_fx.flame.texture, fire_fx.flame.grid, false, BREATH_SHADER)
	cells_mesh = honeycomb_mesh()
	preview = MeshInstance3D.new()
	preview.mesh = cells_mesh
	preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	preview.material_override = _cell_material(-1.0)
	preview.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	preview.visible = false
	add_child(preview)


func _layer(limit: int, sheet: Texture2D, grid: Vector2, additive: bool, source := PUFF_SHADER) -> Layer:
	var layer := Layer.new()
	layer.limit = limit
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	layer.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	layer.multimesh.use_colors = true
	layer.multimesh.use_custom_data = true
	layer.multimesh.mesh = quad
	layer.multimesh.instance_count = limit
	layer.multimesh.visible_instance_count = 0
	layer.buffer.resize(limit * 20)
	var shader := Shader.new()
	shader.code = source.replace("BLEND", "blend_add" if additive else "blend_mix")
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("sheet", sheet)
	material.set_shader_parameter("grid", grid)
	if source == PUFF_SHADER:
		material.set_shader_parameter("shade_bottom", 0.0 if additive else 1.0)
		material.set_shader_parameter("recolor", 0.0 if additive else 1.0)
		material.render_priority = 2 if additive else 1
	else:
		material.render_priority = 3
	var node := MultiMeshInstance3D.new()
	node.multimesh = layer.multimesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.custom_aabb = AABB(Vector3(-4000, -50, -4000), Vector3(8000, 200, 8000))
	add_child(node)
	return layer


# ------------------------------------------------------------------ flight

## A round leaves the muzzle: the warhead model with its motor and fins, and a light for the flame.
func launch(at: Vector3, direction: Vector3, size := 1.0, body: Node3D = null) -> Flight:
	var flight := Flight.new()
	flight.size = size
	flight.direction = direction.normalized()
	flight.model = Node3D.new()
	var shell := body
	if shell == null:
		shell = RPG7.rocket(true)
		shell.position.z = 0.62
	flight.model.add_child(shell)
	add_child(flight.model)
	flight.light = OmniLight3D.new()
	flight.light.light_color = Color(1.0, 0.62, 0.3)
	flight.light.omni_range = 5.5
	flight.light.light_energy = 3.2
	flight.light.shadow_enabled = false
	flight.light.position = Vector3(0, 0, TAIL + 0.25)
	flight.model.add_child(flight.light)
	move(flight, at, direction)
	flight.model.reset_physics_interpolation()
	flights.append(flight)
	return flight


## Called by the run each physics tick with the round's new position.
func move(flight: Flight, at: Vector3, direction: Vector3) -> void:
	if not is_instance_valid(flight.model):
		return
	flight.direction = direction.normalized()
	flight.roll += 0.35
	var up := Vector3.UP if absf(flight.direction.y) < 0.98 else Vector3.RIGHT
	var basis := Basis.looking_at(flight.direction, up) * Basis(Vector3.BACK, flight.roll)
	flight.model.global_transform = Transform3D(basis.scaled_local(Vector3.ONE * flight.size), at)


## The round strikes: the model and its light go, the smoke it left keeps hanging.
func detonate(flight: Flight) -> void:
	_emit_trail(flight, 0.0)
	flights.erase(flight)
	if is_instance_valid(flight.model):
		flight.model.queue_free()


## The launch: a flash at the muzzle and fire and smoke thrown out of the venturi behind the gunner.
func backblast(exhaust: Vector3, backward: Vector3, muzzle: Vector3, forward: Vector3, k := 1.0) -> void:
	backward = backward.normalized()
	forward = forward.normalized()
	for i in 18:
		var puff := _smoke(exhaust + backward * random.randf_range(0.0, 0.4))
		puff.velocity = (backward + _scatter(0.45)).normalized() * random.randf_range(3.5, 9.5) * k + Vector3.UP * 0.3
		puff.drag = 3.2
		puff.size = random.randf_range(0.35, 0.6) * k
		puff.grow = random.randf_range(1.6, 2.6)
		puff.growth = 2.2
		puff.life = random.randf_range(1.6, 2.6)
		puff.peak = random.randf_range(0.5, 0.75)
		puff.color = Color(1.0, 0.82, 0.62)
		puff.cooled = Color(0.86, 0.85, 0.83)
		puff.cool_time = 0.25
	for i in 12:
		var flame := _fire(exhaust + backward * random.randf_range(0.0, 0.25))
		flame.velocity = (backward + _scatter(0.35)).normalized() * random.randf_range(5.0, 12.0) * k
		flame.size = random.randf_range(0.5, 0.85) * k
		flame.life = random.randf_range(0.08, 0.16)
	for i in 6:
		var flame := _fire(muzzle + forward * random.randf_range(0.0, 0.3))
		flame.velocity = (forward + _scatter(0.5)).normalized() * random.randf_range(2.0, 5.0) * k
		flame.size = random.randf_range(0.3, 0.5) * k
		flame.life = random.randf_range(0.05, 0.09)
	for i in 5:
		var puff := _smoke(muzzle + forward * random.randf_range(0.0, 0.4))
		puff.velocity = (forward + _scatter(0.6)).normalized() * random.randf_range(1.0, 3.0) * k
		puff.drag = 2.5
		puff.size = 0.3 * k
		puff.grow = 1.3
		puff.life = random.randf_range(1.0, 1.6)
		puff.peak = 0.45
	_glow(exhaust - backward * 0.3, 7.0, 6.0, 0.22)


func _emit_trail(flight: Flight, delta: float) -> void:
	if not is_instance_valid(flight.model):
		return
	var drawn := flight.model.get_global_transform_interpolated()
	var tail := drawn.origin + drawn.basis.z * TAIL
	var back := drawn.basis.z.normalized()
	var k := flight.size
	if not flight.last_tail.is_finite():
		flight.last_tail = tail
	var path := tail - flight.last_tail
	var length := path.length()
	# Smoke: one card every SMOKE_SPACING metres, placed along the path the tail swept this frame.
	flight.smoke_due += length
	while flight.smoke_due >= SMOKE_SPACING * k:
		flight.smoke_due -= SMOKE_SPACING * k
		var at := tail - path.normalized() * flight.smoke_due if length > 0.0 else tail
		var puff := _smoke(at + back * 0.15 * k + _scatter(0.04 * k))
		puff.velocity = back * random.randf_range(0.8, 1.8) + _scatter(0.25) + Vector3.UP * random.randf_range(0.05, 0.25)
		puff.drag = 1.6
		puff.size = random.randf_range(0.30, 0.42) * k
		puff.grow = random.randf_range(2.0, 2.8)
		puff.growth = 0.9
		puff.life = random.randf_range(4.0, 5.5)
		puff.peak = random.randf_range(0.62, 0.8)
		puff.color = Color(1.0, 0.86, 0.66)
		puff.cooled = Color(0.95, 0.95, 0.94)
		puff.cool_time = 0.18
	# Flame: particles thrown back from the motor; they shrink and redden as they fall behind.
	flight.fire_due += length
	while flight.fire_due >= FIRE_SPACING * k:
		flight.fire_due -= FIRE_SPACING * k
		var at := tail - path.normalized() * flight.fire_due if length > 0.0 else tail
		var flame := _fire(at + _scatter(0.03))
		flame.velocity = back * random.randf_range(4.0, 9.0) + _scatter(0.6)
		flame.size = random.randf_range(0.34, 0.52) * k
		flame.life = random.randf_range(0.10, 0.20)
	if delta > 0.0:
		# The bright core sits on the nozzle every frame and flickers.
		var core := _fire(tail + back * 0.12 * k)
		core.size = random.randf_range(0.55, 0.75) * k
		core.life = maxf(delta * 1.05, 0.012)
		core.growth = 0.0
		core.color = Color(1.0, 0.92, 0.7)
		core.cooled = core.color
		flight.light.light_energy = random.randf_range(2.6, 3.8)
	flight.last_tail = tail


# ------------------------------------------------------------------ blast area

## The 20 cells in one circle, flaring outward from the centre and cooling.
func honeycomb(center: Vector3, radius: float) -> void:
	var burst := Burst.new()
	burst.node = MeshInstance3D.new()
	burst.node.mesh = cells_mesh
	burst.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	burst.node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	burst.material = _cell_material(0.0)
	burst.node.material_override = burst.material
	burst.node.position = Vector3(center.x, ground_y + 0.035, center.z)
	burst.node.scale = Vector3.ONE * radius
	add_child(burst.node)
	bursts.append(burst)


## The aiming preview: where the next round lands and what it covers.
func show_preview(center: Vector3, radius: float, shown: bool) -> void:
	if preview == null:
		return
	preview.visible = shown
	if shown:
		preview.position = Vector3(center.x, ground_y + 0.03, center.z)
		preview.scale = Vector3.ONE * radius


## Seeds of the 20 cells, unit circle.
static func cell_seeds() -> PackedVector2Array:
	var seeds := PackedVector2Array([Vector2.ZERO])
	for index in 6:
		seeds.append(Vector2.from_angle(TAU * index / 6.0) * RING_SIX)
	for index in 13:
		seeds.append(Vector2.from_angle(TAU * index / 13.0) * RING_THIRTEEN)
	return seeds


## The cell of each seed: the part of the unit circle closer to it than to any other seed.
static func cell_polygons() -> Array[PackedVector2Array]:
	var seeds := cell_seeds()
	var circle := PackedVector2Array()
	for index in 72:
		circle.append(Vector2.from_angle(TAU * index / 72.0))
	var cells: Array[PackedVector2Array] = []
	for i in seeds.size():
		var cell := circle
		for j in seeds.size():
			if i != j:
				cell = _clip(cell, seeds[i], seeds[j])
		cells.append(cell)
	return cells


static func honeycomb_mesh() -> ArrayMesh:
	var seeds := cell_seeds()
	var cells := cell_polygons()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in cells.size():
		var shrunk := Geometry2D.offset_polygon(cells[index], -CELL_GAP, Geometry2D.JOIN_MITER)
		if shrunk.is_empty():
			continue
		var rim: PackedVector2Array = shrunk[0]
		var middle := Vector2.ZERO
		for point in rim:
			middle += point
		middle /= rim.size()
		var ring := 0.0 if index == 0 else (0.5 if index <= 6 else 1.0)
		for k in rim.size():
			var a := rim[k]
			var b := rim[(k + 1) % rim.size()]
			for corner in [[middle, 0.0], [a, 1.0], [b, 1.0]]:
				var point: Vector2 = corner[0]
				tool.set_color(Color(ring, corner[1], 0.0))
				tool.set_normal(Vector3.UP)
				tool.add_vertex(Vector3(point.x, 0.0, point.y))
	return tool.commit()


# Keep the side of the bisector between `own` and `other` that holds `own`.
static func _clip(polygon: PackedVector2Array, own: Vector2, other: Vector2) -> PackedVector2Array:
	var normal := other - own
	var limit := (other.length_squared() - own.length_squared()) * 0.5
	var kept := PackedVector2Array()
	for index in polygon.size():
		var a := polygon[index]
		var b := polygon[(index + 1) % polygon.size()]
		var da := a.dot(normal) - limit
		var db := b.dot(normal) - limit
		if da <= 0.0:
			kept.append(a)
		if (da < 0.0) != (db < 0.0):
			kept.append(a.lerp(b, da / (da - db)))
	return kept


func _cell_material(age: float) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = CELL_SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("age", age)
	material.set_shader_parameter("stagger", CELL_STAGGER)
	material.render_priority = -1
	return material


# ------------------------------------------------------------------ particles

## A wisp of grey fuse smoke behind a thrown grenade.
func fuse_wisp(at: Vector3, size := 1.0) -> void:
	var puff := _smoke(at + _scatter(0.03 * size))
	puff.velocity = Vector3.UP * random.randf_range(0.2, 0.45) + _scatter(0.15)
	puff.drag = 1.2
	puff.size = random.randf_range(0.16, 0.24) * size
	puff.grow = random.randf_range(1.4, 2.0)
	puff.growth = 0.8
	puff.life = random.randf_range(0.9, 1.4)
	puff.peak = random.randf_range(0.35, 0.5)
	puff.color = Color(0.78, 0.78, 0.76)
	puff.cooled = Color(0.88, 0.88, 0.86)
	puff.cool_time = 0.3


## A burst of colored light and sparkle where a power-up appears or fades.
func flash(at: Vector3, color: Color) -> void:
	_glow(at, 4.0, 4.5, 0.45)
	glows[-1].light.light_color = Color(color, 1.0)
	for i in 10:
		var puff := _smoke(at + _scatter(0.25))
		var out := _scatter(1.0)
		puff.velocity = out.normalized() * random.randf_range(1.2, 2.4) if not out.is_zero_approx() else Vector3.UP
		puff.drag = 3.0
		puff.size = random.randf_range(0.18, 0.3)
		puff.grow = 1.8
		puff.growth = 1.2
		puff.life = random.randf_range(0.5, 0.8)
		puff.peak = color.a * 0.55
		puff.color = Color(color.lightened(0.4), 1.0)
		puff.cooled = Color(color, 1.0)
		puff.cool_time = 0.25


## A signal flare's colored smoke rising from where a shell will land.
func marker_smoke(at: Vector3, color: Color) -> void:
	var puff := _smoke(Vector3(at.x, ground_y + 0.15, at.z) + Vector3(_scatter(0.12).x, 0.0, _scatter(0.12).z))
	puff.velocity = Vector3.UP * random.randf_range(1.4, 2.4) + WIND * 0.8 + _scatter(0.3)
	puff.drag = 0.6
	puff.size = random.randf_range(0.32, 0.46)
	puff.grow = random.randf_range(4.0, 5.5)
	puff.growth = 0.8
	puff.life = random.randf_range(2.0, 2.8)
	puff.peak = random.randf_range(0.85, 0.95)
	puff.color = color
	puff.cooled = color.lerp(Color(0.8, 0.8, 0.8), 0.25)
	puff.cool_time = 1.4


## A small colored wisp curling up: poison and plague.
func tinted_wisp(at: Vector3, color: Color, size := 1.0) -> void:
	var puff := _smoke(at)
	puff.velocity = Vector3.UP * random.randf_range(0.35, 0.7) + _scatter(0.2)
	puff.drag = 1.4
	puff.size = random.randf_range(0.12, 0.2) * size
	puff.grow = random.randf_range(1.8, 2.6)
	puff.growth = 1.0
	puff.life = random.randf_range(0.7, 1.1)
	puff.peak = random.randf_range(0.45, 0.6)
	puff.color = color.lightened(0.2)
	puff.cooled = color.darkened(0.2)
	puff.cool_time = 0.5


## Sample the actual path at irregular distances. Carry the next gap between
## physics steps so even a slow-motion shot cannot pile up particles in one spot.
func dragon_segment(start: Vector3, direction: Vector3, distance: float, traveled: float,
		pellet: int, gap: float, camera: Camera3D) -> float:
	if breath == null or breath_left == 0 or distance <= 0.0:
		return gap
	var scale := clampf(camera.size / 20.0, 1.0, 1.45)
	var end := minf(distance, 30.0 * scale - traveled)
	if end <= 0.0:
		return 0.0
	var primary := pellet == 0
	# A few brief pools of warm light follow the flame. Never light each pellet.
	if primary and glows.size() < 6:
		for mark in [1.5, 4.8, 8.5]:
			if traveled <= mark and traveled + end > mark:
				_glow(start + direction * (mark - traveled), 2.6, 3.8, 0.19)
				glows[-1].light.light_color = Color(1.0, 0.46, 0.11)
	if traveled == 0.0 and not primary:
		gap = breath_rng.randf_range(0.65, 2.8)
	var local := camera.global_basis.inverse() * direction
	var back := Vector2(-local.x, -local.y).normalized()
	var spin := wrapf(back.angle() - PI * 0.5, -PI, PI)
	var side := direction.cross(Vector3.UP).normalized()
	while gap < end and breath_left > 0:
		var along := traveled + gap
		var strength := 1.0 - smoothstep(12.0 * scale, 30.0 * scale, along)
		var scatter := minf(0.46, 0.035 + along * 0.054) * (0.65 if primary else 1.0)
		var at := start + direction * gap + side * breath_rng.randf_range(-scatter, scatter)
		at.y += breath_rng.randf_range(-scatter, scatter)
		var ember := not primary and breath_rng.randf() < 0.58
		var size := scale * lerpf(0.54, 1.0, strength) * minf(1.0, 0.64 + along * 0.13)
		var delay := minf(0.055, gap * 0.003)
		_breath_puff(at, direction, spin, size * (1.0 if primary else 0.68), strength, delay, ember)
		if primary and breath_left > 0 and breath_rng.randf() < 0.38:
			_breath_puff(at, direction, spin, scale, strength, delay, true)
		gap += (breath_rng.randf_range(0.115, 0.390) if primary else breath_rng.randf_range(1.45, 3.15)) * scale
	return maxf(0.0, gap - distance)


func _breath_puff(at: Vector3, direction: Vector3, spin: float, scale: float, strength: float,
		delay: float, ember: bool) -> void:
	var p := Puff.new()
	p.position = at
	p.ember = ember
	p.age = -delay
	p.fade_in = 0.0
	p.peak = strength * breath_rng.randf_range(0.86, 1.0)
	p.frame = breath_rng.randi_range(0, 63)
	p.fps = breath_rng.randf_range(26.0, 44.0)
	p.spin = spin * breath_rng.randf_range(0.81, 1.14) + breath_rng.randf_range(-0.55, 0.55)
	p.spin_rate = -p.spin * breath_rng.randf_range(1.3, 3.6)
	p.drag = 4.8
	p.growth = -1.0
	p.grow = 0.35
	p.life = breath_rng.randf_range(0.20, 0.35)
	p.size = scale * breath_rng.randf_range(1.32, 2.78)
	p.velocity = direction * breath_rng.randf_range(0.6, 2.7) + Vector3.UP * breath_rng.randf_range(1.3, 3.1)
	p.color = Color(1.0, breath_rng.randf_range(0.73, 1.0), breath_rng.randf_range(0.48, 0.98))
	p.cooled = Color(1.0, 0.53, 0.22)
	p.cool_time = 0.17
	if ember:
		p.life = breath_rng.randf_range(0.24, 0.48)
		p.size = scale * breath_rng.randf_range(0.12, 0.33)
		p.velocity = direction * breath_rng.randf_range(2.0, 8.0) + Vector3(
			breath_rng.randf_range(-3.0, 3.0), breath_rng.randf_range(0.5, 6.5), breath_rng.randf_range(-3.0, 3.0))
		p.spin_rate = breath_rng.randf_range(-4.0, 4.0)
		p.cooled = Color(1.0, 0.34, 0.05)
	_add(breath, p)
	breath_left -= 1


## Small flame used by perk combos.
func flame_lick(at: Vector3, direction: Vector3) -> void:
	var puff := _fire(at + _scatter(0.03))
	puff.velocity = -direction * random.randf_range(0.5, 1.2) + Vector3.UP * random.randf_range(0.3, 0.8)
	puff.size = random.randf_range(0.1, 0.16)
	puff.life = random.randf_range(0.18, 0.3)
	puff.peak = 0.95


func _smoke(at: Vector3) -> Puff:
	var puff := Puff.new()
	puff.position = at
	puff.frames = 64
	puff.frame = random.randi_range(0, 63)
	puff.fps = random.randf_range(6.0, 11.0)
	puff.spin = random.randf() * TAU
	puff.spin_rate = random.randf_range(-0.5, 0.5)
	puff.color = Color(0.95, 0.95, 0.94)
	puff.cooled = puff.color
	puff.fade_in = 0.06
	_add(smoke, puff)
	return puff


func _fire(at: Vector3) -> Puff:
	var puff := Puff.new()
	puff.position = at
	puff.frames = 25
	puff.frame = random.randi_range(3, 7)
	puff.fps = 0.0
	puff.spin = random.randf() * TAU
	puff.spin_rate = random.randf_range(-3.0, 3.0)
	puff.drag = 4.0
	puff.growth = -2.6
	puff.grow = 0.35
	puff.color = Color(1.0, 0.88, 0.6)
	puff.cooled = Color(1.0, 0.42, 0.12)
	puff.cool_time = 0.1
	puff.fade_in = 0.0
	_add(fire, puff)
	return puff


func _add(layer: Layer, puff: Puff) -> void:
	if layer.puffs.size() >= layer.limit:
		layer.puffs.remove_at(0)
	layer.puffs.append(puff)


func _scatter(amount: float) -> Vector3:
	return Vector3(random.randf_range(-1, 1), random.randf_range(-1, 1), random.randf_range(-1, 1)) * amount


func _glow(at: Vector3, peak: float, reach: float, life: float) -> void:
	var glow := Glow.new()
	glow.light = OmniLight3D.new()
	glow.light.light_color = Color(1.0, 0.72, 0.42)
	glow.light.omni_range = reach
	glow.light.shadow_enabled = false
	glow.light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(glow.light)
	glow.light.global_position = at
	glow.peak = peak
	glow.life = life
	glows.append(glow)


func _process(delta: float) -> void:
	for flight in flights:
		flight.age += delta
		_emit_trail(flight, delta)
	_advance(smoke, delta)
	_advance(fire, delta)
	breath_left = BREATH_BUDGET
	if not breath.puffs.is_empty():
		_advance(breath, delta)
	for index in range(bursts.size() - 1, -1, -1):
		var burst := bursts[index]
		burst.age += delta
		burst.material.set_shader_parameter("age", burst.age)
		if burst.age >= burst.life:
			burst.node.queue_free()
			bursts.remove_at(index)
	for index in range(glows.size() - 1, -1, -1):
		var glow := glows[index]
		glow.age += delta
		glow.light.light_energy = glow.peak * maxf(0.0, 1.0 - glow.age / glow.life)
		if glow.age >= glow.life:
			glow.light.queue_free()
			glows.remove_at(index)


func _advance(layer: Layer, delta: float) -> void:
	var live := 0
	var data := layer.buffer
	for index in range(layer.puffs.size() - 1, -1, -1):
		var puff := layer.puffs[index]
		puff.age += delta
		if puff.age >= puff.life:
			layer.puffs.remove_at(index)
	for puff in layer.puffs:
		if puff.age < 0.0:
			continue
		puff.velocity *= exp(-puff.drag * delta)
		puff.position += (puff.velocity + WIND * 0.4) * delta
		puff.spin += puff.spin_rate * delta
		var t := puff.age / puff.life
		var scale := puff.size * (1.0 + (puff.grow - 1.0) * (1.0 - exp(-puff.age * absf(puff.growth)))) if puff.growth >= 0.0 else puff.size * lerpf(1.0, puff.grow, t)
		var fade := (minf(1.0, puff.age / puff.fade_in) if puff.fade_in > 0.0 else 1.0) * pow(1.0 - t, 1.6) * puff.peak
		var tint := puff.color.lerp(puff.cooled, minf(1.0, puff.age / maxf(0.001, puff.cool_time)))
		var frame := fmod(puff.frame + puff.age * puff.fps, float(puff.frames))
		var base := live * 20
		data[base] = 1.0; data[base + 1] = 0.0; data[base + 2] = 0.0; data[base + 3] = puff.position.x
		data[base + 4] = 0.0; data[base + 5] = 1.0; data[base + 6] = 0.0; data[base + 7] = puff.position.y
		data[base + 8] = 0.0; data[base + 9] = 0.0; data[base + 10] = 1.0; data[base + 11] = puff.position.z
		data[base + 12] = tint.r; data[base + 13] = tint.g; data[base + 14] = tint.b; data[base + 15] = fade
		data[base + 16] = scale; data[base + 17] = puff.spin; data[base + 18] = floorf(frame); data[base + 19] = 1.0 if puff.ember else 0.0
		live += 1
	layer.buffer = data
	layer.multimesh.buffer = data
	layer.multimesh.visible_instance_count = live


## Everything goes at once: a new run or the end of one.
func clear() -> void:
	for flight in flights:
		if is_instance_valid(flight.model):
			flight.model.queue_free()
	flights.clear()
	for burst in bursts:
		burst.node.queue_free()
	bursts.clear()
	for glow in glows:
		glow.light.queue_free()
	glows.clear()
	breath_left = BREATH_BUDGET
	for layer in [smoke, fire, breath]:
		if layer != null:
			layer.puffs.clear()
			layer.multimesh.visible_instance_count = 0
