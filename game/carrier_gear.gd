extends RefCounted
## Turned soldiers and security guards carry the bonus weapons. Their kit is built in code
## and hung on the zombie skeleton: a combat helmet and plate carrier with a spare rocket for
## the soldier, a cap and a reflective vest with grenades for the guard, and the weapon itself
## in the right hand.

const RPG7 := preload("res://game/rpg7.gd")
const Grenade := preload("res://game/grenade.gd")
const HeavyWeapons := preload("res://game/heavy_weapons.gd")

const Flame36 := preload("res://game/flame36.gd")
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
const TAKE_NOTES := ["", "RPG-7 alındı", "El bombaları alındı", "M4A1 alındı · Sağ tık T40 bombaatar", "Çift Uzi alındı · İki elde", "Ağır makineli alındı · Ağır adım",
	"KOR alındı · Ateşe basılı tut", "Dragon’s Breath fişekleri alındı", "Susturuculu AR alındı", "SWAT tüfeği ve kalkan alındı", "AK-47 alındı"]
## Full model inventory, used to warm the mesh cache only.
const ORDER := [Kind.M4A1, Kind.ROCKET, Kind.UZI, Kind.GRENADE, Kind.HMG, Kind.FLAME, Kind.DRAGON, Kind.SCOUT, Kind.SWAT]
const GRIPS := {Kind.M4A1: Vector3(0.0, -0.10, 0.60), Kind.HMG: Vector3(0.0, -0.105, 0.712), Kind.UZI: Vector3(0.0, -0.0596, 0.156),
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
	var soldier := kind not in [Kind.UZI, Kind.GRENADE]
	var style := int(rig.get("body_type"))
	if soldier:
		_place(head, _copy("helmet %d" % style, _helmet.bind(skull.radii)), skull.center, BODY_SCALE)
		_place(chest, _copy("soldier vest %d" % style, _vest.bind(torso, true)), Vector3.ZERO, BODY_SCALE)
		var strap := _copy("webbing %d" % kind, _webbing.bind(kind))
		_place(chest, strap, Vector3(middle.x,-0.114,middle.z-front-0.045), BODY_SCALE)
	if kind == Kind.ROCKET:
		var spare := Node3D.new()
		spare.name = "Spare rocket"
		var round := _copy("spare rocket", RPG7.rocket.bind(true))
		round.position.z = 0.54
		spare.add_child(round)
		_settle(chest, spare, Transform3D(UPRIGHT * Basis(Vector3.FORWARD, 0.5) * Basis(Vector3.RIGHT, PI * 0.5), UPRIGHT * Vector3(middle.x - 0.03, 0.02, middle.z + back + 0.06)), BODY_SCALE)
	if not soldier:
		_place(head, _copy("cap %d" % style, _cap.bind(skull.radii)), skull.center, BODY_SCALE)
		_place(chest, _copy("guard vest %d" % style, _vest.bind(torso, false)), Vector3.ZERO, BODY_SCALE)
	if kind == Kind.GRENADE:
		for x in [-0.065, 0.06]:
			var spare := _copy("grenade", Grenade.build)
			_settle(chest, spare, Transform3D(UPRIGHT, UPRIGHT * Vector3(middle.x + x, -0.2, middle.z - front - 0.045)), BODY_SCALE)
	if kind in [Kind.FLAME, Kind.DRAGON, Kind.SCOUT, Kind.SWAT, Kind.HMG, Kind.GRENADE]:
		var chest_origin := Vector3(middle.x, -0.1, middle.z + back + 0.044)
		_place(chest, _copy("pack %d" % kind, _pack.bind(kind)), chest_origin, BODY_SCALE)
		if kind != Kind.GRENADE:
			var face := _copy("face %d" % kind, _face.bind(kind))
			_place(head, face, skull.center + Vector3(0, 0, -float(skull.radii.z) - 0.026), BODY_SCALE)
	var weapon := build_weapon(kind)
	weapon.name = "Carried"
	_settle(hand, weapon, hold_grenade if kind in [Kind.GRENADE, Kind.DRAGON] else hold_rocket, WEAPON_SCALE)
	if kind == Kind.SWAT:
		# The infected swings its gun freely. Suspend the shield from its
		# off-side shoulder so the plate cannot swing through the floor.
		var shield := weapon.get_node(^"SWAT/Shield") as Node3D
		weapon.set_meta(&"carried_shield", weakref(shield))
		var axes := UPRIGHT * Basis(Vector3.UP,0.20)
		_settle(chest, shield, Transform3D(axes, UPRIGHT * Vector3(middle.x + 0.15, -0.07, middle.z - front - 0.333)), BODY_SCALE)
	return weapon


# Place the separated plate flat under the carbine before the drop settles.
static func release_shield(weapon: Node3D) -> void:
	if not is_instance_valid(weapon) or not weapon.has_meta(&"carried_shield"):
		return
	var shield := (weapon.get_meta(&"carried_shield") as WeakRef).get_ref() as Node3D
	weapon.remove_meta(&"carried_shield")
	if is_instance_valid(shield):
		shield.reparent(weapon.get_node(^"SWAT"), false)
		shield.transform = SHIELD_AT_REST


const SHIELD_AT_REST := Transform3D(Basis(Vector3(0,0,-1), Vector3.UP, Vector3.RIGHT), Vector3(-0.29,0.025,0.14))


## The bonus weapon itself, as a carrier holds it and as it lies when dropped.
static func build_weapon(kind: int) -> Node3D:
	return _copy("weapon %d" % kind, _make_weapon.bind(kind))


## Builds every carried weapon once, while the run loads, so no carrier pays for it in a fight.
static func prewarm() -> void:
	for kind in ORDER:
		_copy("weapon %d" % kind, _make_weapon.bind(kind)).free()
		if kind not in [Kind.UZI, Kind.GRENADE]:
			_copy("webbing %d" % kind, _webbing.bind(kind)).free()
	for kind in [Kind.FLAME, Kind.DRAGON, Kind.SCOUT, Kind.SWAT, Kind.HMG, Kind.GRENADE]:
		_copy("pack %d" % kind, _pack.bind(kind)).free()
		if kind != Kind.GRENADE:
			_copy("face %d" % kind, _face.bind(kind)).free()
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


static func _helmet(skull: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "Helmet"
	var shell := SphereMesh.new()
	shell.radius = 0.128
	# A hemisphere's height is already measured from its visor to its crown.
	shell.height = 0.136
	shell.is_hemisphere = true
	shell.radial_segments = 28
	shell.rings = 10
	var dome := _mesh(root, shell, material(&"helmet"))
	var fitted := (skull + Vector3(0.024, 0.026, 0.026)) / 0.128
	dome.scale = fitted
	var rim := TorusMesh.new()
	rim.inner_radius = 0.118
	rim.outer_radius = 0.140
	rim.rings = 28
	rim.ring_segments = 8
	var brim := _mesh(root, rim, material(&"helmet"))
	brim.scale = Vector3(fitted.x * 0.97, 0.32, fitted.z * 0.97)
	# A band around the cover, the night-vision plate at the front and the chin strap.
	var band := TorusMesh.new()
	band.inner_radius = 0.112
	band.outer_radius = 0.124
	band.rings = 28
	band.ring_segments = 6
	var strap := _mesh(root, band, material(&"strap"))
	strap.position.y = fitted.y * 0.128 * 0.36
	strap.scale = Vector3(fitted.x * 0.985, 0.5, fitted.z * 0.985)
	_box(root, Vector3(0.0, fitted.y * 0.128 * 0.55, -fitted.z * 0.128 * 0.86), Vector3(0.05, 0.034, 0.012), material(&"metal"))
	for x in [-fitted.x * 0.128 * 0.86, fitted.x * 0.128 * 0.86]:
		var side := _box(root, Vector3(x, -0.045, 0.0), Vector3(0.012, 0.10, 0.018), material(&"strap"))
		side.rotation.z = signf(x) * 0.18
	return root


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


# A vest lofted over the measured chest: a padded shell with shoulder straps and, for the
# soldier, magazine pouches and plates; for the guard, reflective bands and a printed back.
static func _vest(torso: Dictionary, soldier: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "Vest"
	var cloth := material(&"plate" if soldier else &"guard")
	var center: Vector3 = torso.center
	var front: float = torso.front
	var back: float = torso.back
	_mesh(root, _loft(torso, 0, TORSO_HEIGHTS.size() - 1, 0.010, 0.032), cloth)
	var top: float = TORSO_HEIGHTS[-1]
	for x in [-0.08, 0.08]:
		var over := _box(root, Vector3(center.x + x, top + 0.045, center.z + (back - front) * 0.5), Vector3(0.05, 0.022, front + back + 0.05), cloth)
		over.rotation.z = signf(x) * -0.12
	if soldier:
		for x in [-0.068, 0.0, 0.068]:
			_box(root, Vector3(center.x + x, -0.25, center.z - front - 0.05), Vector3(0.058, 0.09, 0.036), material(&"pouch"))
		_box(root, Vector3(center.x, -0.12, center.z - front - 0.036), Vector3(0.20, 0.17, 0.014), cloth)
		_box(root, Vector3(center.x, -0.13, center.z + back + 0.036), Vector3(0.20, 0.2, 0.014), cloth)
	else:
		for band in [[1, 2], [3, 4]]:
			_mesh(root, _loft(torso, band[0], band[1], 0.034, 0.0365, 0.35), material(&"reflect"))
		var print := Label3D.new()
		print.text = "GÜVENLİK"
		print.font_size = 64
		print.pixel_size = 0.0011
		print.outline_size = 0
		print.modulate = Color("#f4e36b")
		print.double_sided = false
		print.position = Vector3(center.x, -0.07, center.z + back + 0.037)
		print.rotation.y = PI
		root.add_child(print)
	return root


# A shell `inner`..`outer` off the measured surface between two rings; `span` keeps only
# part of the height between them (for bands).
static func _loft(torso: Dictionary, first: int, last: int, inner: float, outer: float, span := 1.0) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	var center: Vector3 = torso.center
	var rings: Array = torso.rings
	var heights := []
	var radii := []
	for index in range(first, last + 1):
		heights.append(TORSO_HEIGHTS[index])
		radii.append(_smoothed(rings[index]))
	if span < 1.0:
		var mid: float = (heights[0] + heights[-1]) * 0.5
		var half: float = (heights[-1] - heights[0]) * 0.5 * span
		heights = [mid - half, mid + half]
		radii = [radii[0], radii[-1]]
	var columns := SECTORS + 1
	var layers := [outer, inner]
	for offset in layers:
		for level in heights.size():
			for s in columns:
				var angle := TAU * (s % SECTORS) / SECTORS + PI / SECTORS
				var r: float = radii[level][s % SECTORS] + offset
				tool.add_vertex(Vector3(center.x + cos(angle) * r, heights[level], center.z + sin(angle) * r))
	var inner_base := heights.size() * columns
	for base in [0, inner_base]:
		for level in heights.size() - 1:
			for s in SECTORS:
				var a: int = base + level * columns + s
				var b: int = a + columns
				for index in [a, a + 1, b, a + 1, b + 1, b]:
					tool.add_index(index)
	# Close the top and bottom edges between the two layers.
	for level in [0, heights.size() - 1]:
		for s in SECTORS:
			var o: int = level * columns + s
			var i: int = inner_base + o
			for index in [o, i, o + 1, o + 1, i, i + 1]:
				tool.add_index(index)
	tool.generate_normals()
	return tool.commit()


# Radii eased around the ring so one stray vertex does not dent the vest.
static func _smoothed(radii: PackedFloat32Array) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	var count := radii.size()
	for s in count:
		var before := radii[(s + count - 1) % count]
		var after := radii[(s + 1) % count]
		var peak := maxf(radii[s], maxf(before, after))
		result.append((radii[s] * 2.0 + peak * 2.0 + before + after) / 6.0)
	return result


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

static func _face(kind: int) -> Node3D:
	var kit := Trim.new()
	kit.box(0,-0.024,0,0.18,0.056,0.035,RUBBER)
	var glass := AMBER if kind in [Kind.FLAME,Kind.DRAGON] else (Color("#7ab651") if kind == Kind.SCOUT else BLUE)
	for side in [-1,1]:
		kit.box(side*0.043,-0.023,-0.019,0.07,0.038,0.009,LENS)
		kit.box(side*0.043,-0.013,-0.025,0.07,0.013,0.005,glass)
		if kind in [Kind.FLAME,Kind.DRAGON]:
			kit.barrel(side*0.055,-0.091,-0.018,0.058,0.062,GUN)
			kit.barrel(side*0.055,-0.091,-0.051,0.047,0.012,FIRE)
			kit.barrel(side*0.055,-0.091,-0.058,0.032,0.004,RUBBER)
		if kind == Kind.SCOUT:
			kit.barrel(side*0.038,0.04,-0.013,0.046,0.087,MOSS)
			kit.barrel(side*0.038,0.04,-0.058,0.031,0.006,glass)
	if kind in [Kind.FLAME,Kind.DRAGON]:
		kit.add(Vector3(0,-0.071,0),Vector3(0.127,0.133,0.096),RUBBER,Vector3.ZERO,2)
		kit.box(0,0.026,0.012,0.18,0.026,0.043,FIRE)
	return kit.finish("Visor")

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
		Kind.SCOUT:
			kit.box(0,-0.03,0.073,0.273,0.271,0.103,MOSS)
			kit.box(-0.105,0.183,0.066,0.009,0.414,0.009,GUN,-0.126)
			for j in 4:
				for i in 8:
					var s := sin(851.3*i+79.42*j)
					kit.box(-0.162+0.046*i+s*0.014,-0.13+j*0.082,0.136+j*0.01,0.065,0.14+0.038*s,0.022,KHAKI if s>0.27 else MOSS if s> -0.51 else Color("#2c3723"),s*0.56)
		Kind.SWAT:
			kit.box(0,0,0.063,0.309,0.335,0.08,GUN)
			for side in [-1,1]:
				kit.box(side*0.168,0.125,0,0.103,0.098,0.165,GUN,side*-0.35)
				kit.box(side*0.18,0.11,0,0.11,0.028,0.17,BLUE,side*-0.35)
				kit.box(side*0.064,0.017,0.11,0.156,0.049,0.018,BLUE,side*0.526)
			for y in [-0.122,0.115]:
				kit.box(0,y,0.11,0.298,0.024,0.018,GRAY)
		Kind.GRENADE:
			kit.box(0,0,0.096,0.33,0.357,0.138,KHAKI)
			for side in [-1,1]:
				kit.box(side*0.086,-0.073,0.155,0.156,0.144,0.089,MOSS)
				kit.box(side*0.086,0,0.103,0.028,0.36,0.201,GUN)
				kit.box(side*0.086,0.038,0.204,0.042,0.039,0.016,BRASS)
			for j in 4:
				kit.upright(-0.091+j*0.06,0.121,0.164,0.055,0.098,WINE)
				kit.upright(-0.091+j*0.06,0.174,0.164,0.05,0.024,AMBER)
	return kit.finish("Field pack")

static func _elite() -> Node3D:
	var kit := Trim.new()
	for side in [-1,1]:
		for step in 3:
			kit.box((0.171+0.03*step)*side,0.09-0.017*step,0,0.081,0.069,0.201,BRASS if step==0 else WINE,side*-0.45)
		kit.box(0.216*side,0.106,0,0.025,0.025,0.209,AMBER)
	return kit.finish("Elite pauldrons")

static func _webbing(kind: int) -> Node3D:
	var kit := Trim.new()
	var accent := GRAY
	match kind:
		Kind.FLAME, Kind.DRAGON: accent = FIRE
		Kind.SCOUT: accent = KHAKI
		Kind.HMG: accent = BRASS
		Kind.ROCKET: accent = AMBER
		Kind.M4A1, Kind.SWAT: accent = BLUE
	for side in [-1, 1]:
		kit.box(0.085*side,0.031,0.005,0.037,0.178,0.022,MOSS,-0.09*side)
		kit.box(0.087*side,0.062,-0.009,0.045,0.026,0.01,GUN)
	for j in 3:
		kit.box(0,-0.049+j*0.028,-0.008,0.17,0.015,0.011,Color("#3f412e"))
		kit.box(-0.068+j*0.068,-0.125,-0.016,0.059,0.037,0.032,MOSS)
		kit.box(-0.068+j*0.068,-0.144,-0.019,0.013,0.055,0.032,GUN)
	kit.box(0,0.052,-0.009,0.104,0.043,0.012,RUBBER)
	kit.box(0,0.052,-0.018,0.089,0.018,0.009,accent)
	return kit.finish("Webbing")

static func mark_elite(rig: Node3D) -> void:
	if not is_instance_valid(rig): return
	var chest := attach(rig.get("skeleton"), "Spine2")
	if chest == null or chest.has_node(^"Elite pauldrons"): return
	var torso: Dictionary = fit(rig).chest
	var center: Vector3 = torso.center
	_place(chest, _copy("elite", _elite), center + Vector3(0,0,0.022), BODY_SCALE)

