extends Node3D

signal piece_landed(at: Vector3, velocity: Vector3)
signal body_settled(at: Vector3, direction: Vector3)
const WAIST := 0.99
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
var skeletons: Array[Skeleton3D] = []
var touched := [false,false]
var halves: Array[Node3D] = []
var landed_count := 0
var archive_requested := false
var quiet_time := 0.0
var keys: Array[String] = []
var settled := false
var axis := Vector3.FORWARD

static func spawn(parent: Node3D, actor: Node3D, wound: Vector3, direction: Vector3) -> Node3D:
	var body := new()
	parent.add_child(body)
	body.axis = direction.slide(Vector3.UP).normalized()
	if body.axis.is_zero_approx(): body.axis = Vector3.FORWARD
	var rig: Node3D = actor.get("zombie_rig")
	var outfit: MeshInstance3D = rig.get("outfit")
	var style: int = rig.get("body_type")
	var size := outfit.global_basis.get_scale().abs()
	var orientation := outfit.global_basis.orthonormalized()
	var sk: Skeleton3D=rig.get("skeleton")
	var hip_pose := sk.get_bone_global_pose(outfit.skin.get_bind_bone(0))*outfit.skin.get_bind_pose(0)
	var center := hip_pose*Vector3.UP*WAIST
	var arrays := outfit.mesh.surface_get_arrays(0)
	var rest: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var coords := PackedVector2Array()
	
	var bones: PackedInt32Array=arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
	var posed := PackedVector3Array()
	var norms: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var skin_matrices: Array[Transform3D]=[]
	for i in outfit.skin.get_bind_count():
		skin_matrices.append(sk.get_bone_global_pose(outfit.skin.get_bind_bone(i))*outfit.skin.get_bind_pose(i))
	for i in rest.size():
		var pos := Vector3.ZERO
		var norm := Vector3.ZERO
		var arm := 0.0
		for j in 4:
			var w := weights[4*i+j]
			if w<=0.0: continue
			var bind := bones[4*i+j]
			var xf := skin_matrices[bind]
			pos+=(xf*rest[i])*w
			norm+=(xf.basis*norms[i])*w
			if bind in [6,7,8,9,10,11]: arm+=w
		posed.append(pos-center)
		norms[i]=norm.normalized()
		var edge := _edge(rest[i])
		if arm>0.5: edge=maxf(edge,0.08)
		coords.append(Vector2(edge,0.0))
	arrays[Mesh.ARRAY_VERTEX]=posed
	arrays[Mesh.ARRAY_NORMAL]=norms
	arrays[Mesh.ARRAY_TEX_UV2]=coords
	arrays[Mesh.ARRAY_BONES]=null
	arrays[Mesh.ARRAY_WEIGHTS]=null
	var cloth_mesh := ArrayMesh.new()
	cloth_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var impact_center := sk.to_global(center)
	var flank := Vector3.UP.cross(body.axis).normalized()
	var side := -1.0 if randf()<0.5 else 1.0
	var joint_positions := BindPose.joints(style)
	var inherited: Vector3 = actor.get("motion_velocity")
	for i in PARENTS.size():
		var joint := sk.to_global(skin_matrices[i]*joint_positions[i])
		var end := sk.to_global(skin_matrices[i]*BindPose.tip(i,joint_positions))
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
		var half_index := 0 if i == 0 or (i>=12 and i<=17) else 1
		var carry := 0.20 if half_index == 0 else 1.45
		rigid.linear_velocity = inherited + body.axis*carry
		rigid.angular_velocity = flank * (-2.8 if half_index==0 else 4.3) + body.axis*side
		rigid.body_entered.connect(body._contact.bind(half_index,rigid),CONNECT_ONE_SHOT)

	# Install joints after creating the collarbones (binds 18 and 19).
	body.last_stable.assign(body.original)
	body.child_anchor.resize(PARENTS.size())
	body.parent_anchor.resize(PARENTS.size())
	for i in PARENTS.size():
		var parent_index: int = PARENTS[i]
		if parent_index < 0: continue
		var joint := ConeTwistJoint3D.new()
		body.add_child(joint)
		var direction_to_tip := body.links[i].global_basis.y
		joint.global_transform = Transform3D(Basis(Quaternion(Vector3.RIGHT,direction_to_tip)),sk.to_global(skin_matrices[i]*joint_positions[i]))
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
		body.links[index].add_child(pivot)
		pivot.global_transform = Transform3D(orientation.scaled_local(size),impact_center)
		body.halves.append(pivot)
		var skeleton := Skeleton3D.new()
		pivot.add_child(skeleton)
		body.skeletons.append(skeleton)
		var live_skin := Skin.new()
		for i in PARENTS.size():
			skeleton.add_bone(BindPose.NAMES[i])
			live_skin.add_bind(i,Transform3D.IDENTITY)
		var live_arrays := arrays.duplicate()
		live_arrays[Mesh.ARRAY_BONES] = bones
		live_arrays[Mesh.ARRAY_WEIGHTS] = weights
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,live_arrays)
		mesh.surface_set_material(0,material)
		var piece := MeshInstance3D.new()
		pivot.add_child(piece)
		piece.mesh = mesh
		piece.skin = live_skin
		piece.skeleton = piece.get_path_to(skeleton)
		piece.custom_aabb = AABB(Vector3(-3,-3,-3),Vector3.ONE*6)
		var cap := MeshInstance3D.new()
		cap.mesh=_torn_surface(cloth_mesh,upper)
		pivot.add_child(cap)
		parent.get("projectile_fx").start_bleeding(pivot,upper)
	body._update_skins()
	body.get_tree().create_timer(4.5).timeout.connect(body.retire)
	actor.hide()
	actor.queue_free()
	return body

