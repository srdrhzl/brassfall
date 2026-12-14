extends SceneTree
const Wood = preload("res://game/woodland21.gd")
const World = preload("res://game/endless_world.gd")
func _initialize():
	var reference := RandomNumberGenerator.new()
	var check := RandomNumberGenerator.new()
	for i in 200:
		reference.seed=i
		check.seed=i
		var batch = World.Batch.new()
		reference.randi()
		for k in 3: reference.randf()
		Wood.pine(batch,Vector3.ZERO,1.,check)
		if reference.state!=check.state: return quit(1)
		reference.randf()
		for k in reference.randi_range(2,4):
			reference.randf_range(.45,.9)
			reference.randf()
			reference.randf_range(.5,1.2)
			reference.randf_range(.8,1.6)
		Wood.charred(batch,Vector3.ZERO,1.,4.,Vector3.UP,check)
		if reference.state!=check.state: return quit(1)
	for k in [true,false]:
		var tree = Wood.shared(k)[0]
		print("Tris ",tree.get_faces().size()/3," aabb ",tree.get_aabb())
		if tree != Wood.shared(k)[0]: return quit(1)
	print("RNG_200_SEEDS_PASS")
	quit()
