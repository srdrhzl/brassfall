extends Node3D

signal casing_contact(at: Vector3, rifle: bool, strength: float)

const FLOOR_LAYER := 1 << 16
const FLOOR_HEIGHT := preload("res://game/ground_plane.gd").CASING
const RIFLE_LIMIT := 72
const SHOTGUN_LIMIT := 24
const TILE_SIZE := 2.0
var archive := preload("res://game/static_remains.gd").new()
const MAX_AWAKE_TIME := 3.4
# Above this many simulated casings, the oldest ones already on the floor roll out quickly
# and freeze, so sustained fire keeps the physics step bounded.
const AWAKE_LIMIT := 20
const HURRIED_AWAKE_TIME := 1.1
const SIDES := 12

class Casing:
	var body: RigidBody3D
	var shadow: MeshInstance3D
	var age := 0.0
	var contact_age := -1.0
	var downward_speed := 0.0
	var hurried := false
	var rifle := true
	var in_snow := false

var settled := {}
var active: Array[Casing] = []
var random := RandomNumberGenerator.new()
var rifle_pool: Array[Casing] = []
var shotgun_pool: Array[Casing] = []
var rifle_mesh: ArrayMesh
var shotgun_mesh: ArrayMesh
var rifle_shape: ConvexPolygonShape3D
var shotgun_shape: ConvexPolygonShape3D
var shadow_mesh: PlaneMesh
var brass_physics: PhysicsMaterial
var hull_physics: PhysicsMaterial
var floor_clearance: Callable
var _snow_plane: Callable
const SNOW_EDGE := preload("res://game/frost_cliffs.gd").BANK_EDGE
var _falling: Array[Dictionary] = []
var _rails := PackedVector3Array()
var _slabs: Array[CollisionShape3D] = []
const DECK_DEPTH := .48


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_rails.append_array(PackedVector3Array([a,b,c,a,c,d]))


func _slab(shape: Shape3D, center: Vector3, yaw := 0.0) -> void:
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.rotation.y = yaw
	collider.position = center + Vector3.UP * (FLOOR_HEIGHT - DECK_DEPTH*.5)
	_slabs.append(collider)


# Use only the walk and inner stone faces. Above the parapet a case
# can clear the edge, and there is no horizontal plane under the drop.
func rampart(width: float, span: float, tops: PackedFloat32Array, lower_ground := Callable()) -> void:
	_snow_plane = lower_ground
	var rows := tops.size() >> 1
	assert(rows > 0)
	# A solid slab catches short, low rebounds even at triangle seams.
	var stone := BoxShape3D.new()
	stone.size = Vector3(2.*span, DECK_DEPTH, 2.*width)
	_slab(stone, Vector3.ZERO)
	for side in 2:
		var z := width if side == 1 else -width
		for k in int(2. * span):
			var start := Vector3(k-span,FLOOR_HEIGHT,z)
			var end := start + Vector3.RIGHT
			var height := Vector3.UP * (tops[side*rows + k%rows]-FLOOR_HEIGHT)
			_quad(start,end,end+height,start+height)


func ring(inner: float, outer: float) -> void:
	# The tower is enclosed on the inside, with a low railing outside.
	var base := Vector3.UP * FLOOR_HEIGHT
	# Reuse one solid wedge at all angles. Its top and the railing use
	# identical endpoints, leaving the outside drop and the central void open.
	const N := 96
	var mid := (inner + outer) * .5
	var wedge := ConvexPolygonShape3D.new()
	var vertices := PackedVector3Array()
	for radius: float in [inner,outer]:
		for sign_z: float in [-1.,1.]:
			var pos := Vector3(radius*cos(PI/N)-mid, DECK_DEPTH*.5, sign_z*radius*sin(PI/N))
			vertices.append(pos)
			vertices.append(pos-Vector3.UP*DECK_DEPTH)
	wedge.margin = .001
	wedge.points = vertices
	for i in N:
		var yaw := TAU * (i+.5) / N
		_slab(wedge, Vector3.RIGHT.rotated(Vector3.UP,yaw)*mid, yaw)
		var r := Vector3.RIGHT.rotated(Vector3.UP, TAU*i/N)
		var s := Vector3.RIGHT.rotated(Vector3.UP, TAU*((i+1)%N)/N)
		var a := base + r*inner
		var b := base + r*outer
		var c := base + s*outer
		var d := base + s*inner
		_quad(a,d,d+Vector3.UP*9.,a+Vector3.UP*9.)
		_quad(b,c,c+Vector3.UP*.96,b+Vector3.UP*.96)


