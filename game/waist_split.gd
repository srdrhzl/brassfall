extends Node3D

signal piece_landed(at: Vector3, velocity: Vector3)
signal body_settled(at: Vector3, direction: Vector3)
const WAIST := 0.99
const FLOOR_Y := preload("res://game/ground_plane.gd").CASING
const ARCHIVE_AFTER := 4.5
const MAX_ACTIVE_TIME := 7.5
const BindPose := preload("res://game/reference_skin.gd")
# Bind order follows the wardrobe skin. The waist has two separate roots.
const PARENTS := [-1,-1,1,2,3,4,18,6,7,19,9,10,0,12,13,0,15,16,3,3]
const RADII := [0.16,0.13,0.14,0.15,0.055,0.105,0.066,0.053,0.055,0.066,0.053,0.055,0.091,0.069,0.061,0.091,0.069,0.061,0.055,0.055]
var links: Array[RigidBody3D] = []
var original: Array[Transform3D] = []
# Parents must be solved before their children; collarbone bind IDs come last in the skin.
const CHAIN_ORDER := [0,1,2,3,4,5,18,6,7,8,19,9,10,11,12,13,14,15,16,17]
var child_anchor := PackedVector3Array()
var parent_anchor := PackedVector3Array()
var last_stable: Array[Transform3D] = []
var _pivot_offsets: Array[Transform3D] = []
var _safe_world: Array[Transform3D] = []
var _connected: Array[Transform3D] = []
var _to_bind: Array[Transform3D] = []
var _next_pose: Array[Transform3D] = []
var _age := 0.0
var skeletons: Array[Skeleton3D] = []
var touched := [false,false]
var halves: Array[Node3D] = []
var landed_count := 0
var archive_requested := false
var quiet_time := 0.0
var keys: Array[String] = []
var settled := false
var axis := Vector3.FORWARD
# Rest-mesh data per outfit. It never depends on the pose, so a split neither loops over
# every vertex nor reads mesh data back from the renderer.
static var _prepared := {}

static func prepare(mesh: ArrayMesh) -> Dictionary:
	if _prepared.has(mesh): return _prepared[mesh]
	var arrays := mesh.surface_get_arrays(0)
	var source_arrays := arrays.duplicate()
	var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var coords := PackedVector2Array()
	coords.resize(rest.size())
	for i in rest.size():
		var arm := 0.0
		for j in 4:
			var w := weights[4*i+j]
			if w<=0.0: continue
			var bind := bones[4*i+j]
			if bind>=6 and bind<=11: arm+=w
		var edge := _edge(rest[i])
		if arm>0.5: edge=maxf(edge,0.08)
		coords[i] = Vector2(edge,0.0)
	# Each torn triangle contributes one segment between its two crossed edges: a,b,c,d and two lerp factors.
	var crossings := PackedInt32Array()
	var factors := PackedFloat32Array()
	for t in range(0,ids.size(),3):
		var first := coords[ids[t]].x>=0.0
		if (coords[ids[t+1]].x>=0.0)==first and (coords[ids[t+2]].x>=0.0)==first: continue
		var ends := PackedInt32Array()
		var lerps := PackedFloat32Array()
		for j in 3:
			var a := ids[t+j]
			var b := ids[t+(j+1)%3]
			if (coords[a].x>=0.0)!=(coords[b].x>=0.0):
				ends.append_array([a,b])
				lerps.append(coords[a].x/(coords[a].x-coords[b].x))
		if lerps.size()!=2: continue
		crossings.append_array(ends)
		factors.append_array(lerps)
	# Neighbouring torn triangles cross the same edge: pose each crossed edge and each of its
	# vertices once per split, not once per triangle.
	var edge_of := {}
	var slot_of := {}
	var cut_vertices := PackedInt32Array()
	var edge_ends := PackedInt32Array()
	var edge_factors := PackedFloat32Array()
	var segments := PackedInt32Array()
	for k in factors.size():
		var a := crossings[2*k]
		var b := crossings[2*k+1]
		var f := factors[k]
		if a > b:
			var swap := a
			a = b
			b = swap
			f = 1.0-f
		var key := a*rest.size()+b
		if not edge_of.has(key):
			edge_of[key] = edge_factors.size()
			for v in [a,b]:
				if not slot_of.has(v):
					slot_of[v] = cut_vertices.size()
					cut_vertices.append(v)
			edge_ends.append_array([slot_of[a],slot_of[b]])
			edge_factors.append(f)
		segments.append(edge_of[key])
	# Both halves share one skinned mesh in bind space; each split only supplies new binds.
	arrays[Mesh.ARRAY_TEX_UV2] = coords
	var live := ArrayMesh.new()
	live.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],mesh.get_meta("lods",{}))
	var data := {"rest": rest, "bones": bones, "weights": weights, "crossings": crossings, "factors": factors, "live": live, "arrays": source_arrays,
		"cut_vertices": cut_vertices, "edge_ends": edge_ends, "edge_factors": edge_factors, "cap": _cap_template(segments)}
	_prepared[mesh] = data
	return data

