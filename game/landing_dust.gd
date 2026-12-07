extends Node3D

const POOL_SIZE := 8
const LIFE := 0.82
var patches: Array[MeshInstance3D] = []
var ages := PackedFloat32Array()
var cursor := 0

func _ready() -> void:
	var ring := PlaneMesh.new()
	ring.size = Vector2(3.2,3.2)
	var shader := preload("res://game/landing_dust.gdshader")
	var grit := SphereMesh.new()
	grit.radial_segments = 5
	grit.rings = 2
	grit.radius = 0.035
	grit.height = 0.045
	var clay := StandardMaterial3D.new()
	clay.albedo_color = Color("#92734d")
	grit.material = clay
	for i in POOL_SIZE:
		var patch := MeshInstance3D.new()
		patch.mesh = ring
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := ShaderMaterial.new()
		material.shader = shader
		patch.material_override = material
		add_child(patch)
		var chips := CPUParticles3D.new()
		chips.emitting = false
		chips.one_shot = true
		chips.amount = 14
		chips.explosiveness = 1.0
		chips.lifetime = 0.43
		chips.direction = Vector3.UP
		chips.spread = 73.0
		chips.initial_velocity_min = 1.9
		chips.initial_velocity_max = 3.9
		chips.gravity = Vector3.DOWN*11.0
		chips.mesh = grit
		chips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		patch.add_child(chips)
		patch.hide()
		patches.append(patch)
		ages.append(LIFE)
	set_process(false)

func impact(at: Vector3) -> void:
	var patch := patches[cursor]
	patch.global_position = at+Vector3.UP*0.018
	patch.rotation.y = randf()*TAU
	ages[cursor] = 0.0
	(patch.material_override as ShaderMaterial).set_shader_parameter("phase",0.0)
	patch.show()
	(patch.get_child(0) as CPUParticles3D).restart()
	cursor = (cursor+1)%POOL_SIZE
	set_process(true)

func _process(delta: float) -> void:
	var active := false
	for i in patches.size():
		if ages[i]>=LIFE: continue
		ages[i] += delta
		if ages[i]>=LIFE:
			patches[i].hide()
			continue
		active = true
		(patches[i].material_override as ShaderMaterial).set_shader_parameter("phase",ages[i]/LIFE)
	set_process(active)