func _ready() -> void:
	add_child(archive)
	random.randomize()
	# Keep casing geometry out of character and projectile collision layers.
	var floor := StaticBody3D.new()
	floor.name = "Casing Floor"
	floor.collision_layer = FLOOR_LAYER
	floor.collision_mask = 0
	var collider := CollisionShape3D.new()
	if _slabs.is_empty():
		var boundary := WorldBoundaryShape3D.new()
		boundary.plane = Plane(Vector3.UP, FLOOR_HEIGHT)
		collider.shape = boundary
	else:
		for slab in _slabs:
			floor.add_child(slab)
		_slabs.clear()
		var masonry := ConcavePolygonShape3D.new()
		masonry.backface_collision = true
		masonry.set_faces(_rails)
		collider.shape = masonry
		_rails.clear()
	floor.add_child(collider)
	add_child(floor)

	brass_physics = _physics_material(0.48, 0.44)
	hull_physics = _physics_material(0.42, 0.63)
	_build_models()
	_build_shadow()


func eject(port: Transform3D, rifle: bool, carrier_velocity: Vector3) -> void:
	var slot := _acquire(rifle)
	var body := slot.body
	var mount := port.basis.orthonormalized()
	var rotation := Quaternion.from_euler(Vector3(
		random.randf_range(-1.15, -0.62), random.randf_range(-0.48, 0.48), random.randf_range(-0.74, 0.74)))
	body.global_transform = Transform3D(mount * Basis(rotation), port.origin)
	body.show()
	body.freeze = false
	body.sleeping = false
	body.linear_velocity = (mount.x * random.randf_range(2.3, 3.2)
		+ Vector3.UP * random.randf_range(1.35, 2.15)
		+ mount.z * random.randf_range(-0.22, 0.88)
		+ carrier_velocity * 0.72)
	body.angular_velocity = mount * Vector3(
		random.randf_range(16.0, 33.0), random.randf_range(-20.0, 20.0), random.randf_range(-25.0, 25.0))
	slot.age = 0.0
	slot.contact_age = -1.0
	slot.downward_speed = 0.0
	slot.in_snow = false
	_restore_motion(slot)
	body.continuous_cd = true
	_update_shadow(slot)
	# The same pool slot may have been several metres below the deck.
	body.reset_physics_interpolation()
	slot.shadow.reset_physics_interpolation()


func _acquire(rifle: bool) -> Casing:
	var pool := rifle_pool if rifle else shotgun_pool
	var limit := RIFLE_LIMIT if rifle else SHOTGUN_LIMIT
	if pool.size()>=limit:
		# Keep an in-flight casing until impact whenever a resting one can be reused.
		if _snow_plane.is_valid() and not pool[0].body.freeze:
			for other in pool:
				if other.body.freeze:
					pool.erase(other)
					pool.push_front(other)
					break
		var recycled: Casing = pool.pop_front()
		pool.append(recycled)
		var pose := recycled.body.global_transform
		var cell := Vector2i(floori(pose.origin.x),floori(pose.origin.z))
		var resting: bool = settled.has(cell) and settled[cell].has(recycled)
		if resting:
			settled[cell].erase(recycled)
			if settled[cell].is_empty(): settled.erase(cell)
		if resting and recycled.in_snow and recycled.body.visible:
			_archive_snow(pose, recycled.shadow.global_transform, rifle)
		elif _snow_plane.is_valid() and not resting and recycled.body.visible and absf(pose.origin.z) > SNOW_EDGE:
			# A burst can exhaust the pool while the previous salvo is still
			# falling. Finish the drop visually instead of stealing it midair.
			_keep_falling(recycled)
		elif not floor_clearance.is_valid() or (resting and recycled.body.visible and floor_clearance.call(pose.origin) >= 0.):
			if not floor_clearance.is_valid():
				pose.origin.y = FLOOR_HEIGHT+0.017
			archive.stamp("rifle" if rifle else "shell",rifle_mesh if rifle else shotgun_mesh,pose,64,TILE_SIZE,true)
		if not active.has(recycled): active.append(recycled)
		return recycled
	var slot := Casing.new()
	slot.rifle = rifle
	var body := RigidBody3D.new()
	body.name = "Brass Casing" if rifle else "Shotgun Hull"
	body.collision_layer = 0
	body.collision_mask = FLOOR_LAYER
	body.freeze = true
	body.continuous_cd = true
	body.contact_monitor = true
	body.max_contacts_reported = 2
	body.mass = 0.05 if rifle else 0.085
	body.linear_damp = 0.2
	body.angular_damp = 1.3 if rifle else 1.8
	body.physics_material_override = brass_physics if rifle else hull_physics
	var collider := CollisionShape3D.new()
	collider.shape = rifle_shape if rifle else shotgun_shape
	body.add_child(collider)
	var model := MeshInstance3D.new()
	model.mesh = rifle_mesh if rifle else shotgun_mesh
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(model)
	add_child(body)
	slot.body = body
	body.body_entered.connect(_on_floor_contact.bind(slot, rifle))
	var shadow := MeshInstance3D.new()
	shadow.mesh = shadow_mesh
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.scale = Vector3(0.83, 1.0, 0.83) if rifle else Vector3.ONE
	add_child(shadow)
	slot.shadow = shadow
	pool.append(slot)
	active.append(slot)
	return slot