static func _posed(index: int, data: Dictionary, skin_matrices: Array[Transform3D]) -> Vector3:
	var rest: PackedVector3Array = data.rest
	var bones: PackedInt32Array = data.bones
	var weights: PackedFloat32Array = data.weights
	var pos := Vector3.ZERO
	for j in 4:
		var w := weights[4*index+j]
		if w<=0.0: continue
		pos += (skin_matrices[bones[4*index+j]]*rest[index])*w
	return pos

static func _half(index: int) -> int:
	return 0 if index == 0 or (index >= 12 and index <= 17) else 1

static func _valid_basis(axes: Basis) -> bool:
	# Includes nonuniform leapers and the larger wave leaders.
	return axes.is_finite() and absf(axes.determinant()) > 0.0001 \
		and axes.x.length_squared() < 16.0 and axes.y.length_squared() < 16.0 and axes.z.length_squared() < 16.0

static func spawn(parent: Node3D, actor: Node3D, wound: Vector3, direction: Vector3) -> Node3D:
	var body := new()
	parent.add_child(body)
	body.axis = direction.slide(Vector3.UP).normalized()
	if not body.axis.is_finite() or body.axis.is_zero_approx(): body.axis = Vector3.FORWARD
	var rig: Node3D = actor.get("zombie_rig")
	var outfit: MeshInstance3D = rig.get("outfit")
	var style: int = rig.get("body_type")
	var sk: Skeleton3D=rig.get("skeleton")
	var model_world := sk.global_transform
	if not model_world.is_finite() or not _valid_basis(model_world.basis):
		model_world = Transform3D(Basis.IDENTITY,actor.global_position if actor.global_position.is_finite() else Vector3.ZERO)
	var size := model_world.basis.get_scale().abs()
	var orientation := model_world.basis.orthonormalized()
	var skin_matrices: Array[Transform3D]=[]
	var invalid_pose := false
	for i in outfit.skin.get_bind_count():
		var skin_pose := sk.get_bone_global_pose(outfit.skin.get_bind_bone(i))*outfit.skin.get_bind_pose(i)
		# Lost limbs intentionally have near-zero scale. Never invert a skin bind.
		if not skin_pose.is_finite() or skin_pose.origin.length_squared() > 25.0 or skin_pose.basis.get_scale().length_squared() > 16.0:
			invalid_pose = true
		skin_matrices.append(skin_pose)
	if invalid_pose:
		skin_matrices.fill(Transform3D.IDENTITY)
	var center := skin_matrices[0]*(Vector3.UP*WAIST)
	# The current pose and the waist offset live in the binds of the shared rest mesh.
	var data := prepare(outfit.mesh)
	var cut := _cap_points(_cut_points(skin_matrices,center,data))
	var impact_center := model_world*center
	var initial_pivot := Transform3D(orientation.scaled_local(size),impact_center)
	var flank := Vector3.UP.cross(body.axis).normalized()
	var side := -1.0 if randf()<0.5 else 1.0
	var joint_positions := BindPose.joints(style)
	var inherited: Vector3 = actor.get("motion_velocity")
	if not inherited.is_finite(): inherited = Vector3.ZERO
	for i in PARENTS.size():
		var joint := model_world*(skin_matrices[i]*joint_positions[i])
		var end := model_world*(skin_matrices[i]*BindPose.tip(i,joint_positions))
		var bone_axis := joint.direction_to(end)
		if bone_axis.is_zero_approx(): bone_axis = Vector3.UP
		var rigid := RigidBody3D.new()
		rigid.mass = maxf(0.2, 100.0*RADII[i]*joint.distance_to(end))
		rigid.collision_layer = 0
		rigid.collision_mask = preload("res://game/casings.gd").FLOOR_LAYER
		rigid.contact_monitor = true
		rigid.max_contacts_reported = 2
		rigid.angular_damp = 1.1
		var capsule := CapsuleShape3D.new()
		capsule.radius = RADII[i]*size.x
		capsule.height = maxf(2.0*capsule.radius,joint.distance_to(end))
		var collider := CollisionShape3D.new()
		collider.shape = capsule
		rigid.add_child(collider)
		body.add_child(rigid)
		rigid.global_transform = Transform3D(Basis(Quaternion(Vector3.UP,bone_axis)),(joint+end)*0.5)
		body.links.append(rigid)
		body.original.append(rigid.global_transform)
		var half_index := _half(i)
		var carry := 0.20 if half_index == 0 else 1.45
		rigid.linear_velocity = inherited + body.axis*carry
		rigid.angular_velocity = flank * (-2.8 if half_index==0 else 4.3) + body.axis*side
		rigid.body_entered.connect(body._contact.bind(half_index,rigid),CONNECT_ONE_SHOT)

	# Install joints after creating the collarbones (binds 18 and 19).
	body.last_stable.assign(body.original)
	body._connected.resize(PARENTS.size())
	body._next_pose.resize(PARENTS.size())
	body.child_anchor.resize(PARENTS.size())
	body.parent_anchor.resize(PARENTS.size())
	for i in PARENTS.size():
		body._to_bind.append(body.original[i].affine_inverse()*initial_pivot)
		var parent_index: int = PARENTS[i]
		if parent_index < 0: continue
		var joint := ConeTwistJoint3D.new()
		body.add_child(joint)
		var direction_to_tip := body.links[i].global_basis.y
		joint.global_transform = Transform3D(Basis(Quaternion(Vector3.RIGHT,direction_to_tip)),model_world*(skin_matrices[i]*joint_positions[i]))
		body.child_anchor[i] = body.original[i].affine_inverse()*joint.global_position
		body.parent_anchor[i] = body.original[parent_index].affine_inverse()*joint.global_position
		joint.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, deg_to_rad(28.0 if i in [2,3,4,18,19] else 66.0))
		joint.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, deg_to_rad(18.0 if i in [7,10,13,16] else 32.0))
		joint.node_a = joint.get_path_to(body.links[parent_index])
		joint.node_b = joint.get_path_to(body.links[i])

	for index in 2:
		var upper := index==1
		body.keys.append("split_%d_%d_%d"%[style,index,int(rig.get("gait_time")*5.0)%8])
		var material := ShaderMaterial.new()
		material.shader=preload("res://game/split_outfit.gdshader")
		material.set_shader_parameter("cloth",outfit.mesh.surface_get_material(0).albedo_texture)
		material.set_shader_parameter("upper",upper)
		var pivot := Node3D.new()
		# Keep ownership under the rigid link, but never inherit an unsampled
		# physics transform. The root and all its bones are committed together.
		pivot.top_level = true
		body.links[index].add_child(pivot)
		pivot.global_transform = initial_pivot
		body._pivot_offsets.append(body._to_bind[index])
		body._safe_world.append(initial_pivot)
		body.halves.append(pivot)
		var skeleton := Skeleton3D.new()
		pivot.add_child(skeleton)
		body.skeletons.append(skeleton)
		var live_skin := Skin.new()
		for i in PARENTS.size():
			skeleton.add_bone(BindPose.NAMES[i])
			live_skin.add_bind(i,Transform3D(Basis.IDENTITY,-center)*skin_matrices[i])
		var piece := MeshInstance3D.new()
		pivot.add_child(piece)
		piece.mesh = data.live
		piece.lod_bias = outfit.lod_bias
		piece.set_surface_override_material(0,material)
		piece.skin = live_skin
		piece.skeleton = piece.get_path_to(skeleton)
		piece.custom_aabb = AABB(Vector3(-3,-3,-3),Vector3.ONE*6)
		pivot.add_child(_torn_surface(data,cut,upper))
		parent.get("projectile_fx").start_bleeding(pivot,upper)
	body._update_skins()
	body.reset_physics_interpolation()
	actor.hide()
	actor.queue_free()
	return body

