extends RefCounted
## Every destructible owns only its own slices of the chunk's existing MultiMeshes.
## Draws, colliders and animation state expire with their chunk. Only small position
## keys survive streaming. No additional RNG calls on the world-generation stream.

const Ground := preload("res://game/ground_plane.gd")
const Surfaces := preload("res://game/projectile_surfaces.gd")
const HISTORY := 384
const MAX_SHARDS := 96
const MAX_STEPS := 144
const MAX_FEET := 96
const MAX_ANIM := 12
const GROUPS := [&"box", &"cyl", &"glow", &"glowbox"]

class Site:
	var kind: StringName
	var at: Vector3
	var basis: Basis
	var chunk_key: Vector2i
	var first: int
	var heads := {}
	var parts: Array[Dictionary] = []
	var obstacles: Array = []
	var shapes: Array[CollisionShape3D] = []
	var bulb := Vector3.INF
	var broken := false
	var time := 0.0

var enabled := false
var history := {}
var moving: Array[Site] = []
var feet := {}
var marks: MultiMesh
var chips: MultiMesh
var shards: Array[Dictionary] = []
var next_mark := 0
var elapsed := 0.0
var rng := RandomNumberGenerator.new()


func setup(run, on := true) -> void:
	enabled = on and run.mode == "survival"
	if not enabled:
		return
	if run.world != null:
		run.world.breakage = self
		rng.seed = hash([run.world.seed_value, 812])
	else:
		rng.seed = 812
	marks = _batch(run, "Blood tracks", _sole(), MAX_STEPS, true)
	chips = _batch(run, "Fragments", BoxMesh.new(), MAX_SHARDS, false)


func _batch(run: Node, label: String, mesh: Mesh, count: int, translucent: bool) -> MultiMesh:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.48
	if translucent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var view := MultiMeshInstance3D.new()
	view.material_override = mat
	view.name = label
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.multimesh = mm
	run.add_child(view)
	return mm


func _sole() -> Mesh:
	# A heel and four worn ribs. Facing -Z, one mesh per footprint.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for rib in 5:
		var z := -0.135 + rib * 0.05 if rib < 4 else 0.105
		var w := 0.056 if rib == 0 or rib == 4 else 0.073
		var d := 0.042 if rib == 4 else 0.019
		for corner: Vector2 in [Vector2(-w, -d), Vector2(w, -d), Vector2(-w, d), Vector2(-w, d), Vector2(w, -d), Vector2(w, d)]:
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(corner.x, 0.0, z + corner.y))
	return st.commit()


func step(run, at: Vector3, is_player: bool, surface: StringName, actor_id := 0) -> void:
	if not enabled:
		return
	var id: int = -1 if is_player else actor_id
	var wet := surface == &"blood" or surface == &"body"
	if not wet and not feet.has(id):
		return
	if not is_player and at.distance_squared_to(run.player.global_position) > 625.0:
		feet.erase(id)
		return
	if wet:
		if not feet.has(id) and feet.size() >= MAX_FEET:
			feet.erase(feet.keys().front())
		feet[id] = {"last": at, "time": elapsed, "left": 5}
		return
	var foot: Dictionary = feet[id]
	var dir: Vector3 = at - foot.last
	dir.y = 0.0
	if elapsed - foot.time > 6.0 or dir.length_squared() > 12.25 or surface == &"water":
		feet.erase(id)
		return
	if dir.length_squared() < 0.02:
		return
	foot.last = at
	at.y = Ground.STAIN + 0.006
	var pose := Basis(Vector3.UP, atan2(-dir.x, -dir.z))
	marks.set_instance_transform(next_mark, Transform3D(pose, at))
	marks.set_instance_color(next_mark, Color(0.46, 0.035, 0.018, 0.14 + foot.left * 0.15))
	next_mark = (next_mark + 1) % MAX_STEPS
	marks.visible_instance_count = mini(marks.visible_instance_count + 1, MAX_STEPS)
	foot.left -= 1
	if foot.left == 0:
		feet.erase(id)


func start(chunk, batch, kind: StringName, at: Vector3, yaw: float) -> Site:
	var site := Site.new()
	site.kind = kind
	site.at = at
	site.basis = Basis(Vector3.UP, yaw)
	site.chunk_key = chunk.key
	site.first = chunk.obstacles.size()
	for name: StringName in GROUPS:
		site.heads[name] = batch.parts[name][0].size() if batch.parts.has(name) else 0
	return site