func _physics_process(delta: float) -> void:
	if not _falling.is_empty():
		_advance_falling(delta)
	var excess := active.size() - AWAKE_LIMIT
	for slot in active:
		if excess <= 0:
			break
		if slot.hurried or slot.contact_age < 0.0 or slot.age < 0.6:
			continue
		slot.hurried = true
		slot.body.linear_damp = 3.5
		slot.body.angular_damp = 5.0
		excess -= 1
	for i in range(active.size()-1, -1, -1):
		var slot := active[i]
		slot.age += delta
		var body := slot.body
		if _snow_plane.is_valid() and body.global_position.y < FLOOR_HEIGHT-.05:
			if _fall_into_snow(slot):
				_settle(i,slot)
				continue
		if floor_clearance.is_valid() and body.global_position.y < (-24. if _snow_plane.is_valid() else FLOOR_HEIGHT-5.0):
			_discard(i,slot)
			continue
		_update_shadow(slot)
		slot.downward_speed = maxf(slot.downward_speed, -body.linear_velocity.y)
		var awake_time := HURRIED_AWAKE_TIME if slot.hurried else MAX_AWAKE_TIME
		if body.sleeping or (slot.age >= awake_time and body.get_contact_count() > 0 and body.linear_velocity.length_squared() < 0.12):
			if floor_clearance.is_valid() and not _supported(body.global_position):
				_discard(i,slot)
				continue
			_settle(i,slot)


func _settle(index: int, slot: Casing) -> void:
	slot.body.freeze = true
	active.remove_at(index)
	var at := slot.body.global_position
	var cell := Vector2i(floori(at.x),floori(at.z))
	if not settled.has(cell):
		settled[cell] = []
	settled[cell].append(slot)


func _archive_snow(pose: Transform3D, shade: Transform3D, rifle: bool) -> void:
	# The lower bank is a separate stratum. Its world transform and contact
	# shadow stay together, outside the scuff grid of the playable deck.
	var key := "drift_brass" if rifle else "drift_hull"
	archive.stamp(key, rifle_mesh if rifle else shotgun_mesh, pose, 64, TILE_SIZE, true)
	archive.stamp(key+"_shadow", shadow_mesh, shade, 64, TILE_SIZE)


