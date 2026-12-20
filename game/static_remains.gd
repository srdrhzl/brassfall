extends Node3D

# Static remains share a draw call per mesh and terrain tile. Crowded tiles
# retain their cover while replacing the oldest overlapping instances.
var tiles := {}
var movable_cells := {}

# Never put a malformed transform into a persistent tile. Positions stay in
# world space, so only bound the scale (including the largest wave leaders).
static func _safe_pose(pose: Transform3D) -> bool:
	if not pose.is_finite():
		return false
	var axes := pose.basis
	return axes.x.length_squared() <= 16.0 and axes.y.length_squared() <= 16.0 and axes.z.length_squared() <= 16.0 and absf(axes.determinant()) > 0.000001

func stamp(key: String, mesh: Mesh, world: Transform3D, capacity: int, tile_size: float, movable := false) -> void:
	if not _safe_pose(world) or mesh == null or capacity <= 0 or not is_finite(tile_size) or tile_size <= 0.0:
		return
	var cell := Vector2i(floori(world.origin.x/tile_size),floori(world.origin.z/tile_size))
	var id := key+"@"+str(cell)
	if not tiles.has(id):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = capacity
		mm.visible_instance_count = 0
		var batch := MultiMeshInstance3D.new()
		# Reused slots represent independent objects, without a motion path
		# from the previous occupant to the new one.
		batch.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		batch.multimesh = mm
		if mesh.has_meta("ash"): batch.set_instance_shader_parameter(&"scorch38",1.0)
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
	if not _safe_pose(pose):
		return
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

func scuff(key: String, at: Vector3, heading: Vector3, tile_size: float, floor_clearance := Callable()) -> void:
	if not movable_cells.has(key) or not at.is_finite() or not heading.is_finite():return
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
				if floor_clearance.is_valid() and floor_clearance.call(batch.to_global(pose.origin)) < .12:
					continue
				pose.basis = pose.basis.rotated(Vector3.UP,0.38)
				tile.poses[i] = pose
				batch.multimesh.set_instance_transform(i,pose)

# Split halves keep their skinned nodes, which share one mesh per outfit, so retiring
# them needs no bake. A crowded tile frees its oldest node.
func keep_pose(key: String, node: Node3D) -> void:
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	var world := node.global_transform
	if not _safe_pose(world):
		node.hide()
		node.queue_free()
		return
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
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.reparent(self)
	node.global_transform = world
	node.reset_physics_interpolation()

# Articulated corpses each have their own baked geometry. Reuse the oldest
# display slot in a crowded tile, while keeping every retained pose intact.
func stamp_pose(key: String, mesh: Mesh, world: Transform3D) -> void:
	if mesh == null or not _safe_pose(world):
		return
	var cell := Vector2i(floori(world.origin.x/4.0),floori(world.origin.z/4.0))
	var id := "pose/"+key+"@"+str(cell)
	if not tiles.has(id): tiles[id] = {"slots": [], "next": 0}
	var tile: Dictionary = tiles[id]
	var part: MeshInstance3D
	if tile.slots.size() < 16:
		part = MeshInstance3D.new()
		part.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(part)
		tile.slots.append(part)
	else:
		part = tile.slots[tile.next]
	tile.next = (int(tile.next)+1)%16
	part.mesh = mesh
	part.global_transform = world
	part.reset_physics_interpolation()