func register(world, chunk, batch, site: Site) -> void:
	site.obstacles = chunk.obstacles.slice(site.first)
	for name: StringName in GROUPS:
		if not batch.parts.has(name):
			continue
		var poses: Array = batch.parts[name][0]
		for i in range(site.heads[name], poses.size()):
			# Keep the original transforms only for animated components. Never
			# read back the rendering server's buffers during physics updates.
			var slot: int = i - site.heads[name]
			if site.kind == &"container" and slot != 0 and (slot < 11 or slot > 14):
				continue
			site.parts.append({"name": name, "slot": slot, "idx": i, "pose": poses[i], "draws": batch.draws})
	site.heads.clear()
	if site.kind == &"lamp":
		site.bulb = chunk.lamps[chunk.lamps.size() - 1]
	if site.kind == &"fence":
		for wall in site.obstacles:
			var center := Vector3(wall.center.x, 0.59, wall.center.y)
			world._box_collider(chunk, Surfaces.EARTH, center, Vector3(wall.half.x * 2.0, 1.18, 0.12), site.basis.get_euler().y)
			site.shapes.append(chunk.bodies[Surfaces.EARTH].get_child(-1))
	elif site.kind in [&"lamp", &"pole"]:
		world._post_collider(chunk, Surfaces.METAL, site.at, 0.13, 5.2 if site.kind == &"lamp" else 7.0)
		site.shapes.append(chunk.bodies[Surfaces.METAL].get_child(-1))
	chunk.sites.append(site)


func restore(world, chunk) -> void:
	if history.is_empty():
		return
	for site: Site in chunk.sites:
		if history.has(site.at):
			_release(world, chunk, site)
			_pose(site, 1.0)


func _release(world, chunk, site: Site) -> void:
	site.broken = true
	if site.kind in [&"car", &"container"]:
		# Parked wreck and cargo remain solid.
		return
	for shape in site.shapes:
		shape.set_deferred("disabled", true)
	for wall in site.obstacles:
		chunk.obstacles.erase(wall)
		for cell in chunk.cells:
			world.cells[cell].erase(wall)
	if site.kind == &"lamp":
		var idx: int = chunk.lamps.find(site.bulb)
		if idx >= 0:
			chunk.lamps.remove_at(idx)
		world.lamp_clock = 0.0


func on_impact(run, point: Vector3) -> void:
	if enabled and run.world != null and point.y >= 0.035:
		_hit(run, point, 0.0)


func blast(run, center: Vector3, radius: float) -> void:
	if enabled and run.world != null and radius > 0.0:
		_hit(run, center, minf(24.0, radius))


func _hit(run, point: Vector3, radius: float) -> void:
	var world = run.world
	var p := Vector2(point.x, point.z)
	var margin := radius + 8.0
	var span: float = world.CHUNK
	# Check only the touched chunk and its immediate neighbours. No per-frame
	# landmark scan, no physics bodies spawned for individual flying shards.
	for x in range(floori((p.x - margin) / span), floori((p.x + margin) / span) + 1):
		for z in range(floori((p.y - margin) / span), floori((p.y + margin) / span) + 1):
			var chunk = world.chunks.get(Vector2i(x, z))
			if chunk == null:
				continue
			for site: Site in chunk.sites:
				if site.broken or not _overlap(site, p, radius):
					continue
				_release(world, chunk, site)
				if history.size() >= HISTORY:
					history.erase(history.keys().front())
				history[site.at] = true
				if site.kind == &"car":
					_pose(site, 1.0)
					_burn(run, site)
				else:
					if moving.size() >= MAX_ANIM:
						_pose(moving.pop_front(), 1.0)
					moving.append(site)
					_pose(site, 0.0)
				_scatter(site, point if radius <= 0.0 else site.at + Vector3.UP * 1.2)
				if site.kind in [&"lamp", &"pole"] and run.has_method("_add_sparks"):
					run._add_sparks(site.at + Vector3.UP * 1.25, Vector3.UP, 9)
				if radius <= 0.0:
					return


func _overlap(site: Site, p: Vector2, radius: float) -> bool:
	for block in site.obstacles:
		var v: Vector2 = p - block.center
		if block.round:
			if v.length_squared() <= pow(block.reach + radius, 2):
				return true
		else:
			var dx := maxf(0.0, absf(v.dot(block.axis)) - block.half.x)
			var dz := maxf(0.0, absf(v.dot(block.side)) - block.half.y)
			if dx * dx + dz * dz <= (radius + 0.045) * (radius + 0.045):
				return true
	return false


func _burn(run, site: Site) -> void:
	var fx = run.get("fire_fx")
	if fx == null or not fx.ready_to_draw():
		return
	var hood := site.at + site.basis * Vector3(1.37, 1.0, 0)
	for i in 3:
		var base := hood + site.basis.z * ((i - 1) * 0.48)
		fx._flame_at(base, 1.65, 4.5 + i * 0.6, i * 0.11)
		for j in 3:
			var puff = fx._smoke_puff(base, Color(0.065, 0.061, 0.059), 1.6, 0.82, 3.2)
			puff.delay = (j * 3 + i) * 0.59