# Match the interpolated vertex distances used by the outfit shader.
static func _edge(p: Vector3) -> float:
	return p.y-WAIST-(0.13*p.x+0.031*sin(15.0*p.z+9.0*p.x)+0.013*sin(24.0*p.x-13.0*p.z))

# Cut points in pivot space, one per crossed edge, shared by both halves.
static func _cut_points(skin_matrices: Array[Transform3D], center: Vector3, data: Dictionary) -> PackedVector3Array:
	var cut_vertices: PackedInt32Array = data.cut_vertices
	var ends: PackedInt32Array = data.edge_ends
	var factors: PackedFloat32Array = data.edge_factors
	var posed := PackedVector3Array()
	posed.resize(cut_vertices.size())
	for k in cut_vertices.size():
		posed[k] = _posed(cut_vertices[k],data,skin_matrices)
	var points := PackedVector3Array()
	points.resize(factors.size())
	for e in factors.size():
		points[e] = posed[ends[2*e]].lerp(posed[ends[2*e+1]],factors[e])-center
	return points

const CAP_ROW := 256
static var _cap_shader: Shader = preload("res://game/split_cap.gdshader")

# Store the cut-point ID and ring in UV, never in the position. The rest
# triangles have zero area even when the material is not yet available.
static func _cap_template(segments: PackedInt32Array) -> ArrayMesh:
	var outer := [0.0,0.19,0.57]
	var inner := [0.19,0.57,1.0]
	var count := segments.size()/2*18
	var vertices := PackedVector3Array()
	var lookup := PackedVector2Array()
	var normals := PackedVector3Array()
	vertices.resize(count)
	lookup.resize(count)
	normals.resize(count)
	normals.fill(Vector3.UP)
	var n := 0
	for s in segments.size()/2:
		var a := float(segments[2*s])
		var b := float(segments[2*s+1])
		for ring in 3:
			for v: Vector3 in [Vector3(a,outer[ring],ring),Vector3(b,outer[ring],ring),Vector3(b,inner[ring],ring),
					Vector3(a,outer[ring],ring),Vector3(b,inner[ring],ring),Vector3(a,inner[ring],ring)]:
				vertices[n] = Vector3(0.0,v.y,0.0)
				lookup[n] = Vector2(v.x,v.z)
				n += 1
	var mesh := ArrayMesh.new()
	if count > 0:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_TEX_UV] = lookup
		arrays[Mesh.ARRAY_NORMAL] = normals
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

