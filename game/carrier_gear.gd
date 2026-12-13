extends RefCounted
## Turned soldiers and security guards carry the bonus weapons. Their kit is built in code
## and hung on the zombie skeleton: a combat helmet and plate carrier with a spare rocket for
## the soldier, a cap and a reflective vest with grenades for the guard, and the weapon itself
## in the right hand.

const RPG7 := preload("res://game/rpg7.gd")
const Grenade := preload("res://game/grenade.gd")
const HeavyWeapons := preload("res://game/heavy_weapons.gd")

enum Kind { NONE, ROCKET, GRENADE, M4A1, UZI, HMG }

const NAMES := ["", "ASKER · RPG-7", "GÜVENLİK · EL BOMBASI", "ASKER · M4A1 + T40", "GÜVENLİK · ÇİFT UZİ", "ASKER · AĞIR MAKİNELİ"]
const COLORS := [Color.WHITE, Color("#f2b04e"), Color("#d9e04a"), Color("#7fd0ff"), Color("#ff8a5c"), Color("#c58cff")]
const ARRIVALS := ["", "Dönüşmüş asker yaklaşıyor · RPG-7", "Dönüşmüş güvenlik görevlisi · el bombası",
	"Dönüşmüş asker yaklaşıyor · M4A1 + T40", "Dönüşmüş güvenlik görevlisi · çift Uzi", "Dönüşmüş asker yaklaşıyor · ağır makineli"]
const DROP_TAGS := ["", "", "", "M4A1 + T40", "ÇİFT UZİ", "AĞIR MAKİNELİ  ·  100"]
const DROP_NOTES := ["", "RPG-7 düştü · üstünden geçip al", "El bombaları düştü · üstünden geçip al",
	"M4A1 düştü · üstünden geçip al", "Çift Uzi düştü · üstünden geçip al", "Ağır makineli düştü · üstünden geçip al"]
const TAKE_NOTES := ["", "", "", "M4A1 alındı · sağ tık T40 bombaatar", "Çift Uzi alındı · iki elde", "Ağır makineli alındı · 100 mermi, ağır adım"]
## Carriers come in this order, one in every CARRIER_EVERY infected.
const ORDER := [Kind.M4A1, Kind.ROCKET, Kind.UZI, Kind.GRENADE, Kind.HMG]
## Where each rifle-slot gun's pistol grip is in its muzzle frame; the carried gun is shifted so the
## grip lands where the RPG-7's does, and is held the same way.
const GRIPS := {Kind.M4A1: Vector3(0.0, -0.10, 0.60), Kind.HMG: Vector3(0.0, -0.105, 0.712), Kind.UZI: Vector3(0.0, -0.0596, 0.156)}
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
	var soldier := kind in [Kind.ROCKET, Kind.M4A1, Kind.HMG]
	var style := int(rig.get("body_type"))
	if soldier:
		_place(head, _copy("helmet %d" % style, _helmet.bind(skull.radii)), skull.center, BODY_SCALE)
		_place(chest, _copy("soldier vest %d" % style, _vest.bind(torso, true)), Vector3.ZERO, BODY_SCALE)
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
	var weapon := build_weapon(kind)
	weapon.name = "Carried"
	_settle(hand, weapon, hold_grenade if kind == Kind.GRENADE else hold_rocket, WEAPON_SCALE)
	return weapon


## The bonus weapon itself, as a carrier holds it and as it lies when dropped.
static func build_weapon(kind: int) -> Node3D:
	return _copy("weapon %d" % kind, _make_weapon.bind(kind))


## Builds every carried weapon once, while the run loads, so no carrier pays for it in a fight.
static func prewarm() -> void:
	for kind in ORDER:
		_copy("weapon %d" % kind, _make_weapon.bind(kind)).free()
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
	var holder := Node3D.new()
	var gun: Node3D = HeavyWeapons.m4a1() if kind == Kind.M4A1 else (HeavyWeapons.heavy_mg() if kind == Kind.HMG else HeavyWeapons.uzi())
	gun.position = RPG_GRIP - GRIPS[kind]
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
	shell.height = 0.256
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
