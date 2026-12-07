extends Node3D

const MAX_FLIGHTS := 12
const MAX_IMPACTS := 8
const FLIGHT_LIGHTS := 2
const IMPACT_LIGHTS := 2
const FLOOR_HEIGHT := preload("res://game/ground_plane.gd").LIGHT

const HEAD_SOURCE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform float power = 0.0;
uniform float heat = 0.0;

void fragment() {
	vec2 point = UV * 2.0 - 1.0;
	float haze = length((point + vec2(0.08, 0.0)) / vec2(0.88, 0.92));
	float halo = pow(1.0 - smoothstep(0.0, 1.0, haze), 2.1);
	float ring = length(point / vec2(0.43, 0.28));
	float sheath = pow(1.0 - smoothstep(0.02, 1.0, ring), 2.15);
	vec2 core_point = point + vec2(0.064, 0.0);
	core_point.x -= clamp(core_point.x, -0.10, 0.10);
	float edge = length(core_point / vec2(0.092, 0.075));
	float core = 1.0 - smoothstep(0.26, 1.0, edge);
	vec3 glow = vec3(1.0, 0.24, 0.021) * halo * mix(0.24, 0.72, heat)
		+ vec3(1.0, 0.56, 0.12) * sheath * 0.72
		+ vec3(1.0, 0.93, 0.63) * core * 0.93;
	float peak = max(glow.r, 0.001);
	ALBEDO = glow / peak;
	ALPHA = min(1.0, peak * power);
}
"""

const POOL_SOURCE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform float power = 0.0;
uniform float focus = 0.0;

void fragment() {
	vec2 point = UV * 2.0 - 1.0;
	float distance_to_center = length(point);
	float edge = 1.0 - smoothstep(0.0, 1.0, distance_to_center);
	float inner = pow(edge, 3.4);
	float outer = pow(edge, 1.5);
	vec3 tint = mix(vec3(1.0, 0.28, 0.035), vec3(1.0, 0.62, 0.25), inner * focus);
	ALBEDO = tint;
	ALPHA = min(1.0, (outer * 0.40 + inner * 0.60) * power);
}
"""


class Flight:
	var tracer_id := 0
	var heat := 0.0
	var weight := 1.0
	var head: MeshInstance3D
	var ground: MeshInstance3D
	var light: OmniLight3D


class Impact:
	var duration := 0.0
	var remaining := 0.0
	var strength := 0.0
	var size := 0.0
	var grounded := 0.0
	var flash: MeshInstance3D
	var ground: MeshInstance3D
	var light: OmniLight3D


var camera: Camera3D
var reference_stage := true
var _pressure := 0.0
var _flights: Array[Flight] = []
var _impacts: Array[Impact] = []
var _flight_lights: Array[OmniLight3D] = []
var _impact_lights: Array[OmniLight3D] = []
var _quad := QuadMesh.new()
var _plane := PlaneMesh.new()
var _head_shader := Shader.new()
var _pool_shader := Shader.new()


func _ready() -> void:
	name = "Combat Glow"
	_quad.size = Vector2(2.0, 2.0)
	_plane.size = Vector2(2.0, 2.0)
	_head_shader.code = HEAD_SOURCE
	_pool_shader.code = POOL_SOURCE
	for index in FLIGHT_LIGHTS:
		_flight_lights.append(_make_light("Projectile Light"))
	for index in IMPACT_LIGHTS:
		_impact_lights.append(_make_light("Impact Light"))


func shot_fired(rifle: bool) -> void:
	# Weight the slower shotgun cycle so both weapons can build heat through sustained fire.
	_pressure = minf(1.32, _pressure + (0.22 if rifle else 0.48))


func begin_projectile(id: int, at: Vector3, direction: Vector3, rifle: bool, primary: bool) -> void:
	var flight: Flight
	for slot in _flights:
		if slot.tracer_id == 0:
			flight = slot
			break
	if flight == null:
		if _flights.size() >= MAX_FLIGHTS:
			return
		flight = Flight.new()
		flight.head = _make_receiver("Projectile Head", _quad, _head_shader, 2)
		flight.ground = _make_receiver("Projectile Floor Light", _plane, _pool_shader, 1)
		_flights.append(flight)
	flight.tracer_id = id
	flight.heat = _heat() * (1.0 if primary else 0.66)
	flight.weight = (1.0 if rifle else 0.9) if primary else 0.73
	flight.head.material_override.set_shader_parameter("heat", flight.heat)
	flight.head.material_override.set_shader_parameter("power", lerpf(0.31, 1.27, flight.heat) * flight.weight)
	flight.ground.material_override.set_shader_parameter("focus", flight.heat * 0.6)
	if flight.heat > 0.43:
		flight.light = _borrow_light(_flight_lights, lerpf(1.80, 2.75, flight.heat))
	_place_flight(flight, at, direction)
	flight.head.show()
	flight.ground.show()


func move_projectile(id: int, at: Vector3, direction: Vector3) -> void:
	for flight in _flights:
		if flight.tracer_id == id:
			_place_flight(flight, at, direction)
			return


func end_projectile(id: int) -> void:
	for flight in _flights:
		if flight.tracer_id == id:
			flight.head.hide()
			flight.ground.hide()
			if flight.light != null:
				flight.light.hide()
			flight.light = null
			flight.tracer_id = 0
			return


