extends Node3D

signal piece_landed(at: Vector3, velocity: Vector3)
signal body_settled(at: Vector3, direction: Vector3)
const WAIST := 0.99
static var variants := {}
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
	var tint := PackedColorArray()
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
		var leg := 0.0
		var distal := 0.0
		var left := 0.0
		for j in 4:
			var w := weights[4*i+j]
			if w<=0.0: continue
			var bind := bones[4*i+j]
			var xf := skin_matrices[bind]
			pos+=(xf*rest[i])*w
			norm+=(xf.basis*norms[i])*w
			if bind in [6,7,8,9,10,11]: arm+=w
			if bind in [12,13,14,15,16,17]: leg+=w
			if bind in [7,8,10,11,13,14,16,17]: distal+=w
			if bind in [6,7,8,12,13,14]: left+=w
		posed.append(pos-center)
		norms[i]=norm.normalized()
		var edge := _edge(rest[i])
		if arm>0.5: edge=maxf(edge,0.08)
		coords.append(Vector2(edge,distal))
		tint.append(Color(arm,leg,left/maxf(arm+leg,0.0001),1.0))
	arrays[Mesh.ARRAY_VERTEX]=posed
	arrays[Mesh.ARRAY_NORMAL]=norms
	arrays[Mesh.ARRAY_TEX_UV2]=coords
	arrays[Mesh.ARRAY_COLOR]=tint
	arrays[Mesh.ARRAY_BONES]=null
	arrays[Mesh.ARRAY_WEIGHTS]=null
	var cloth_mesh := ArrayMesh.new()
	cloth_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var impact_center := sk.to_global(center)
	var flank := Vector3.UP.cross(body.axis).normalized()
	var side := -1.0 if randf()<0.5 else 1.0
	for index in 2:
		var upper := index==1
		var key := "split188_%d_%d_%d"%[style,index,int(rig.get("gait_time")*5.0)%8]
		body.keys.append(key)
		var material := ShaderMaterial.new()
		material.shader=preload("res://game/split_outfit.gdshader")
		material.set_shader_parameter("cloth",outfit.mesh.surface_get_material(0).albedo_texture)
		material.set_shader_parameter("upper",upper)
		var joints := [6,7,9,10] if upper else [12,13,15,16]
		for j in joints.size():
			var bone := outfit.skin.get_bind_bone(joints[j])
			var joint := sk.get_bone_global_pose(bone).origin - center
			material.set_shader_parameter(["root_l","hinge_l","root_r","hinge_r"][j],joint)
		var mesh: ArrayMesh=cloth_mesh.duplicate()
		mesh.surface_set_material(0,material)
		var rigid := RigidBody3D.new()
		rigid.mass = 2.0 if upper else 1.5
		rigid.collision_layer = 0
		rigid.collision_mask = preload("res://game/casings.gd").FLOOR_LAYER
		rigid.contact_monitor = true
		rigid.max_contacts_reported = 4
		var points := PackedVector3Array()
		for i in posed.size():
			if (coords[i].x >= 0.0) == upper:
				points.append(posed[i] * size)
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		var collider := CollisionShape3D.new()
		collider.shape = hull
		rigid.add_child(collider)
		body.add_child(rigid)
		rigid.global_transform = Transform3D(orientation, impact_center)
		var pivot := Node3D.new()
		rigid.add_child(pivot)
		pivot.scale = size
		body.halves.append(pivot)
		var piece := MeshInstance3D.new()
		piece.mesh=mesh
		pivot.add_child(piece)
		
		var cap := MeshInstance3D.new()
		cap.mesh=_torn_surface(cloth_mesh,upper)
		pivot.add_child(cap)
		
		var bias := clampf((wound-impact_center).dot(flank), -0.4, 0.4)
		var inherited: Vector3 = actor.get("motion_velocity")
		rigid.linear_velocity = inherited + body.axis * (1.45 if upper else 0.20)
		rigid.angular_velocity = flank * (4.3 if upper else -2.8) + body.axis * (side + bias)
		rigid.body_entered.connect(body._contact.bind(rigid,material), CONNECT_ONE_SHOT)
		var tween := pivot.create_tween()
		tween.tween_method(func(t: float): material.set_shader_parameter("fling",t),0.0,1.0,0.64)
		parent.get("projectile_fx").start_bleeding(pivot,upper)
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

func _contact(_floor: Node, rigid: RigidBody3D, material: ShaderMaterial) -> void:
	landed_count += 1
	rigid.angular_damp = 1.8
	var recoil := create_tween()
	recoil.tween_method(func(t: float): material.set_shader_parameter("contact_bend",sin(PI*t)*(1.0-t)),0.0,1.0,0.26)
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
	for i in halves.size():
		var pivot := halves[i]
		for j in pivot.get_child_count():
			var part := pivot.get_child(j) as MeshInstance3D
			get_parent().get("remains").stamp(keys[i]+str(j),part.mesh,part.global_transform,16,4.0)
	queue_free()

func _physics_process(delta: float) -> void:
	if not settled: return
	for pivot in halves:
		var rigid := pivot.get_parent() as RigidBody3D
		if not rigid.sleeping and (rigid.linear_velocity.length() > 0.07 or rigid.angular_velocity.length() > 0.22):
			quiet_time = 0.0
			return
	quiet_time += delta
	if archive_requested: retire()
