extends RefCounted

static func separate(enemy: Node3D, offset: Vector3, enemy_cells: Dictionary) -> Vector3:
	var direction := offset.normalized()
	var at := enemy.position
	var key := Vector2i(floori(at.x), floori(at.z))
	for dx in range(-1,2):
		for dz in range(-1,2):
			var cell := key + Vector2i(dx,dz)
			var bucket: Variant = enemy_cells.get(cell)
			if bucket == null:
				continue
			for neighbor: Node3D in bucket:
				if neighbor == enemy:
					continue
				var separation := at - neighbor.position
				var spacing := separation.length_squared()
				if spacing > 0.001 and spacing < 0.67:
					direction += separation.normalized() * (1.0 - sqrt(spacing) / 0.82)
	return direction.limit_length()