func impact(at: Vector3, normal: Vector3, surface: StringName) -> void:
	var pulse: Impact
	for slot in _impacts:
		if pulse == null or slot.remaining < pulse.remaining:
			pulse = slot
		if pulse.remaining <= 0.0:
			break
	if pulse == null or (pulse.remaining > 0.0 and _impacts.size() < MAX_IMPACTS):
		pulse = Impact.new()
		pulse.flash = _make_receiver("Impact Flash", _quad, _pool_shader, 2)
		pulse.ground = _make_receiver("Impact Floor Light", _plane, _pool_shader, 1)
		_impacts.append(pulse)
	if pulse.light != null:
		pulse.light.hide()
	pulse.light = null
	var heat := _heat()
	var scale_factor := 1.0
	match surface:
		&"metal":
			scale_factor = 1.13
		&"earth":
			scale_factor = 0.76
		&"flesh":
			scale_factor = 0.68
	pulse.strength = lerpf(0.23, 0.88, heat) * scale_factor
	pulse.duration = lerpf(0.105, 0.225, heat)
	pulse.remaining = pulse.duration
	pulse.size = lerpf(0.54, 1.35, heat) * scale_factor
	pulse.grounded = 1.0 / (1.0 + maxf(0.0, at.y) * 0.65)
	var origin := at + normal * 0.085
	pulse.flash.global_position = origin
	pulse.flash.material_override.set_shader_parameter("focus", 1.0)
	pulse.flash.show()
	pulse.ground.global_position = Vector3(origin.x, FLOOR_HEIGHT, origin.z)
	pulse.ground.material_override.set_shader_parameter("focus", 0.54)
	pulse.ground.show()
	if heat > 0.25 or surface == &"metal":
		pulse.light = _borrow_light(_impact_lights, lerpf(1.75, 3.15, heat))
		if pulse.light != null:
			pulse.light.global_position = origin + normal * 0.10
	_draw_impact(pulse)


func advance(delta: float) -> void:
	_pressure *= exp(-delta * 0.95)
	for pulse in _impacts:
		if pulse.remaining <= 0.0:
			continue
		pulse.remaining = maxf(0.0, pulse.remaining - delta)
		if pulse.remaining > 0.0:
			_draw_impact(pulse)
		else:
			pulse.flash.hide()
			pulse.ground.hide()
			if pulse.light != null:
				pulse.light.hide()
			pulse.light = null


func _place_flight(flight: Flight, at: Vector3, direction: Vector3) -> void:
	var view := _camera_basis()
	var tangent := direction.slide(view.z)
	if tangent.length_squared() < 0.0001:
		tangent = view.x
	tangent = tangent.normalized()
	var radius := lerpf(0.62, 1.67, flight.heat) * flight.weight
	flight.head.global_transform = Transform3D(
		Basis(tangent * radius, view.z.cross(tangent) * (radius * 0.77), view.z), at)
	var clearance := maxf(0.0, at.y - FLOOR_HEIGHT)
	var reach := lerpf(0.59, 1.75, flight.heat) * (1.0 + minf(clearance, 2.0) * 0.18)
	var flat := direction.slide(Vector3.UP).normalized()
	if flat.is_zero_approx():
		flat = Vector3.FORWARD
	var floor_basis := Basis(flat * (reach * 1.28), Vector3.UP, flat.cross(Vector3.UP) * reach)
	var floor_center := Vector3(at.x, FLOOR_HEIGHT, at.z) - flat * 0.10
	flight.ground.global_transform = Transform3D(floor_basis, floor_center)
	var base := lerpf(0.035, 0.57, flight.heat) * flight.weight
	flight.ground.material_override.set_shader_parameter("power", base * _floor_gain() / (1.0 + clearance * 0.78))
	if flight.light != null:
		flight.light.global_position = at
		flight.light.light_energy = lerpf(0.55, 1.55, flight.heat)


func _draw_impact(pulse: Impact) -> void:
	var life := pulse.remaining / pulse.duration
	var fade := pow(life, 1.55)
	var expansion := lerpf(1.32, 0.82, life)
	var radius := pulse.size * expansion
	var at := pulse.flash.global_position
	var view := _camera_basis().scaled_local(Vector3(radius, radius * 0.83, 1.0))
	pulse.flash.global_transform = Transform3D(view, at)
	pulse.flash.material_override.set_shader_parameter("power", pulse.strength * fade * 1.35)
	pulse.ground.scale = Vector3(radius * 1.75, 1.0, radius * 1.50)
	pulse.ground.material_override.set_shader_parameter(
		"power", pulse.strength * fade * pulse.grounded * 0.78 * _floor_gain())
	if pulse.light != null:
		pulse.light.light_energy = pulse.strength * fade * 2.35


func _heat() -> float:
	return smoothstep(0.50, 1.07, _pressure)


func _floor_gain() -> float:
	return 1.0 if reference_stage else 0.66


func _camera_basis() -> Basis:
	return camera.global_basis.orthonormalized() if is_instance_valid(camera) else Basis.IDENTITY


func _make_receiver(label: String, geometry: Mesh, shader: Shader, priority: int) -> MeshInstance3D:
	var receiver := MeshInstance3D.new()
	receiver.name = label
	receiver.mesh = geometry
	receiver.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = priority
	receiver.material_override = material
	receiver.hide()
	add_child(receiver)
	return receiver


func _make_light(label: String) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = label
	light.light_color = Color("#ff9b40")
	light.omni_attenuation = 1.8
	light.shadow_enabled = false
	light.hide()
	add_child(light)
	return light


func _borrow_light(pool: Array[OmniLight3D], reach: float) -> OmniLight3D:
	for light in pool:
		if not light.visible:
			light.omni_range = reach
			light.show()
			return light
	return null