func _fall_into_snow(slot: Casing) -> bool:
	# A low-speed roll can leave the rail almost vertically. The outer
	# masonry flares out to the lip of the drift. Guide it clear of the
	# wall while it falls, even when the player is running against ejection.
	var body := slot.body
	var at := body.global_position
	var side := signf(at.z)
	if absf(at.z) < SNOW_EDGE + .25:
		if side * body.linear_velocity.z < 1.65:
			body.linear_velocity.z = side * 1.65
		if absf(at.z) < SNOW_EDGE:
			return false
	var plane: Plane = _snow_plane.call(at)
	if plane.normal.y <= .0:
		return false
	if plane.distance_to(at) > (.023 if slot.rifle else .035):
		return false
	# A fast case can cross an entire diameter in one simulation tick.
	# Resolve the crossing against the rendered triangle, never a global Y.
	var pose := _snow_pose(body.global_transform,plane,slot.rifle)
	var contact := pose.origin
	contact.y -= plane.distance_to(contact)/plane.normal.y
	body.freeze = true
	body.global_transform = pose
	slot.in_snow = true
	slot.contact_age = slot.age
	_shadow_on_snow(slot,contact,plane.normal,0.)
	casing_contact.emit(contact,slot.rifle,clampf(slot.downward_speed/11.,.12,1.))
	return true


func _snow_pose(pose: Transform3D, plane: Plane, rifle: bool) -> Transform3D:
	var at := pose.origin
	var up := plane.normal
	var radius := .023 if rifle else .035
	at.y -= (plane.distance_to(at)-radius)/up.y
	var axis := pose.basis.y.slide(up)
	if axis.length_squared() < .0001:
		axis = Vector3.RIGHT.slide(up)
	axis = axis.normalized()
	# At a crease prefer the nearest tangent that leaves both ends clear.
	var half_length := .087 if rifle else .111
	var best := axis
	var clearance := -INF
	for turn in [0.,.4,-.4,.79,-.79,1.18,-1.18,1.57]:
		var tangent := axis.rotated(up,turn)
		var a := at + tangent*half_length
		var b := at - tangent*half_length
		var left: Plane = _snow_plane.call(a)
		var right: Plane = _snow_plane.call(b)
		var room := minf(left.distance_to(a),right.distance_to(b))
		if room > clearance:
			best = tangent
			clearance = room
			if room >= radius-.006: break
	return Transform3D(Basis(best.cross(up),best,up),at)


func _keep_falling(slot: Casing) -> void:
	if _falling.size() >= RIFLE_LIMIT + SHOTGUN_LIMIT: return
	var model := MeshInstance3D.new()
	model.mesh = rifle_mesh if slot.rifle else shotgun_mesh
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(model)
	model.global_transform = slot.body.global_transform
	model.reset_physics_interpolation()
	_falling.append({"model":model,"vel":slot.body.linear_velocity,"spin":slot.body.angular_velocity,"rifle":slot.rifle})


func _advance_falling(dt: float) -> void:
	# Overflow drops are already outside the masonry, so they need no
	# rigid body, collision monitor or further contact with the walkway.
	for i in range(_falling.size()-1,-1,-1):
		var drop := _falling[i]
		var node: MeshInstance3D = drop.model
		var v: Vector3 = drop.vel
		var spin: Vector3 = drop.spin
		v.y -= 9.8*dt
		drop.vel = v*maxf(0.,1.-.3*dt)
		drop.spin = spin*maxf(0.,1.-1.4*dt)
		node.global_position += v*dt
		if spin.length_squared() > .0001:
			node.global_basis = node.global_basis.rotated(spin.normalized(),spin.length()*dt)
		var plane: Plane = _snow_plane.call(node.global_position)
		if plane.normal.y > 0. and plane.distance_to(node.global_position) <= (.023 if drop.rifle else .035):
			var pose := _snow_pose(node.global_transform,plane,drop.rifle)
			var contact := pose.origin
			contact.y -= plane.distance_to(contact)/plane.normal.y
			_archive_snow(pose,_shade_pose(contact,plane.normal,drop.rifle),drop.rifle)
			casing_contact.emit(contact,drop.rifle,clampf(-v.y/11.,.12,1.))
		elif node.global_position.y > -24.:
			continue
		node.queue_free()
		_falling.remove_at(i)


func _shade_pose(point: Vector3, up: Vector3, rifle: bool) -> Transform3D:
	var x := Vector3.RIGHT.slide(up).normalized()
	var scale := .83 if rifle else 1.
	return Transform3D(Basis(x*scale,up,x.cross(up)*scale),point+up*.003)


func _shadow_on_snow(slot: Casing, point: Vector3, up: Vector3, height: float) -> void:
	slot.shadow.global_transform = _shade_pose(point,up,slot.rifle)
	slot.shadow.set_instance_shader_parameter(&"opacity", lerpf(.49,.025,clampf(height*.74,0.,1.)))
	slot.shadow.show()


