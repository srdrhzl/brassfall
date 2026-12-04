extends Node3D

const MAX_DROPLETS := 120
const MAX_STAINS := 26
const MAX_WOUNDS := 30

class Tracer extends Node3D:
	var glow: MeshInstance3D
	var core: MeshInstance3D
	var tip: MeshInstance3D
	var width: float

	func draw_segment(tail: Vector3, head: Vector3) -> void:
		var length := tail.distance_to(head)
		global_position = head
		glow.visible = length > 0.01
		core.visible = glow.visible
		if length <= 0.01:
			return
		var direction := (tail - head) / length
		var up := Vector3.FORWARD if absf(direction.y) > 0.985 else Vector3.UP
		look_at(tail, up)
		glow.position.z = -length * 0.5
		glow.scale = Vector3(width * 2.2, width * 2.2, length)
		core.position.z = -length * 0.5
		core.scale = Vector3(width, width, length)


class Droplet:
	var mesh: MeshInstance3D
	var velocity: Vector3
	var time: float
	var leaves_stain: bool


class Wound:
	var host: Node3D
	var mesh: MeshInstance3D
	var local_point: Vector3
	var time := 0.51


var random := RandomNumberGenerator.new()
var box := BoxMesh.new()
var bead := SphereMesh.new()
var stain_mesh := CylinderMesh.new()
var trail_glow: StandardMaterial3D
var trail_core: StandardMaterial3D
var blood: Array[StandardMaterial3D] = []
var dried_blood: StandardMaterial3D
var camera: Camera3D
var droplets: Array[Droplet] = []
var stains: Array[MeshInstance3D] = []
var wounds: Array[Wound] = []


func _ready() -> void:
	random.randomize()
	bead.radial_segments = 8
	bead.rings = 4
	stain_mesh.radial_segments = 10
	stain_mesh.height = 0.01
	trail_glow = _color(Color(1.0, 0.46, 0.17, 0.16))
	trail_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	trail_core = _color(Color("#fff0bd"))
	blood.assign([_color(Color("#891822")), _color(Color("#ae2330")), _color(Color("#d4353d"))])
	dried_blood = _color(Color("#671e20"))


func add_tracer(at: Vector3, rifle: bool) -> Tracer:
	var tracer := Tracer.new()
	add_child(tracer)
	tracer.width = 0.041 if rifle else 0.023
	tracer.glow = _mesh(tracer, box, trail_glow)
	tracer.core = _mesh(tracer, box, trail_core)
	tracer.tip = _mesh(tracer, bead, trail_core)
	tracer.tip.scale = Vector3.ONE * (0.086 if rifle else 0.055)
	tracer.draw_segment(at, at)
	return tracer


func blood_spray(point: Vector3, direction: Vector3, count: int) -> void:
	var spread_axis := direction.slide(Vector3.UP).normalized()
	if spread_axis.is_zero_approx():
		spread_axis = Vector3.FORWARD
	for index in count:
		if droplets.size() >= MAX_DROPLETS:
			break
		var drop := Droplet.new()
		drop.mesh = _mesh(self, bead, blood[index % blood.size()])
		drop.mesh.global_position = point
		var size := random.randf_range(0.069, 0.142)
		drop.mesh.scale = Vector3(size, size * 0.80, size * 1.50)
		var outward := spread_axis.rotated(Vector3.UP, random.randf_range(-1.32, 1.32))
		if index % 3 == 0:
			outward *= -0.46
		drop.velocity = outward * random.randf_range(1.45, 4.5)
		drop.velocity.y = random.randf_range(-0.9, 2.2)
		drop.mesh.look_at(point + drop.velocity)
		drop.time = random.randf_range(0.37, 0.52)
		drop.leaves_stain = index == 0
		droplets.append(drop)


func mark_entry(host: Node3D, point: Vector3) -> void:
	if wounds.size() >= MAX_WOUNDS:
		wounds.pop_front().mesh.queue_free()
	var wound := Wound.new()
	wound.host = host
	wound.local_point = host.to_local(point)
	wound.mesh = _mesh(self, bead, dried_blood)
	_place_wound(wound)
	wounds.append(wound)


func advance(delta: float) -> void:
	for i in range(wounds.size() - 1, -1, -1):
		var wound := wounds[i]
		wound.time -= delta
		if wound.time <= 0.0 or not is_instance_valid(wound.host):
			wound.mesh.queue_free()
			wounds.remove_at(i)
		else:
			_place_wound(wound)
	for i in range(droplets.size() - 1, -1, -1):
		var drop := droplets[i]
		drop.time -= delta
		drop.mesh.global_position += drop.velocity * delta
		drop.velocity += Vector3.DOWN * 15.0 * delta
		if drop.mesh.global_position.y <= 0.035 and drop.leaves_stain:
			_add_stain(drop.mesh.global_position)
		if drop.time <= 0.0 or drop.mesh.global_position.y <= 0.035:
			drop.mesh.queue_free()
			droplets.remove_at(i)
		elif drop.time < 0.13:
			drop.mesh.scale *= maxf(0.0, 1.0 - delta * 7.0)


func _place_wound(wound: Wound) -> void:
	var view := camera.global_basis.orthonormalized()
	var entry := wound.host.to_global(wound.local_point)
	# Bias depth toward the camera while preserving the projected entry point.
	wound.mesh.global_transform = Transform3D(view, entry + view.z * 0.67)
	wound.mesh.scale = Vector3(0.20, 0.13, 0.024) * minf(1.0, wound.time * 9.0)


func _add_stain(at: Vector3) -> void:
	if stains.size() >= MAX_STAINS:
		stains.pop_front().queue_free()
	var stain := _mesh(self, stain_mesh, dried_blood)
	stain.global_position = Vector3(at.x, 0.013, at.z)
	stain.scale = Vector3(random.randf_range(0.12, 0.29), 1.0, random.randf_range(0.09, 0.20))
	stain.rotation.y = random.randf_range(0.0, TAU)
	stains.append(stain)


func _mesh(parent: Node3D, geometry: Mesh, material: StandardMaterial3D) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = geometry
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func _color(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material