static func _cap_points(points: PackedVector3Array) -> ImageTexture:
	var rows := maxi(1,ceili(points.size()/float(CAP_ROW)))
	var values := PackedFloat32Array()
	values.resize(CAP_ROW*rows*3)
	for e in points.size():
		if not points[e].is_finite() or points[e].length_squared() > 9.0: continue
		values[3*e] = points[e].x
		values[3*e+1] = points[e].y
		values[3*e+2] = points[e].z
	return ImageTexture.create_from_image(Image.create_from_data(CAP_ROW,rows,false,Image.FORMAT_RGBF,values.to_byte_array()))

static func _torn_surface(data: Dictionary, points: ImageTexture, upper: bool) -> MeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = _cap_shader
	material.set_shader_parameter("points",points)
	material.set_shader_parameter("upper",upper)
	var cap := MeshInstance3D.new()
	cap.mesh = data.cap
	cap.material_override = material
	cap.custom_aabb = AABB(Vector3(-1.5,-1.5,-1.5),Vector3.ONE*3)
	return cap

# Reject a diverging physics step before either the renderer or the archive samples it.
# Restore the whole half together, so a corrected wrist cannot pull its shoulder away.
func _validate_links(delta: float) -> void:
	var broken := [false,false]
	for i in links.size():
		var rigid := links[i]
		var xf := rigid.global_transform
		var half_index := _half(i)
		if not xf.is_finite() or not rigid.linear_velocity.is_finite() or not rigid.angular_velocity.is_finite() \
				or absf(xf.basis.determinant()-1.0) > 0.05 or not _valid_basis(xf.basis) \
				or xf.origin.distance_to(last_stable[i].origin) > 0.12+12.0*minf(delta,0.1) \
				or xf.origin.y < FLOOR_Y-1.0 or xf.origin.distance_squared_to(original[i].origin) > 900.0:
			broken[half_index] = true
			continue
		var parent_index: int = PARENTS[i]
		if parent_index >= 0:
			var gap := (xf*child_anchor[i]).distance_to(links[parent_index].global_transform*parent_anchor[i])
			if not is_finite(gap) or gap > 0.18: broken[half_index] = true
	for i in links.size():
		var rigid := links[i]
		var half_index := _half(i)
		if broken[half_index]:
			rigid.global_transform = last_stable[i]
			rigid.linear_velocity = Vector3.ZERO
			rigid.angular_velocity = Vector3.ZERO
			rigid.reset_physics_interpolation()
		else:
			last_stable[i] = rigid.global_transform