func _supported(at: Vector3) -> bool:
	return absf(at.y-FLOOR_HEIGHT) <= .15 and floor_clearance.call(at) >= 0.


func _discard(index: int, slot: Casing) -> void:
	active.remove_at(index)
	slot.body.freeze = true
	slot.body.hide()
	slot.shadow.hide()


func step_on(at: Vector3, heading: Vector3) -> void:
	if not archive.tiles.is_empty():
		archive.scuff("rifle",at,heading,TILE_SIZE,floor_clearance)
		archive.scuff("shell",at,heading,TILE_SIZE,floor_clearance)
	var cell := Vector2i(floori(at.x), floori(at.z))
	for x in range(-1, 2):
		for z in range(-1, 2):
			var key := cell + Vector2i(x,z)
			if not settled.has(key):
				continue
			var pile: Array = settled[key]
			for i in range(pile.size()-1, -1, -1):
				var slot: Casing = pile[i]
				if slot.in_snow:
					continue
				var offset := (slot.body.global_position-at).slide(Vector3.UP)
				if offset.length_squared() > 0.32 * 0.32:
					continue
				pile.remove_at(i)
				slot.age = 0.0
				slot.contact_age = -1.0
				slot.downward_speed = 0.0
				_restore_motion(slot)
				slot.body.freeze = false
				slot.body.sleeping = false
				slot.body.linear_velocity = heading * 0.65 + offset * 3.0 + Vector3.UP * 0.52
				slot.body.angular_velocity = Vector3(3, 2, -2)
				active.append(slot)
			if pile.is_empty():
				settled.erase(key)

func _restore_motion(slot: Casing) -> void:
	slot.hurried = false
	slot.body.linear_damp = 0.2
	slot.body.angular_damp = 1.3 if slot.rifle else 1.8


func _on_floor_contact(_floor: Node, slot: Casing, rifle: bool) -> void:
	if slot.body.freeze:
		return
	# Railing strikes are not landings. Keep swept collision on for the fall.
	if floor_clearance.is_valid() and not _supported(slot.body.global_position):
		return
	# The thick solid floor now catches short rebounds without a second sweep.
	slot.body.continuous_cd = false
	var downward_speed := slot.downward_speed
	slot.downward_speed = 0.0
	# The first ground contact starts a single material-specific sound.
	# A genuine new toss or foot scuff resets contact_age.
	if slot.contact_age >= 0.0:
		return
	slot.contact_age = slot.age
	var strength := clampf(downward_speed / 6.5, 0.12, 1.0)
	var at := slot.body.global_position
	at.y = FLOOR_HEIGHT
	casing_contact.emit(at, rifle, strength)


func _update_shadow(slot: Casing) -> void:
	var at := slot.body.global_position
	if _snow_plane.is_valid() and at.y < FLOOR_HEIGHT-.05:
		var ground: Plane = _snow_plane.call(at)
		if ground.normal.y > 0. and ground.distance_to(at) < 1.35:
			_shadow_on_snow(slot,ground.project(at),ground.normal,ground.distance_to(at))
		else:
			slot.shadow.hide()
		return
	var height := maxf(0.0, at.y - FLOOR_HEIGHT)
	var projected := Vector3(at.x + height * 0.14, FLOOR_HEIGHT, at.z + height * 0.10)
	if floor_clearance.is_valid() and (at.y < FLOOR_HEIGHT-.01 or floor_clearance.call(at) < 0. or floor_clearance.call(projected) < .15):
		slot.shadow.hide()
		return
	if not slot.shadow.visible: slot.shadow.show()
	if _snow_plane.is_valid() and slot.age == 0.:
		slot.shadow.basis = Basis.IDENTITY.scaled(Vector3(.83,1.,.83) if slot.rifle else Vector3.ONE)
	slot.shadow.global_position = projected
	slot.shadow.set_instance_shader_parameter(&"opacity", lerpf(0.51, 0.06, clampf(height * 0.85, 0.0, 1.0)))


