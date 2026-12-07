extends RefCounted

# The reference model is in an A-pose. Build inverse binds against that pose, using
# the axes of the purchased skeleton so its existing animation clips drive it.
const NAMES := ["Hips","Spine","Spine1","Spine2","Neck","Head","LeftArm","LeftForeArm","LeftHand","RightArm","RightForeArm","RightHand","LeftUpLeg","LeftLeg","LeftFoot","RightUpLeg","RightLeg","RightFoot","LeftShoulder","RightShoulder"]
const CHILD := ["Spine","Spine1","Spine2","Neck","Head","","LeftForeArm","LeftHand","LeftHandMiddle3","RightForeArm","RightHand","RightHandMiddle3","LeftLeg","LeftFoot","LeftToeBase","RightLeg","RightFoot","RightToeBase","LeftArm","RightArm"]
static func joints(style: int) -> PackedVector3Array:
	var width: float = [0.97,1.00,1.18,1.03][style]
	var p := PackedVector3Array([Vector3(0,0.509,0),Vector3(0,0.588,0),Vector3(0,0.696,0),Vector3(0,0.773,0),Vector3(0,0.846,0),Vector3(0,0.887,0)])
	for side: float in [1.0,-1.0]:
		p.append(Vector3(side*0.110*width,0.802,0))
		p.append(Vector3(side*0.165*width,0.631,0))
		p.append(Vector3(side*0.182*width,0.490,0.012))
	for side: float in [1.0,-1.0]:
		p.append(Vector3(side*0.061*width,0.502,0))
		p.append(Vector3(side*0.076*width,0.281,0.008))
		p.append(Vector3(side*0.09*width,0.074,-0.006))
	p.append(Vector3(0.033,0.804,0))
	p.append(Vector3(-0.033,0.804,0))
	for i in p.size(): p[i] *= 1.82
	return p

static func tip(i: int, p: PackedVector3Array) -> Vector3:
	match i:
		18: return p[6]
		19: return p[9]
		5: return p[i]+Vector3.UP*0.175
		8,11: return p[i]+Vector3(signf(p[i].x)*0.015,-0.14,0.015)
		14,17: return p[i]+Vector3(0,-0.08,0.15)
	return p[i+1]

static func skin(sk: Skeleton3D, style: int) -> Skin:
	var result := Skin.new()
	var p := joints(style)
	for i in NAMES.size():
		var bone := sk.find_bone(NAMES[i])
		var bind := sk.get_bone_global_rest(bone)
		var rest_basis := bind.basis.orthonormalized()
		var child := sk.find_bone(CHILD[i]) if CHILD[i] != "" else -1
		var original := (sk.get_bone_global_rest(child).origin-bind.origin).normalized() if child>=0 else (bind.origin-sk.get_bone_global_rest(sk.get_bone_parent(bone)).origin).normalized()
		var orient := Basis(Quaternion(original,p[i].direction_to(tip(i,p))))*rest_basis
		result.add_bind(bone,Transform3D(orient,p[i]).affine_inverse())
	return result
