extends RefCounted

static func separate(enemy: Node3D, offset: Vector3, enemy_cells: Dictionary) -> Vector3:
	var direction := offset.normalized()
	var side := Vector3(-direction.z, 0., direction.x)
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
				if spacing < .000001:
					# Stable, opposite sides even if two actors spawn in the exact same spot.
					direction.x += .62 if enemy.get_instance_id() < neighbor.get_instance_id() else -.62
				elif spacing < 1.29:
					var gap := sqrt(spacing)
					var away := separation / gap
					var weight := maxf(0., 1.0 - gap / .82)
					direction += away * weight
					# Ease around a slower body ahead, keeping the approach free at the sides.
					var lateral := side.dot(away)
					var ahead := maxf(0.,-direction.dot(away))
					if ahead > .18 and absf(lateral) > .02:
						var clearance := 1.-smoothstep(.45,1.13,gap)
						direction += side * clampf(lateral*3.8,-1.,1.) * (.43*clearance*ahead)
	return direction.limit_length()