func _update_skins() -> void:
	# Keep the simulated rotations, but connect the visible bones at their
	# anatomical pivots. Solver separation must never become visible mesh stretch.
	for i: int in CHAIN_ORDER:
		var xf := last_stable[i]
		var parent_index: int = PARENTS[i]
		if parent_index >= 0:
			xf.origin = _connected[parent_index]*parent_anchor[i] - xf.basis*child_anchor[i]
		_connected[i] = xf
	for half_index in halves.size():
		var world := last_stable[half_index]*_pivot_offsets[half_index]
		if not world.is_finite() or not _valid_basis(world.basis): continue
		var inverse := world.affine_inverse()
		var valid := true
		for i in links.size():
			if _half(i) != half_index: continue
			var delta_pose := inverse*_connected[i]*_to_bind[i]
			if not delta_pose.is_finite() or delta_pose.origin.length_squared() > 16.0 or not _valid_basis(delta_pose.basis):
				valid = false
				break
			_next_pose[i] = delta_pose
		if not valid: continue
		_safe_world[half_index] = world
		halves[half_index].global_transform = world
		for i in links.size():
			if _half(i) == half_index:
				skeletons[half_index].set_bone_pose(i,_next_pose[i])

func _contact(_floor: Node, half_index: int, rigid: RigidBody3D) -> void:
	rigid.angular_damp = 2.5
	if touched[half_index] or not rigid.global_position.is_finite() or not rigid.linear_velocity.is_finite(): return
	touched[half_index] = true
	landed_count += 1
	var at := rigid.global_position
	at.y = preload("res://game/casings.gd").FLOOR_HEIGHT
	piece_landed.emit(at, rigid.linear_velocity)
	if landed_count == halves.size():
		settled = true
		body_settled.emit(at, axis)

func retire() -> void:
	if is_queued_for_deletion(): return
	archive_requested = true
	var forced := _age >= MAX_ACTIVE_TIME
	if not forced and (not settled or quiet_time < 0.18): return
	# Archive only the last committed pose. A timeout prevents a single noisy
	# joint or lost contact signal from keeping the entire rig alive forever.
	var remains: Node = get_parent().get("remains")
	for i in halves.size():
		var pivot := halves[i]
		var world := _safe_world[i]
		if not world.is_finite() or not _valid_basis(world.basis): continue
		if forced:
			# Translate the entire half by its lowest capsule, keeping the cap
			# and all the joints in the same pose if a contact was missed.
			var bottom := INF
			for j in links.size():
				if _half(j) != i: continue
				var collider := links[j].get_child(0) as CollisionShape3D
				var shape := collider.shape as CapsuleShape3D
				var extent := shape.radius + absf(last_stable[j].basis.y.y)*(shape.height*0.5-shape.radius)
				bottom = minf(bottom,last_stable[j].origin.y-extent)
			if is_finite(bottom): world.origin.y += FLOOR_Y-bottom
		pivot.global_transform = world
		var cap := pivot.get_child(2) as Node3D
		remains.keep_pose(keys[i]+"cap",cap)
		remains.keep_pose(keys[i]+"body",pivot)
		pivot.top_level = false
		for node: Node3D in [cap,pivot]:
			node.global_transform = world
			node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			node.reset_physics_interpolation()
			node.set_meta(&"archived",true)
	queue_free()

func _physics_process(delta: float) -> void:
	if is_queued_for_deletion(): return
	_age += delta
	_validate_links(delta)
	_update_skins()
	if _age >= MAX_ACTIVE_TIME:
		retire()
		return
	if _age >= ARCHIVE_AFTER: archive_requested = true
	if not settled: return
	for rigid in links:
		if not rigid.sleeping and (rigid.linear_velocity.length() > 0.20 or rigid.angular_velocity.length() > 2.5):
			quiet_time = 0.0
			return
	quiet_time += delta
	if archive_requested: retire()
