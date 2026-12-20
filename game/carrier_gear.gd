extends RefCounted
## Each carrier wears a fitted kit on the infected skeleton. A weapon remains
## independent of the outfit so it can be disarmed and used by the survivor.

const RPG7 := preload("res://game/rpg7.gd")
const Assets := preload("res://game/asset_io.gd")
const Grenade := preload("res://game/grenade.gd")
const HeavyWeapons := preload("res://game/heavy_weapons.gd")

const Flame36 := preload("res://game/flame36.gd")
const Kit := preload("res://game/kit37.gd")
const Role := Kit.Role
enum Kind { NONE, ROCKET, GRENADE, M4A1, UZI, HMG, FLAME, DRAGON, SCOUT, SWAT, AK }

const NAMES := ["", "ASKER · RPG-7", "İKMALCİ · EL BOMBASI", "ASKER · M4A1 + T40", "GÜVENLİK · ÇİFT UZİ", "AĞIR PİYADE · MAKİNELİ",
	"YAKICI · KOR", "PİRO · DRAGON’S BREATH", "KOMANDO · SUSTURUCULU AR", "SWAT · KALKAN", "AK-47"]
const COLORS := [Color.WHITE, Color("#f2b04e"), Color("#d9e04a"), Color("#7fd0ff"), Color("#ff8a5c"), Color("#c58cff"),
	Color("#ff6327"), Color("#ffb044"), Color("#9de381"), Color("#72b4f7"), Color("#b1d0be")]
const ARRIVALS := ["", "Dönüşmüş asker yaklaşıyor · RPG-7", "Mühimmatçı yaklaşıyor · El bombası",
	"Dönüşmüş asker yaklaşıyor · M4A1 + T40", "Dönüşmüş güvenlik görevlisi · Çift Uzi", "Ağır piyade yaklaşıyor · Ağır makineli",
	"Yakıcı yaklaşıyor · KOR alev silahı", "Piro yaklaşıyor · Dragon’s Breath", "Komando yaklaşıyor · Susturuculu AR", "SWAT yaklaşıyor · Kalkan", "AK-47"]
const DROP_TAGS := ["", "RPG-7", "EL BOMBASI", "M4A1 + T40", "ÇİFT UZİ", "AĞIR MAKİNELİ", "KOR · ALEV SİLAHI", "DRAGON’S BREATH", "SUSTURUCULU AR", "SWAT · KALKAN", "AK-47"]
const DROP_NOTES := ["", "RPG-7 düştü", "El bombaları düştü", "M4A1 düştü", "Çift Uzi düştü", "Ağır makineli düştü",
	"KOR alev silahı düştü", "Dragon’s Breath fişekleri düştü", "Susturuculu AR düştü", "SWAT tüfeği ve kalkan düştü", "AK-47 bırakıldı"]
const TAKE_NOTES := ["", "RPG-7 alındı", "El bombaları alındı", "M4A1 alındı · T veya orta tuş ile T40", "Çift Uzi alındı · İki elde", "Ağır makineli alındı · Ağır adım",
	"KOR alındı · Ateşe basılı tut", "Dragon’s Breath fişekleri alındı", "Susturuculu AR alındı", "SWAT tüfeği ve kalkan alındı", "AK-47 alındı"]
## Full model inventory, used to warm the mesh cache only.
const ORDER := [Kind.M4A1, Kind.ROCKET, Kind.UZI, Kind.GRENADE, Kind.HMG, Kind.FLAME, Kind.DRAGON, Kind.SCOUT, Kind.SWAT]
const GRIPS := {Kind.M4A1: Vector3(0.0, -0.10, 0.60), Kind.HMG: Vector3(0.0, -0.105, 0.712), Kind.UZI: Vector3(0.0, -0.0596, 0.156),
	Kind.AK: Vector3(0.0, -0.075, 0.68),
	Kind.FLAME: Vector3(0.0, -0.105, 0.68), Kind.SCOUT: Vector3(0.0, -0.10, 0.78), Kind.SWAT: Vector3(0.0, -0.10, 0.5)}
const RPG_GRIP := Vector3(0.0, -0.092, -0.092)
## The cast is drawn about 1.77 times life size; the weapons match the hero's at 1.9.
const BODY_SCALE := 1.77
const WEAPON_SCALE := 1.9
## Head and chest bones point their X axis up, Y to the back and Z to the right. This basis
## turns kit modeled Y-up and facing -Z into that frame.
const UPRIGHT := Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0))

## How each weapon sits in the right hand, in the hand bone's frame (life size).
static var hold_rocket := Transform3D(Basis(Vector3(-0.0, 0.0, 1.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0)), Vector3(-0.05, 0.0, 0.02))
static var hold_grenade := Transform3D(Basis.IDENTITY, Vector3(-0.055, 0.0, 0.02))

static var _materials := {}
static var _fits := {}
## Built kit and weapons, copied for each carrier: building a weapon in code took 5-115 ms
## (the RPG-7 ~20 ms every time) and froze the game for a frame whenever a carrier arrived.
## Copies share meshes and materials with the template.
static var _templates := {}
static var _ak_mesh: ArrayMesh
static var _ak_finish: StandardMaterial3D
static var _pickup_ring: ArrayMesh