# Match the interpolated vertex distances used by the outfit shader.
static func _edge(p: Vector3) -> float:
	return p.y-WAIST-(0.13*p.x+0.031*sin(15.0*p.z+9.0*p.x)+0.013*sin(24.0*p.x-13.0*p.z))

static func _inset(p: Vector3, level: float, sign_y: float) -> Vector3:
	var fold := sin(p.x*54.0+p.z*33.0)*0.023
	return Vector3(p.x*(1.0-level),p.y+(0.048+fold)*sign_y*level,p.z*(1.0-level))

static func _torn_surface(source: ArrayMesh, upper: bool) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var distances := PackedFloat32Array()
	distances.resize(points.size())
	var coords: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV2]
	for i in points.size(): distances[i]=coords[i].x
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := StandardMaterial3D.new()
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo=true
	mat.roughness=0.65
	tool.set_material(mat)
	var sign_y := 1.0 if upper else -1.0
	for t in range(0,ids.size(),3):
		var first := distances[ids[t]]>=0.0
		if (distances[ids[t+1]]>=0.0)==first and (distances[ids[t+2]]>=0.0)==first: continue
		var ends := PackedVector3Array()
		for j in 3:
			var a := ids[t+j]
			var b := ids[t+(j+1)%3]
			if (distances[a]>=0.0)!=(distances[b]>=0.0):
				ends.append(points[a].lerp(points[b],distances[a]/(distances[a]-distances[b])))
		if ends.size()!=2: continue
		var a := ends[0]
		var b := ends[1]
		for ring in 3:
			var outer := [0.0,0.19,0.57]
			var inner := [0.19,0.57,1.0]
			var aa := _inset(a,outer[ring],sign_y)
			var bb := _inset(b,outer[ring],sign_y)
			var cc := _inset(b,inner[ring],sign_y)
			var dd := _inset(a,inner[ring],sign_y)
			for v: Vector3 in [aa,bb,cc,aa,cc,dd]:
				var variation := 0.5+0.5*sin(45.0*v.x+29.0*v.z+34.0*v.y)
				var shade := Color(0.085,0.021,0.023).lerp(Color(0.29,0.072,0.054),variation*(1.0-0.23*ring))
				tool.set_color(shade)
				tool.set_normal(Vector3(v.x*1.5,-sign_y,v.z*1.5).normalized())
				tool.add_vertex(v)
	return tool.commit()

