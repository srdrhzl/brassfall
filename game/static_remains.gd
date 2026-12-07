extends Node3D

# Static remains share a draw call per mesh and terrain tile. Crowded tiles
# retain their cover while replacing the oldest overlapping instances.
var tiles := {}

func stamp(key: String, mesh: Mesh, world: Transform3D, capacity: int, tile_size: float) -> void:
	var cell := Vector2i(floori(world.origin.x/tile_size),floori(world.origin.z/tile_size))
	var id := key+"@"+str(cell)
	if not tiles.has(id):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = capacity
		mm.visible_instance_count = 0
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = mm
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(batch)
		batch.position = Vector3(cell.x*tile_size,0,cell.y*tile_size)
		tiles[id] = {"batch":batch,"next":0}
	var tile: Dictionary = tiles[id]
	var batch: MultiMeshInstance3D = tile.batch
	var mm := batch.multimesh
	mm.set_instance_transform(tile.next,batch.global_transform.affine_inverse()*world)
	mm.visible_instance_count = mini(capacity,mm.visible_instance_count+1)
	tile.next = (int(tile.next)+1)%capacity

func scuff(key: String, at: Vector3, heading: Vector3, tile_size: float) -> void:
	var center := Vector2i(floori(at.x/tile_size),floori(at.z/tile_size))
	for dx in range(-1,2):
		for dz in range(-1,2):
			var tile: Dictionary = tiles.get(key+"@"+str(center+Vector2i(dx,dz)),{})
			if tile.is_empty(): continue
			var batch: MultiMeshInstance3D = tile.batch
			var local := batch.to_local(at)
			for i in batch.multimesh.visible_instance_count:
				var pose := batch.multimesh.get_instance_transform(i)
				if pose.origin.distance_squared_to(local)>0.11: continue
				pose.origin += heading*0.09
				pose.basis = pose.basis.rotated(Vector3.UP,0.38)
				batch.multimesh.set_instance_transform(i,pose)