## Open at the muzzle and stock. A single flat surface avoids painting bright
## strips over the receiver when a gun rests less than a centimetre above it.
static func pickup_ring() -> ArrayMesh:
	if _pickup_ring != null:
		return _pickup_ring
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	const STEPS := 18
	for arc in 4:
		for i in STEPS + 1:
			var a := arc * PI * 0.5 + deg_to_rad(18.0 + 54.0 * i / STEPS)
			var radial := Vector3(cos(a), 0, sin(a))
			var index := vertices.size()
			vertices.append(radial * 0.622)
			vertices.append(radial * 0.666)
			normals.append(Vector3.UP)
			normals.append(Vector3.UP)
			if i < STEPS:
				indices.append_array(PackedInt32Array([index,index+1,index+2,index+2,index+1,index+3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	_pickup_ring = ArrayMesh.new()
	_pickup_ring.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _pickup_ring


## One mesh and finish for the muzzle mount, back sling and floor.
static func ak47() -> MeshInstance3D:
	if _ak_mesh == null:
		var file := FileAccess.open("res://game/art/pump_trial/ak.meshbin", FileAccess.READ)
		if file == null or file.get_length() < 4:
			return null
		var count := file.get_32()
		if count == 0 or file.get_length() < 4 + count * 32:
			return null
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = file.get_buffer(count * 12).to_vector3_array()
		arrays[Mesh.ARRAY_NORMAL] = file.get_buffer(count * 12).to_vector3_array()
		arrays[Mesh.ARRAY_TEX_UV] = file.get_buffer(count * 8).to_vector2_array()
		_ak_mesh = ArrayMesh.new()
		_ak_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_ak_finish = StandardMaterial3D.new()
		_ak_finish.albedo_texture = Assets.texture("res://game/art/pump_trial/ak_albedo.jpg")
		_ak_finish.albedo_color = Color.WHITE if _ak_finish.albedo_texture else Color("#444b51")
		_ak_finish.cull_mode = BaseMaterial3D.CULL_DISABLED
		_ak_finish.roughness = 0.65
	var model := MeshInstance3D.new()
	model.name = "AK47"
	model.mesh = _ak_mesh
	model.material_override = _ak_finish
	return model


## Dresses the zombie for its weapon and returns the weapon node, held in its right hand.
static func equip(rig: Node3D, kind: int) -> Node3D:
	var skeleton: Skeleton3D = rig.get("skeleton")
	var head := attach(skeleton, "Head")
	var chest := attach(skeleton, "Spine2")
	var hand := attach(skeleton, "RightHand")
	if head == null or chest == null or hand == null:
		return null
	var body := fit(rig)
	var skull: Dictionary = body.head
	var torso: Dictionary = body.chest
	var front: float = torso.front
	var back: float = torso.back
	var middle: Vector3 = torso.center
	_dress(rig,skeleton,head,chest,skull,torso,_role(kind),kind==Kind.HMG)
	if kind == Kind.ROCKET:
		var spare := Node3D.new()
		spare.name = "Spare rocket"
		var round := _copy("spare rocket", RPG7.rocket.bind(true))
		round.position.z = 0.54
		spare.add_child(round)
		_settle(chest, spare, Transform3D(UPRIGHT * Basis(Vector3.FORWARD, 0.5) * Basis(Vector3.RIGHT, PI * 0.5), UPRIGHT * Vector3(middle.x - 0.03, 0.02, middle.z + back + 0.06)), BODY_SCALE)
	if kind == Kind.GRENADE:
		for x in [-0.065, 0.06]:
			var spare := _copy("grenade", Grenade.build)
			_settle(chest, spare, Transform3D(UPRIGHT, UPRIGHT * Vector3(middle.x + x, -0.2, middle.z - front - 0.045)), BODY_SCALE)
	if kind in [Kind.FLAME, Kind.DRAGON, Kind.HMG]:
		var chest_origin := Vector3(middle.x, -0.1, middle.z + back + 0.044)
		_place(chest, _copy("pack %d" % kind, _pack.bind(kind)), chest_origin, BODY_SCALE)
	var weapon := build_weapon(kind)
	weapon.name = "Carried"
	_settle(hand, weapon, hold_grenade if kind in [Kind.GRENADE, Kind.DRAGON] else hold_rocket, WEAPON_SCALE)
	if kind == Kind.SWAT:
		# The infected swings its gun freely. Suspend the shield from its
		# off-side shoulder so the plate cannot swing through the floor.
		var shield := weapon.get_node(^"SWAT/Shield") as MeshInstance3D
		weapon.set_meta(&"carried_shield", weakref(shield))
		shield.set_meta(&"clean_finish",shield.material_override)
		shield.material_override=Kit.field_finish
		shield.add_child(_panel("harness",Role.POLICE))
		# Hinge the carrier plate at the upper edge. Its lower half stands
		# forward of the swaying hands and stock even when the spine curls.
		var plate:=Basis(Vector3.UP,.07)*Basis(Vector3.RIGHT,.39)
		var hinge:=Vector3(-.244,.163,.215)
		var gap:=.241 if int(rig.get("body_type"))==2 else .207
		var anchor:=Vector3(middle.x-.060,.093,middle.z-front-gap)
		_settle(chest,shield,Transform3D(UPRIGHT*plate,UPRIGHT*(anchor-plate*hinge)),BODY_SCALE)
	return weapon


## The officer shares the walker skeleton, which has no dedicated sling node.
## Keep the rifle broadside against the back, centred between the shoulders.
static func sling(rig: Node3D, gun: Node3D) -> void:
	var chest := attach(rig.get("skeleton"), "Spine2")
	var torso: Dictionary = fit(rig).chest
	var center: Vector3 = torso.center
	var back := Vector3(center.x, -0.12, center.z + float(torso.back) + 0.05)
	var rotation := Basis(Vector3.FORWARD, -0.65) * Basis(Vector3.RIGHT, PI * .5) * Basis(Vector3.BACK, PI * .5)
	var offset := back - rotation * Vector3(0, 0, -0.21)
	_settle(chest, gun, Transform3D(UPRIGHT * rotation, UPRIGHT * offset), BODY_SCALE)


static func _role(kind:int)->int:
	match kind:
		Kind.GRENADE:return Role.RESCUE
		Kind.SWAT:return Role.POLICE
		Kind.SCOUT:return Role.SCOUT
		Kind.FLAME,Kind.DRAGON:return Role.FIRE
		Kind.UZI:return Role.SECURITY
	return Role.FIELD


static func _panel(piece:String,role:int)->Node3D:
	var key:="%s37 %d"%[piece,role]
	if not _templates.has(key):
		var build:=Kit.new()
		_templates[key]=build.call(piece,role)
	return (_templates[key] as Node3D).duplicate()


static func _dress(rig:Node3D,skeleton:Skeleton3D,head:Node3D,chest:Node3D,skull:Dictionary,torso:Dictionary,role:int,heavy:bool)->void:
	var style:=int(rig.get("body_type"))
	var broad:=style==2
	if role==Role.SECURITY:
		_place(head,_copy("cap %d"%style,_cap.bind(skull.radii)),skull.center,BODY_SCALE)
	else:
		var hat:=_panel("helmet",role)
		var size:Vector3=skull.radii
		_place(head,hat,skull.center,BODY_SCALE)
		hat.scale*=Vector3((size.x+.031)/.096,(size.y+.041)/.098,(maxf(size.z,.083)+.027)/.115)
	var coat:=_panel("vest",role)
	var center:Vector3=torso.center
	var depth:float=(torso.front+torso.back)*.5
	_place(chest,coat,center+Vector3(0,.016,(torso.back-torso.front)*.5),BODY_SCALE)
	coat.scale*=Vector3(1.53 if broad else 1.,1.05,(depth+.029)/.127)
	if heavy:role=Role.POLICE
	if role not in [Role.SCOUT,Role.POLICE,Role.RESCUE] or style not in [0,1,2]:return
	# Bone axes on the T-pose mannequin differ from each imported body's skin
	# bind poses. Centres below were measured from vertices with >27% weight
	# on the bone at 70 mm below the joint (woman, lean, heavy). Each pair
	# stores x and z in the joint's local upright frame, left then right.
	var arm_centres:Vector4=[Vector4(.032,.072,-.039,.068),Vector4(.020,.019,-.033,.022),Vector4(.009,.129,-.020,.124)][style]
	var leg_centres:Vector4=[Vector4(-.010,.087,-.001,.085),Vector4(-.008,.040,.011,.044),Vector4(-.025,.147,.004,.144)][style]
	for side:int in [-1,1]:
		var at:=0 if side<0 else 2
		var arm:=attach(skeleton,"RightArm" if side==1 else "LeftArm")
		var leg:=attach(skeleton,"RightLeg" if side==1 else "LeftLeg")
		if arm!=null:
			var sleeve:=_panel("sleeve",role)
			var axes:=Basis(-Vector3.BACK,Vector3.RIGHT*side,Vector3.DOWN*side)
			var offset:=Vector3(arm_centres[at],0.,arm_centres[at+1])
			_settle(arm,sleeve,Transform3D(axes,axes*offset),BODY_SCALE)
			sleeve.scale*=Vector3(1.24,1.06,1.69) if broad else Vector3(.91,.91,1.)
		if leg!=null:
			var knee:=_panel("knee",role)
			var axes:=Basis(Vector3.BACK,Vector3.LEFT*side,Vector3.DOWN*side)
			var offset:=Vector3(leg_centres[at],0. if role==Role.RESCUE else .055,leg_centres[at+1])
			_settle(leg,knee,Transform3D(axes,axes*offset),BODY_SCALE)
			knee.scale*=Vector3(1.28,1.,1.52) if broad else Vector3(.99,.94,1.06)


# Place the separated plate flat under the carbine before the drop settles.
static func release_shield(weapon: Node3D) -> void:
	if not is_instance_valid(weapon) or not weapon.has_meta(&"carried_shield"):
		return
	var shield := (weapon.get_meta(&"carried_shield") as WeakRef).get_ref() as MeshInstance3D
	weapon.remove_meta(&"carried_shield")
	if is_instance_valid(shield):
		var mount:=shield.get_node_or_null(^"Carrier harness")
		if mount!=null:mount.free()
		if shield.has_meta(&"clean_finish"):
			shield.material_override=shield.get_meta(&"clean_finish")
			shield.remove_meta(&"clean_finish")
		shield.reparent(weapon.get_node(^"SWAT"), false)
		shield.transform = SHIELD_AT_REST


const SHIELD_AT_REST := Transform3D(Basis(Vector3(0,0,-1), Vector3.UP, Vector3.RIGHT), Vector3(-0.29,0.025,0.14))


## The bonus weapon itself, as a carrier holds it and as it lies when dropped.
static func build_weapon(kind: int) -> Node3D:
	return _copy("weapon %d" % kind, _make_weapon.bind(kind))


## Builds every carried weapon once, while the run loads, so no carrier pays for it in a fight.
static func prewarm() -> void:
	var ak := ak47()
	if ak != null:
		ak.free()
	for kind in ORDER:
		_copy("weapon %d" % kind, _make_weapon.bind(kind)).free()
	for role:int in Role.values():
		_panel("vest",role).free()
		if role==Role.POLICE:_panel("harness",role).free()
		if role!=Role.SECURITY:_panel("helmet",role).free()
		if role in [Role.SCOUT,Role.POLICE,Role.RESCUE]:
			_panel("sleeve",role).free()
			_panel("knee",role).free()
	for kind in [Kind.FLAME, Kind.DRAGON, Kind.HMG]:
		_copy("pack %d" % kind, _pack.bind(kind)).free()
	_copy("elite", _elite).free()
	_copy("spare rocket", RPG7.rocket.bind(true)).free()
	_copy("grenade", Grenade.build).free()


## Frees the templates (on leaving a run).
static func release() -> void:
	for template: Node in _templates.values():
		if is_instance_valid(template):
			template.free()
	_templates.clear()


static func _copy(key: String, make: Callable) -> Node3D:
	if not _templates.has(key) or not is_instance_valid(_templates[key]):
		_templates[key] = make.call()
	return (_templates[key] as Node3D).duplicate()


static func _make_weapon(kind: int) -> Node3D:
	match kind:
		Kind.ROCKET:
			return RPG7.build()
		Kind.GRENADE:
			return Grenade.build()
		Kind.DRAGON:
			return _case()
	var holder := Node3D.new()
	var gun := player_weapon(kind)
	gun.position = RPG_GRIP - GRIPS[kind]
	if kind == Kind.SWAT:
		(gun.get_node(^"Shield") as Node3D).transform = SHIELD_AT_REST
	holder.add_child(gun)
	if kind == Kind.UZI:
		var second := HeavyWeapons.uzi()
		second.position = gun.position + Vector3(-0.06, -0.03, 0.03)
		second.rotation = Vector3(0.0, 0.25, 1.4)
		holder.add_child(second)
	return holder


## Measures the body's own surface around the chest and skull, in each bone's upright frame
## (life-size meters): the meshes sit a little off their joints, so kit cut to the joints alone
## would float or sink. Cached per body style.
static func fit(rig: Node3D) -> Dictionary:
	var style := int(rig.get("body_type"))
	if _fits.has(style):
		return _fits[style]
	var skeleton: Skeleton3D = rig.get("skeleton")
	var outfit: MeshInstance3D = rig.get("outfit")
	# Only skin carried mainly by the trunk counts: arms hanging beside the chest would
	# otherwise swell the vest.
	var trunk := PackedVector3Array()
	var head := PackedVector3Array()
	var skin := outfit.skin
	var names := PackedStringArray()
	for i in skin.get_bind_count():
		var bone := skin.get_bind_bone(i)
		names.append(skeleton.get_bone_name(bone) if bone >= 0 else String(skin.get_bind_name(i)))
	for surface in outfit.mesh.get_surface_count():
		var arrays := outfit.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones = arrays[Mesh.ARRAY_BONES]
		var weights = arrays[Mesh.ARRAY_WEIGHTS]
		if bones == null or weights == null or bones.size() < vertices.size() * 4:
			trunk.append_array(vertices)
			continue
		var stride: int = bones.size() / vertices.size()
		for v in vertices.size():
			var best := 0
			for k in range(1, stride):
				if weights[v * stride + k] > weights[v * stride + best]:
					best = k
			var bind: int = bones[v * stride + best]
			var name := names[bind] if bind < names.size() else ""
			if name.contains("Arm") or name.contains("Hand"):
				continue
			trunk.append(vertices[v])
			if name.begins_with("Head"):
				head.append(vertices[v])
	var chest := _bone_space(trunk, skin, skeleton, "Spine2")
	var skull := _bone_space(head if head.size() > 200 else trunk, skin, skeleton, "Head")
	var result := {"chest": _fit_torso(chest), "head": _fit_skull(skull)}
	_fits[style] = result
	return result


# Mesh points in a bone's upright frame: rigidly carried by that bone, whatever the pose.
static func _bone_space(points: PackedVector3Array, skin: Skin, skeleton: Skeleton3D, bone: String) -> PackedVector3Array:
	var index := skeleton.find_bone(bone)
	var bind := Transform3D.IDENTITY
	for i in skin.get_bind_count():
		if skin.get_bind_bone(i) == index or String(skin.get_bind_name(i)) == bone:
			bind = skin.get_bind_pose(i)
			break
	var unit := skeleton.global_basis.get_scale().x / BODY_SCALE
	var to_upright := UPRIGHT.inverse() * unit
	var result := PackedVector3Array()
	result.resize(points.size())
	for i in points.size():
		result[i] = to_upright * (bind * points[i])
	return result


const TORSO_HEIGHTS := [-0.32, -0.25, -0.18, -0.11, -0.04, 0.03]
const SECTORS := 28

static func _fit_torso(points: PackedVector3Array) -> Dictionary:
	# The middle of the body's extent, not its mean: a belly would pull a mean forward.
	var xs := PackedFloat32Array()
	var zs := PackedFloat32Array()
	for p in points:
		if p.y > -0.32 and p.y < 0.03 and absf(p.x) < 0.3 and absf(p.z) < 0.5:
			xs.append(p.x)
			zs.append(p.z)
	var center := Vector3.ZERO
	if xs.size() > 20:
		xs.sort()
		zs.sort()
		center = Vector3((_quantile(xs, 0.04) + _quantile(xs, 0.96)) * 0.5, 0.0, (_quantile(zs, 0.03) + _quantile(zs, 0.97)) * 0.5)
	var rings := []
	for height in TORSO_HEIGHTS:
		var sectors := []
		for s in SECTORS:
			sectors.append(PackedFloat32Array())
		for p in points:
			if absf(p.y - height) > 0.025:
				continue
			var flat := Vector2(p.x - center.x, p.z - center.z)
			var radius := flat.length()
			if radius > 0.42:
				continue
			var sector := int(fposmod(atan2(flat.y, flat.x), TAU) / TAU * SECTORS) % SECTORS
			sectors[sector].append(radius)
		var radii := PackedFloat32Array()
		for s in SECTORS:
			radii.append(_surface(sectors[s]))
		# Empty sectors borrow from their neighbours.
		for pass_index in 3:
			for s in SECTORS:
				if radii[s] <= 0.0:
					radii[s] = maxf(radii[(s + SECTORS - 1) % SECTORS], radii[(s + 1) % SECTORS])
		for s in SECTORS:
			if radii[s] <= 0.0:
				radii[s] = 0.15
		# Torn shirt tails and loose flaps stand off the body: cap them near the ring's median.
		var sorted := radii.duplicate()
		sorted.sort()
		var limit := sorted[SECTORS / 2] * 1.3
		for s in SECTORS:
			radii[s] = minf(radii[s], limit)
		rings.append(radii)
	var front := 0.0
	var back := 0.0
	for radii in rings.slice(1, 5):
		front = maxf(front, radii[int(SECTORS * 0.75)])
		back = maxf(back, radii[int(SECTORS * 0.25)])
	return {"center": center, "rings": rings, "front": front, "back": back}


# The torso surface in one direction: the nearest cluster of radii, ignoring an arm beyond
# a gap.
static func _surface(radii: PackedFloat32Array) -> float:
	if radii.is_empty():
		return 0.0
	radii.sort()
	var edge := radii[0]
	for r in radii:
		if r - edge > 0.035:
			break
		edge = r
	return edge


static func _fit_skull(points: PackedVector3Array) -> Dictionary:
	var xs := PackedFloat32Array()
	var ys := PackedFloat32Array()
	var zs := PackedFloat32Array()
	for p in points:
		if p.y > 0.04 and p.y < 0.32 and Vector2(p.x, p.z).length() < 0.2:
			xs.append(p.x)
			ys.append(p.y)
			zs.append(p.z)
	if xs.size() < 20:
		return {"center": Vector3(0, 0.06, 0), "radii": Vector3(0.1, 0.12, 0.11)}
	xs.sort()
	ys.sort()
	zs.sort()
	var top := _quantile(ys, 0.995)
	var low_x := _quantile(xs, 0.02)
	var high_x := _quantile(xs, 0.98)
	var low_z := _quantile(zs, 0.03)
	var high_z := _quantile(zs, 0.93)
	var radii := Vector3((high_x - low_x) * 0.5, 0.0, (high_z - low_z) * 0.5)
	# The rim sits at brow height, a little more than half the skull's width below its top.
	var rim := top - (radii.x + radii.z) * 0.5 * 0.95
	radii.y = (radii.x + radii.z) * 0.5 * 0.78
	return {"center": Vector3((low_x + high_x) * 0.5, rim, (low_z + high_z) * 0.5), "radii": radii}


static func _quantile(sorted: PackedFloat32Array, q: float) -> float:
	return sorted[clampi(int(q * (sorted.size() - 1)), 0, sorted.size() - 1)]


## A bone attachment kept on the skeleton, placed at the bone's current pose right away.
static func attach(skeleton: Skeleton3D, bone: String) -> BoneAttachment3D:
	var index := skeleton.find_bone(bone)
	if index < 0:
		return null
	var existing := skeleton.get_node_or_null(NodePath("Gear " + bone)) as BoneAttachment3D
	if existing != null:
		return existing
	var node := BoneAttachment3D.new()
	node.name = "Gear " + bone
	node.bone_name = bone
	skeleton.add_child(node)
	# Ahead of the outfit, which stays the skeleton's last child.
	skeleton.move_child(node, 0)
	node.transform = skeleton.get_bone_global_pose(index)
	return node


# Places kit modeled upright (Y up, facing -Z) at an offset in that upright frame.
static func _place(bone: Node3D, kit: Node3D, offset: Vector3, scale: float) -> void:
	_settle(bone, kit, Transform3D(UPRIGHT, UPRIGHT * offset), scale)


# Places a node by a transform written in the bone's own orthonormal frame, in life-size
# meters, whatever scale the imported skeleton carries.
static func _settle(bone: Node3D, kit: Node3D, local: Transform3D, scale: float) -> void:
	if kit.get_parent() != bone:
		if kit.get_parent() != null:
			kit.get_parent().remove_child(kit)
		bone.add_child(kit)
	var frame := bone.global_transform
	var axes := frame.basis.orthonormalized()
	kit.global_transform = Transform3D((axes * local.basis).orthonormalized().scaled_local(Vector3.ONE * scale), frame.origin + axes * (local.origin * scale))


static func _cap(skull: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "Cap"
	var shell := SphereMesh.new()
	shell.radius = 0.112
	shell.height = 0.224
	shell.is_hemisphere = true
	shell.radial_segments = 24
	shell.rings = 8
	var crown := _mesh(root, shell, material(&"cap"))
	var fitted := (skull + Vector3(0.008, 0.006, 0.008)) / 0.112
	crown.scale = Vector3(fitted.x, fitted.y * 0.85, fitted.z)
	var visor := CylinderMesh.new()
	visor.top_radius = 0.085
	visor.bottom_radius = 0.085
	visor.height = 0.008
	visor.radial_segments = 20
	var peak := _mesh(root, visor, material(&"cap"))
	peak.position = Vector3(0.0, 0.004, -fitted.z * 0.112 - 0.05)
	peak.scale = Vector3(1.05, 1.0, 0.78)
	peak.rotation.x = 0.16
	var badge := _box(root, Vector3(0.0, 0.04, -fitted.z * 0.112 * 0.93), Vector3(0.036, 0.024, 0.006), material(&"badge"))
	badge.rotation.x = -0.35
	return root


static func _mesh(parent: Node3D, mesh: Mesh, surface: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = surface
	parent.add_child(instance)
	return instance


static func _box(parent: Node3D, at: Vector3, size: Vector3, surface: Material) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	var instance := _mesh(parent, shape, surface)
	instance.position = at
	return instance


static func material(kind: StringName) -> StandardMaterial3D:
	if _materials.has(kind):
		return _materials[kind]
	var made := StandardMaterial3D.new()
	made.cull_mode = BaseMaterial3D.CULL_DISABLED
	made.roughness = 0.85
	match kind:
		&"helmet":
			made.albedo_color = Color("#525839")
		&"strap":
			made.albedo_color = Color("#2b2c24")
		&"metal":
			made.albedo_color = Color("#3a3c38")
			made.metallic = 0.6
			made.roughness = 0.45
		&"plate":
			made.albedo_color = Color("#5b5c3f")
		&"pouch":
			made.albedo_color = Color("#4a4c33")
		&"cap":
			made.albedo_color = Color("#1d2024")
		&"badge":
			made.albedo_color = Color("#c9a640")
			made.metallic = 0.7
			made.roughness = 0.35
		&"guard":
			made.albedo_color = Color("#22262b")
		&"reflect":
			made.albedo_color = Color("#d9e04a")
			made.emission_enabled = true
			made.emission = Color("#6c7020")
			made.roughness = 0.4
	_materials[kind] = made
	return made


# All attachments rigidly following a single bone are baked together. The colour
# per vertex keeps the various pieces in one draw call without an atlas per rig.
class Trim:
	var geometry := SurfaceTool.new()
	var colours := PackedColorArray()
	static var steel: StandardMaterial3D
	static var cube := BoxMesh.new()
	static var tube := CylinderMesh.new()
	static var ball := SphereMesh.new()
	static var counts := PackedInt32Array()

	func _init() -> void:
		if steel == null:
			steel = StandardMaterial3D.new()
			steel.vertex_color_use_as_albedo = true
			steel.vertex_color_is_srgb = true
			steel.metallic = 0.22
			steel.roughness = 0.54
			cube.size = Vector3.ONE
			tube.height = 1.0
			tube.top_radius = 0.5
			tube.bottom_radius = 0.5
			tube.radial_segments = 12
			tube.rings = 1
			ball.radial_segments = 12
			ball.rings = 6
			for mesh in [cube, tube, ball]:
				counts.append(mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size())
		geometry.begin(Mesh.PRIMITIVE_TRIANGLES)

	func add(pos: Vector3, size: Vector3, colour: Color, rotation := Vector3.ZERO, shape := 0) -> void:
		var mesh: Mesh = cube if shape == 0 else (tube if shape == 1 else ball)
		geometry.append_from(mesh, 0, Transform3D(Basis.from_euler(rotation).scaled_local(size), pos))
		var count := counts[shape]
		for j in count:
			colours.append(colour)

	func box(x: float, y: float, z: float, w: float, h: float, d: float, colour: Color, angle := 0.0) -> void:
		add(Vector3(x,y,z), Vector3(w,h,d), colour, Vector3(0,0,angle))

	func upright(x: float, y: float, z: float, size: float, h: float, colour: Color) -> void:
		add(Vector3(x,y,z), Vector3(size,h,size), colour, Vector3.ZERO, 1)

	func barrel(x: float, y: float, z: float, size: float, length: float, colour: Color) -> void:
		add(Vector3(x,y,z), Vector3(size,length,size), colour, Vector3(PI/2,0,0), 1)

	func finish(title: String) -> MeshInstance3D:
		var arrays := geometry.commit_to_arrays()
		arrays[Mesh.ARRAY_COLOR] = colours
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var result := MeshInstance3D.new()
		result.name = title
		result.mesh = mesh
		result.material_override = steel
		return result

const GUN := Color("#31393e")
const RUBBER := Color("#14171c")
const EDGE := Color("#8e958f")
const AMBER := Color("#ffb638")
const FIRE := Color("#ec5725")
const WINE := Color("#9f2022")
const BRASS := Color("#eab860")
const KHAKI := Color("#77755c")
const MOSS := Color("#494d36")
const BLUE := Color("#88d6ee")
const LENS := Color("#24445a")
const GRAY := Color("#48555f")

# Player muzzle mount. The carrier's right hand moves this same geometry by
# GRIPS[kind], and the weapon stays intact on the way to the floor.
static func player_weapon(kind: int) -> Node3D:
	match kind:
		Kind.AK: return ak47()
		Kind.FLAME: return Flame36.build_weapon()
		Kind.SCOUT, Kind.SWAT:
			return _copy("carbine %d" % kind, _carbine.bind(kind == Kind.SCOUT))
		Kind.M4A1: return HeavyWeapons.m4a1()
		Kind.HMG: return HeavyWeapons.heavy_mg()
		_: return HeavyWeapons.uzi()

static func _carbine(scout: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "Scout" if scout else "SWAT"
	var body := HeavyWeapons._scanned("m4a1")
	if body != null:
		var shrink := 1.0 if scout else (0.50 / 0.60)
		body.scale.z = shrink
		body.position = -HeavyWeapons.M4_MUZZLE * Vector3(1,1,shrink)
		if scout: body.position.z += 0.18
		root.add_child(body)
	var kit := Trim.new()
	if scout:
		kit.barrel(0,0,0.11,0.052,0.214,GUN)
		kit.barrel(0,0,0.005,0.044,0.008,RUBBER)
		for z in [0.017,0.034,0.132,0.146,0.16,0.198]:
			kit.barrel(0,0,z,0.055,0.008,KHAKI)
		kit.box(0,0.045,0.685,0.036,0.023,0.21,RUBBER)
		kit.barrel(0,0.086,0.667,0.04,0.32,GUN)
		kit.barrel(0,0.086,0.536,0.068,0.094,MOSS)
		kit.barrel(0,0.086,0.49,0.053,0.004,LENS)
		kit.barrel(0,0.086,0.794,0.058,0.075,GUN)
		for z in [0.61,0.73]:
			kit.box(0,0.073,z,0.05,0.043,0.023,GRAY)
			kit.barrel(0,0.086,z,0.058,0.023,KHAKI)
		kit.upright(0,0.109,0.667,0.044,0.046,RUBBER)
		kit.upright(0,0.133,0.667,0.043,0.005,BRASS)
		for i in 5:
			kit.barrel(0,0,0.388+i*0.023,0.074,0.015,MOSS if i%2==0 else KHAKI)
	else:
		# A compact shield set left of the bore, a viewport, reinforced
		# edges, bright identification tape and two chevrons on the face.
		kit.box(0,0.06,0.42,0.045,0.05,0.069,RUBBER)
		kit.box(0,0.064,0.383,0.036,0.028,0.008,LENS)
		root.add_child(kit.finish("Sight"))
		kit = Trim.new()
		kit.box(-0.129,-0.037,0.269,0.262,0.046,0.026,GUN)
		kit.box(-0.244,-0.108,0.215,0.405,0.541,0.032,GUN)
		kit.box(-0.244,-0.147,0.194,0.352,0.409,0.021,GRAY)
		kit.box(-0.244,0.09,0.186,0.317,0.093,0.024,RUBBER)
		kit.box(-0.244,0.09,0.17,0.26,0.061,0.009,LENS)
		kit.box(-0.244,0.108,0.164,0.245,0.008,0.005,BLUE)
		for x in [-0.441,-0.047]:
			kit.box(x,-0.11,0.214,0.02,0.54,0.045,RUBBER)
			for y in [-0.293,-0.052,0.114]:
				kit.barrel(x,y,0.19,0.014,0.012,EDGE)
		for y in [-0.315,0.031]:
			kit.box(-0.244,y,0.181,0.355,0.025,0.013,BLUE)
		for side in [-1,1]:
			for j in 2:
				kit.box(-0.244+side*0.05,-0.112-j*0.062,0.18,0.123,0.028,0.009,Color("#dfede8"),side*0.52)
	root.add_child(kit.finish("Accessories" if scout else "Shield"))
	return root

static func _case() -> Node3D:
	var kit := Trim.new()
	kit.box(0,-0.064,0,0.213,0.119,0.126,WINE)
	kit.box(0,-0.104,0,0.219,0.04,0.131,GUN)
	kit.box(0,-0.01,0,0.225,0.023,0.138,FIRE)
	kit.box(0,0.045,0,0.105,0.017,0.02,RUBBER)
	for side in [-1,1]:
		kit.box(0.046*side,0.021,0,0.015,0.054,0.02,GUN)
		kit.box(0.085*side,-0.063,0,0.016,0.126,0.141,RUBBER)
	for i in 5:
		kit.upright(-0.055+0.028*i,-0.059,-0.073,0.026,0.068,FIRE)
		kit.upright(-0.055+0.028*i,-0.032,-0.073,0.0265,0.019,BRASS)
	var result := Node3D.new()
	result.add_child(kit.finish("Dragon shells"))
	return result

static func _pack(kind: int) -> Node3D:
	var kit := Trim.new()
	kit.box(0,0,0.024,0.274,0.361,0.068,RUBBER)
	match kind:
		Kind.FLAME:
			for x in [-0.082,0.082]:
				kit.upright(x,0,0.12,0.147,0.346,WINE)
				for y in [-0.173,0.173]:
					kit.add(Vector3(x,y,0.12),Vector3(0.147,0.106,0.147),FIRE,Vector3.ZERO,2)
				kit.upright(x,0.223,0.12,0.068,0.062,BRASS)
				kit.barrel(x,0.25,0.126,0.043,0.079,GUN)
				kit.upright(x,0,0.12,0.151,0.057,AMBER)
				for y in [-0.108,0.108]:
					kit.upright(x,y,0.12,0.156,0.037,GUN)
			kit.box(0,0.25,0.125,0.186,0.019,0.026,RUBBER)
		Kind.DRAGON:
			kit.box(0,0,0.1,0.31,0.335,0.127,WINE)
			for row in 3:
				for j in 7:
					var x := -0.123 + 0.041*j
					var y := 0.106 - 0.105*row
					kit.upright(x,y,0.173,0.036,0.092,FIRE)
					kit.upright(x,y+0.039,0.173,0.037,0.02,BRASS)
				kit.box(0,0.098-row*0.105,0.18,0.302,0.039,0.032,RUBBER)
		Kind.HMG:
			kit.box(0,0,0.068,0.325,0.351,0.132,GUN)
			for side in [-1,1]:
				kit.box(side*0.186,0.105,0,0.118,0.115,0.176,GRAY,side*-0.35)
				kit.box(side*0.19,0.094,0,0.128,0.036,0.186,Color("#be8841"),side*-0.35)
			for j in 9:
				kit.box(-0.12+j*0.03,0.113-j*0.028,0.149,0.038,0.088,0.025,RUBBER,-0.75)
				kit.box(-0.12+j*0.03,0.113-j*0.028,0.166,0.021,0.072,0.018,BRASS,-0.75)
	var pack:=kit.finish("Field pack")
	pack.material_override=Kit.field_finish
	return pack

static func _elite() -> Node3D:
	var kit := Trim.new()
	for side in [-1,1]:
		for step in 3:
			kit.box((0.171+0.03*step)*side,0.09-0.017*step,0,0.081,0.069,0.201,BRASS if step==0 else WINE,side*-0.45)
		kit.box(0.216*side,0.106,0,0.025,0.025,0.209,AMBER)
	return kit.finish("Elite pauldrons")

static func mark_elite(rig: Node3D) -> void:
	if not is_instance_valid(rig): return
	var chest := attach(rig.get("skeleton"), "Spine2")
	if chest == null or chest.has_node(^"Elite pauldrons"): return
	var torso: Dictionary = fit(rig).chest
	var center: Vector3 = torso.center
	_place(chest, _copy("elite", _elite), center + Vector3(0,0,0.022), BODY_SCALE)

