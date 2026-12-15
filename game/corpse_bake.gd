extends RefCounted
# Poses an outfit on a worker thread for the archived corpse batches.
# bake_mesh_from_current_skeleton_pose reads the skinned mesh back from the GPU and
# stalled the frame for about 50 ms at each new corpse pose in a fight.
const WaistSplit := preload("res://game/waist_split.gd")


# Captures the current pose and starts skinning a copy of the outfit off the main thread.
static func start(outfit: MeshInstance3D, skeleton: Skeleton3D, source:ArrayMesh=null) -> Dictionary:
	if source==null:source=outfit.mesh
	var data := WaistSplit.prepare(source)
	var matrices: Array[Transform3D] = []
	for i in outfit.skin.get_bind_count():
		matrices.append(skeleton.get_bone_global_pose(outfit.skin.get_bind_bone(i)) * outfit.skin.get_bind_pose(i))
	var job := {"data": data, "source": source, "result": []}
	job.task = WorkerThreadPool.add_task(_skin.bind(data, matrices, job.result), false, "Corpse pose")
	return job


static func done(job: Dictionary) -> bool:
	return WorkerThreadPool.is_task_completed(job.task)


# Builds the posed mesh once the worker has finished; waits if it has not.
static func finish(job: Dictionary) -> ArrayMesh:
	WorkerThreadPool.wait_for_task_completion(job.task)
	var result: Array = job.result
	if result.size() != 3:
		return null
	var arrays: Array = (job.data.arrays as Array).duplicate()
	arrays[Mesh.ARRAY_VERTEX] = result[0]
	arrays[Mesh.ARRAY_NORMAL] = result[1]
	arrays[Mesh.ARRAY_TANGENT] = result[2]
	arrays[Mesh.ARRAY_BONES] = null
	arrays[Mesh.ARRAY_WEIGHTS] = null
	arrays[Mesh.ARRAY_TEX_UV2] = null
	var mesh := ArrayMesh.new()
	var source: ArrayMesh = job.source
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], source.get_meta("lods", {}))
	mesh.surface_set_material(0, source.surface_get_material(0))
	mesh.set_meta("archived",true)
	return mesh


static func _skin(data: Dictionary, matrices: Array[Transform3D], result: Array) -> void:
	var rest: PackedVector3Array = data.rest
	var bones: PackedInt32Array = data.bones
	var weights: PackedFloat32Array = data.weights
	var normals: PackedVector3Array = data.arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = data.arrays[Mesh.ARRAY_TANGENT] if data.arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var count := rest.size()
	var with_tangents := tangents.size() == count * 4
	var positions := PackedVector3Array()
	var turned := PackedVector3Array()
	var tangent_out := PackedFloat32Array()
	positions.resize(count)
	turned.resize(count)
	if with_tangents:
		tangent_out.resize(count * 4)
	for i in count:
		var p := Vector3.ZERO
		var n := Vector3.ZERO
		var t := Vector3.ZERO
		var tangent := Vector3(tangents[4*i], tangents[4*i+1], tangents[4*i+2]) if with_tangents else Vector3.ZERO
		for j in 4:
			var w := weights[4*i+j]
			if w <= 0.0:
				continue
			var m := matrices[bones[4*i+j]]
			p += (m * rest[i]) * w
			n += (m.basis * normals[i]) * w
			if with_tangents:
				t += (m.basis * tangent) * w
		positions[i] = p
		turned[i] = n.normalized()
		if with_tangents:
			t = t.normalized()
			tangent_out[4*i] = t.x
			tangent_out[4*i+1] = t.y
			tangent_out[4*i+2] = t.z
			tangent_out[4*i+3] = tangents[4*i+3]
	result.append(positions)
	result.append(turned)
	result.append(tangent_out if with_tangents else null)
