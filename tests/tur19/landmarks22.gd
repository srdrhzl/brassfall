extends SceneTree
## Headless checks for the two three-dimensional landmarks and their playable clearances.
const Grove := preload("res://game/grove.gd")
const Meadow := preload("res://game/grove_meadow.gd")
const Frost := preload("res://game/frost_wall.gd")
const Relic := preload("res://game/frost_relic.gd")
var failures := 0
var checks := 0


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL ", label)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	check(_grove(holder), "grove check completed")
	holder.free()
	holder = Node3D.new()
	root.add_child(holder)
	check(_frost(holder), "frost check completed")
	holder.free()
	print("LANDMARKS_DONE checks=%d fails=%d" % [checks, failures])
	quit(1 if failures else 0)


func _grove(holder: Node3D) -> bool:
	Grove.build(holder, 1)
	var arena := holder.get_node("LostGuardian")
	for path in ["Sentinel/SlumberingWarden", "SunkenAbbey", "Understory/AbbeyBank"]:
		var item := arena.get_node(path) as MeshInstance3D
		var z_max := -INF
		var valid := true
		var points: PackedVector3Array = item.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for v: Vector3 in points:
			var p := item.global_transform * v
			if not p.is_finite():
				valid = false
			if p.y > 0.0:
				z_max = maxf(z_max, p.z)
		check(valid and is_finite(z_max) and z_max < Grove.NORTH, path + " stays clear")
		print(path, " vertices=", points.size(), " nearest z=", z_max)
	check(Meadow.bank_height(-15.5,-10.9) > 1.5, "western slope")
	check(Meadow.bank_height(2.95,-7.72) > 1.0, "eastern slope")
	check(is_zero_approx(Meadow.bank_height(11,-5.6)), "abbey threshold clear")
	for x in range(-36,37,3):
		check(is_zero_approx(Meadow.bank_height(x,Grove.NORTH)), "north boundary flat")
	var camera := Camera3D.new()
	holder.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = Grove.SIZE
	camera.look_at_from_position(Grove.FOCUS + Grove.OFFSET, Grove.FOCUS)
	var rect := root.get_visible_rect()
	var hero := camera.unproject_position(Grove.START)
	check(rect.has_point(hero) and hero.y < .95*rect.size.y, "opening frame leaves foot clearance")
	check(rect.has_point(camera.unproject_position(Vector3(11,4,-5.6))), "entry framed")
	return true


func _frost(holder: Node3D) -> bool:
	Frost.build(holder)
	var arena := holder.get_node("FrostRampart")
	var giant := arena.get_node("AncientGuard") as Node3D
	var skull := giant.to_global(Relic.HEAD)
	var item := giant.get_node("BuriedSentry") as MeshInstance3D
	check(item.mesh.get_surface_count() == 1, "sentry batched")
	var front := INF
	for v: Vector3 in item.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var p := item.to_global(v)
		if p.y > -.3:
			front = minf(front,p.z)
	check(is_finite(front) and front > 2.25, "relic off walkway")
	check(skull.y > -3.0 and skull.z > 3.5, "skull above snow line")
	var tiles := arena.find_children("GlacierRavine","MeshInstance3D",true,false)
	check(tiles.size() == 3, "three contiguous ravine segments")
	var shared: Mesh = tiles[0].mesh
	for tile in tiles:
		check(tile.mesh == shared, "cached glacial surface")
	return true

