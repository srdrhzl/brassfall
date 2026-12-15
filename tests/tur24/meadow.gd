extends SceneTree
## Headless regression check for grass density and player interaction.
const Meadow = preload("res://game/grove_meadow.gd")


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	var counts: Array[int] = []
	for quality in [0, 1, 2]:
		var scene := Node3D.new()
		root.add_child(scene)
		Meadow.new().plant(scene, quality)
		var blades := 0
		for node in scene.find_children("*", "MultiMeshInstance3D", true, false):
			if node.material_override != null and node.material_override == Meadow.blade_material:
				blades += node.multimesh.instance_count
		counts.append(blades)
		scene.free()

	var density_ok := counts[0] == 0 and counts[1] > 0 and counts[2] > counts[1]
	Meadow.follow_walker(Vector3(5, 2, 8))
	var walker_ok := false
	if Meadow.blade_material != null:
		walker_ok = Meadow.blade_material.get_shader_parameter("walker") == Vector2(5, 8)
	print("MEADOW_DONE instances=", counts, " walker=", walker_ok)
	quit(0 if density_ok and walker_ok else 1)