func _build_models() -> void:
	# Each pair is radius and axial height. The throat and primer have their own
	# contours so a rotating case reads differently from either end.
	var brass := Color("#e9aa52")
	var gilt := Color("#ffd784")
	var dark := Color("#704323")
	var rifle_profile := PackedVector2Array([
		Vector2(0.0, -0.085), Vector2(0.008, -0.085), Vector2(0.010, -0.087),
		Vector2(0.021, -0.087), Vector2(0.024, -0.084), Vector2(0.024, -0.077),
		Vector2(0.020, -0.073), Vector2(0.020, -0.065), Vector2(0.023, -0.061),
		Vector2(0.022, 0.038), Vector2(0.015, 0.053), Vector2(0.014, 0.086),
		Vector2(0.012, 0.087), Vector2(0.010, 0.084), Vector2(0.010, 0.056), Vector2(0.0, 0.056),
	])
	var rifle_bands := PackedColorArray([
		Color("#d99a69"), dark, brass, gilt, brass, dark, dark, gilt, brass,
		gilt, brass, gilt, gilt, dark, Color("#392419"),
	])
	var red := Color("#c34e35")
	var bright_red := Color("#df6b4a")
	var shotgun_profile := PackedVector2Array([
		Vector2(0.0, -0.108), Vector2(0.010, -0.108), Vector2(0.013, -0.111),
		Vector2(0.034, -0.111), Vector2(0.037, -0.107), Vector2(0.037, -0.095),
		Vector2(0.033, -0.091), Vector2(0.033, -0.055), Vector2(0.032, -0.051),
		Vector2(0.032, 0.094), Vector2(0.029, 0.107), Vector2(0.024, 0.103),
		Vector2(0.024, 0.074), Vector2(0.0, 0.074),
	])
	var shotgun_bands := PackedColorArray([
		Color("#e8b784"), dark, brass, gilt, brass, gilt, brass, gilt, red,
		bright_red, bright_red, Color("#763527"), Color("#4f2b21"),
	])
	rifle_mesh = _lathe(rifle_profile, rifle_bands, 0.50, 0.32)
	shotgun_mesh = _lathe(shotgun_profile, shotgun_bands, 0.20, 0.49)
	rifle_shape = _hull(rifle_profile)
	shotgun_shape = _hull(shotgun_profile)


func _lathe(profile: PackedVector2Array, bands: PackedColorArray, metal: float, roughness: float) -> ArrayMesh:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.metallic = metal
	material.roughness = roughness
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_material(material)
	for ring in range(profile.size() - 1):
		var start := profile[ring]
		var finish := profile[ring + 1]
		for side in SIDES:
			var first := TAU * float(side) / SIDES
			var second := TAU * float(side + 1) / SIDES
			var color := bands[ring].darkened(0.07 * (side % 2))
			mesh.set_color(color)
			_ring_vertex(mesh, start, finish - start, first)
			_ring_vertex(mesh, start, finish - start, second)
			_ring_vertex(mesh, finish, finish - start, first)
			_ring_vertex(mesh, start, finish - start, second)
			_ring_vertex(mesh, finish, finish - start, second)
			_ring_vertex(mesh, finish, finish - start, first)
	return mesh.commit()


func _ring_vertex(mesh: SurfaceTool, ring: Vector2, slope: Vector2, angle: float) -> void:
	var radial := Vector3(cos(angle), 0.0, sin(angle))
	mesh.set_normal((radial * slope.y - Vector3.UP * slope.x).normalized())
	mesh.add_vertex(radial * ring.x + Vector3.UP * ring.y)


func _hull(profile: PackedVector2Array) -> ConvexPolygonShape3D:
	var points := PackedVector3Array()
	for ring in profile:
		for side in SIDES:
			var angle := TAU * float(side) / SIDES
			points.append(Vector3(cos(angle) * ring.x, ring.y, sin(angle) * ring.x))
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	return hull


func _physics_material(bounce: float, friction: float) -> PhysicsMaterial:
	var material := PhysicsMaterial.new()
	material.bounce = bounce
	material.friction = friction
	return material


func _build_shadow() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
instance uniform float opacity = 0.5;

void fragment() {
	ALBEDO = vec3(0.08, 0.05, 0.03);
	ALPHA = opacity * (1.0 - smoothstep(0.05, 0.49, distance(UV, vec2(0.5))));
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	shadow_mesh = PlaneMesh.new()
	shadow_mesh.size = Vector2(0.30, 0.30)
	shadow_mesh.material = material