# Reject a diverging physics step before either the renderer or the archive samples it.
# Restore the whole half together, so a corrected wrist cannot pull its shoulder away.
func _validate_links(delta: float) -> void:
	var broken := [false,false]
	for i in links.size():
		var rigid := links[i]
		var xf := rigid.global_transform
		var half_index := 0 if i == 0 or (i>=12 and i<=17) else 1
		if not xf.is_finite() or xf.origin.distance_to(last_stable[i].origin) > 0.12+12.0*delta:
			broken[half_index] = true
			continue
		var parent_index: int = PARENTS[i]
		if parent_index >= 0:
			var gap := (xf*child_anchor[i]).distance_to(links[parent_index].global_transform*parent_anchor[i])
			if gap > 0.18: broken[half_index] = true
	for i in links.size():
		var rigid := links[i]
		var half_index := 0 if i == 0 or (i>=12 and i<=17) else 1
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
	var connected: Array[Transform3D] = []
	connected.resize(links.size())
	for i: int in CHAIN_ORDER:
		var xf := last_stable[i]
		var parent_index: int = PARENTS[i]
		if parent_index >= 0:
			xf.origin = connected[parent_index]*parent_anchor[i] - xf.basis*child_anchor[i]
		connected[i] = xf
	for half_index in halves.size():
		var pivot := halves[half_index]
		var start := original[half_index]*pivot.transform
		var inverse := pivot.global_transform.affine_inverse()
		for i in links.size():
			var belongs := 0 if i == 0 or (i>=12 and i<=17) else 1
			if belongs != half_index: continue
			var delta_pose := inverse*connected[i]*original[i].affine_inverse()*start
			skeletons[half_index].set_bone_pose(i,delta_pose)

func _contact(_floor: Node, half_index: int, rigid: RigidBody3D) -> void:
	rigid.angular_damp = 2.5
	if touched[half_index]: return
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
	if not settled or quiet_time < 0.18: return
	_update_skins()
	for i in halves.size():
		var pivot := halves[i]
		var piece := pivot.get_child(1) as MeshInstance3D
		var cap := pivot.get_child(2) as MeshInstance3D
		var arrays := piece.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var poses: Array[Transform3D] = []
		for j in links.size(): poses.append(skeletons[i].get_bone_pose(j))
		for vertex in points.size():
			var point := Vector3.ZERO
			var normal := Vector3.ZERO
			for j in 4:
				var slot := vertex*4+j
				var weight := weights[slot]
				if weight <= 0.0: continue
				var pose := poses[bones[slot]]
				point += (pose*points[vertex])*weight
				normal += (pose.basis*normals[vertex])*weight
			points[vertex] = point
			normals[vertex] = normal.normalized()
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_BONES] = null
		arrays[Mesh.ARRAY_WEIGHTS] = null
		var baked := ArrayMesh.new()
		baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		baked.surface_set_material(0,piece.mesh.surface_get_material(0))
		get_parent().get("remains").stamp_pose(keys[i]+"body",baked,pivot.global_transform)
		get_parent().get("remains").stamp_pose(keys[i]+"cap",cap.mesh,cap.global_transform)
	queue_free()

func _physics_process(delta: float) -> void:
	_validate_links(delta)
	_update_skins()
	if not settled: return
	for rigid in links:
		if not rigid.sleeping and (rigid.linear_velocity.length() > 0.20 or rigid.angular_velocity.length() > 2.5):
			quiet_time = 0.0
			return
	quiet_time += delta
	if archive_requested: retire()
