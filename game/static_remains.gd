extends Node3D

# Static remains share a draw call per mesh and terrain tile. Crowded tiles
# retain their cover while replacing the oldest overlapping instances.
var tiles := {}
var movable_cells := {}

func stamp(key: String, mesh: Mesh, world: Transform3D, capacity: int, tile_size: float, movable := false) -> void:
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
		var poses: Array[Transform3D] = []
		if movable: poses.resize(capacity)
		tiles[id] = {"batch":batch,"next":0,"poses":poses}
		if movable:
			if not movable_cells.has(key): movable_cells[key]={}
			movable_cells[key][cell]=tiles[id]
			tiles[id].kind=key
			tiles[id].cell=cell
		elif mesh.has_meta("archived"):
			batch.lod_bias=0.12
	var tile: Dictionary = tiles[id]
	var batch: MultiMeshInstance3D = tile.batch
	var mm := batch.multimesh
	var pose := batch.global_transform.affine_inverse()*world
	if movable: tile.poses[tile.next] = pose
	mm.set_instance_transform(tile.next,pose)
	mm.visible_instance_count = mini(capacity,mm.visible_instance_count+1)
	tile.next = (int(tile.next)+1)%capacity

# Endless maps: free the tiles of remains far behind the player.
func forget_far(center: Vector3, radius: float) -> void:
	for id: String in tiles.keys():
		var tile: Dictionary = tiles[id]
		var anchor := Vector3.INF
		if tile.has("batch"):
			anchor = (tile.batch as Node3D).global_position
		else:
			for node: Variant in tile.slots:
				if is_instance_valid(node):
					anchor = (node as Node3D).global_position
					break
		if anchor.is_finite() and anchor.distance_squared_to(center) <= radius * radius:
			continue
		if tile.has("batch"):
			(tile.batch as Node).queue_free()
		else:
			for node: Variant in tile.slots:
				if is_instance_valid(node):
					(node as Node).queue_free()
		if tile.has("kind"):movable_cells[tile.kind].erase(tile.cell)
		tiles.erase(id)

func scuff(key: String, at: Vector3, heading: Vector3, tile_size: float) -> void:
	if not movable_cells.has(key):return
	var by_cell:Dictionary=movable_cells[key]
	var center := Vector2i(floori(at.x/tile_size),floori(at.z/tile_size))
	for dx in range(-1,2):
		for dz in range(-1,2):
			var cell:=center+Vector2i(dx,dz)
			if not by_cell.has(cell):continue
			var tile:Dictionary=by_cell[cell]
			var batch: MultiMeshInstance3D = tile.batch
			var local := batch.to_local(at)
			for i in batch.multimesh.visible_instance_count:
				var pose: Transform3D = tile.poses[i]
				if pose.origin.distance_squared_to(local)>0.11: continue
				pose.origin += heading*0.09
				pose.basis = pose.basis.rotated(Vector3.UP,0.38)
				tile.poses[i] = pose
				batch.multimesh.set_instance_transform(i,pose)

# Split halves keep their skinned nodes, which share one mesh per outfit, so retiring
# them needs no bake. A crowded tile frees its oldest node.
func keep_pose(key: String, node: Node3D) -> void:
	var world := node.global_transform
	var cell := Vector2i(floori(world.origin.x/4.0),floori(world.origin.z/4.0))
	var id := "pose/"+key+"@"+str(cell)
	if not tiles.has(id): tiles[id] = {"slots": [], "next": 0}
	var tile: Dictionary = tiles[id]
	if tile.slots.size() < 16:
		tile.slots.append(node)
	else:
		var old: Node = tile.slots[tile.next]
		if is_instance_valid(old): old.queue_free()
		tile.slots[tile.next] = node
	tile.next = (int(tile.next)+1)%16
	node.reparent(self)
	node.global_transform = world

# Articulated corpses each have their own baked geometry. Reuse the oldest
# display slot in a crowded tile, while keeping every retained pose intact.
func stamp_pose(key: String, mesh: Mesh, world: Transform3D) -> void:
	var cell := Vector2i(floori(world.origin.x/4.0),floori(world.origin.z/4.0))
	var id := "pose/"+key+"@"+str(cell)
	if not tiles.has(id): tiles[id] = {"slots": [], "next": 0}
	var tile: Dictionary = tiles[id]
	var part: MeshInstance3D
	if tile.slots.size() < 16:
		part = MeshInstance3D.new()
		add_child(part)
		tile.slots.append(part)
	else:
		part = tile.slots[tile.next]
	tile.next = (int(tile.next)+1)%16
	part.mesh = mesh
	part.global_transform = world