func _pose(site: Site, t: float) -> void:
	for part in site.parts:
		var mm: MultiMesh = part.draws[part.name]
		var slot: int = part.slot
		var idx: int = part.idx
		var pose: Transform3D = part.pose
		match site.kind:
			&"car":
				if part.name == &"box" and slot == 1 or part.name == &"glowbox":
					pose.basis = Basis.IDENTITY.scaled(Vector3.ONE * 0.001)
				else:
					mm.set_instance_color(idx, Color("#302926"))
			&"container":
				if slot == 0:
					# The rear face of the cargo is visible between splayed doors.
					mm.set_instance_color(idx, Color("#342a24"))
					continue
				var side := -1.0 if slot <= 12 else 1.0
				var hinge := site.at + site.basis * Vector3(3.07, 1.3, side * 1.19)
				var turn := Basis(Vector3.UP, -side * 1.91 * (1.0 - pow(1.0 - t, 3.0)))
				pose = Transform3D(turn * pose.basis, hinge + turn * (pose.origin - hinge))
			&"lamp", &"pole", &"fence":
				if part.name == &"glow":
					mm.set_instance_color(idx, Color.BLACK)
				var axis := -site.basis.z if site.kind == &"lamp" else site.basis.x
				var progress := t * t
				if site.kind == &"fence":
					progress = minf(1.0, progress * (1.0 + 0.12 * slot))
					if slot % 2 == 1:
						axis = -axis
				var tilt := Basis(axis, progress * PI * 0.5)
				var hinge := site.at + Vector3.UP * (progress * 0.10)
				pose = Transform3D(tilt * pose.basis, hinge + tilt * (pose.origin - site.at))
		mm.set_instance_transform(idx, pose)


func _scatter(site: Site, at: Vector3) -> void:
	var glass := site.kind == &"car"
	var wood := site.kind == &"fence" or site.kind == &"pole"
	var color := Color("#b1dfeb") if glass else (Color("#a67850") if wood else Color("#f8b349"))
	for i in (17 if glass else 10):
		if shards.size() >= MAX_SHARDS:
			shards.pop_front()
		var speed := rng.randf_range(1.1, 4.5)
		var direction := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
		var launch := direction * speed + Vector3.UP * rng.randf_range(1.5, 4.1)
		var size := Vector3(0.045, 0.028, 0.11 if glass else (0.29 if wood else 0.16))
		shards.append({"at": at, "v": launch, "color": color.lightened(rng.randf() * 0.3),
			"size": size * rng.randf_range(0.6, 1.3), "spin": rng.randf_range(6.0, 12.0),
			"angle": rng.randf() * TAU, "age": 0.0, "end": rng.randf_range(2.5, 4.0)})


func advance(run, delta: float) -> void:
	if not enabled:
		return
	elapsed += delta
	for i in range(moving.size() - 1, -1, -1):
		var site := moving[i]
		var chunk = run.world.chunks.get(site.chunk_key)
		if chunk == null or not chunk.sites.has(site):
			moving.remove_at(i)
			continue
		site.time += delta
		var t := minf(1.0, site.time / (0.45 if site.kind in [&"container", &"fence"] else 0.78))
		_pose(site, t)
		if t >= 1.0:
			moving.remove_at(i)
			if site.kind in [&"lamp", &"pole"] and run.has_method("_add_sparks"):
				var tip := site.at + (site.basis.x * 5.1 if site.kind == &"lamp" else site.basis.z * 6.5)
				run._add_sparks(tip + Vector3.UP * 0.16, Vector3.UP, 8)
	if shards.is_empty():
		return
	for i in range(shards.size() - 1, -1, -1):
		var shard: Dictionary = shards[i]
		shard.age += delta
		if shard.age >= shard.end:
			shards.remove_at(i)
			continue
		if shard.spin > 0.0:
			shard.v.y -= delta * 12.0
			shard.at += shard.v * delta
			if shard.at.y <= 0.035:
				shard.at.y = 0.035
				shard.v *= Vector3(0.57, -0.28, 0.57)
				if shard.v.y < 0.83:
					shard.spin = 0.0
	for i in shards.size():
		var shard: Dictionary = shards[i]
		var scale: Vector3 = shard.size * clampf((shard.end - shard.age) * 2.0, 0.01, 1.0)
		var basis := Basis.from_euler(Vector3(shard.spin * shard.age, shard.angle, 0.0))
		chips.set_instance_transform(i, Transform3D(basis.scaled_local(scale), shard.at))
		chips.set_instance_color(i, shard.color)
	chips.visible_instance_count = shards.size()
