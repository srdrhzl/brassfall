extends Node3D
## The entire field uses one instanced, depth-tested draw per map.
func setup(winter: bool, court := false) -> void:
	name="Spindrift" if winter else "Pollen"
	var rng:=RandomNumberGenerator.new()
	rng.seed=26107
	var material:=ShaderMaterial.new()
	material.shader=preload("res://game/air26.gdshader")
	material.set_shader_parameter("winter",winter)
	var quad:=QuadMesh.new()
	quad.material=material
	var mesh:=MultiMesh.new()
	mesh.transform_format=MultiMesh.TRANSFORM_3D
	mesh.use_custom_data=true
	mesh.mesh=quad
	mesh.instance_count=(550 if winter else 530) if court else (670 if winter else 1870)
	for i in mesh.instance_count:
		var p:=Vector3(rng.randf_range(-49.,49.),rng.randf_range(0.,1.),rng.randf_range(-3.,3.) if winter else rng.randf_range(-18.,16.))
		if court:
			p.x *= .5
			p.z = rng.randf_range(-2.,16. if winter else 10.)
		mesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,p))
		mesh.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	mesh.custom_aabb=AABB(Vector3(-56,-2,-25),Vector3(112,22,48))
	var stream:=MultiMeshInstance3D.new()
	stream.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stream.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	stream.multimesh=mesh
	add_child(stream)
