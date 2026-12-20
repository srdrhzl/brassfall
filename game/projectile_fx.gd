extends Node3D

const Assets = preload("res://game/asset_io.gd")
const SurfaceFX := preload("res://game/impact26.gd")
var impacts := SurfaceFX.new()


signal floor_splash(at: Vector3)

const GROUND_SHADER := preload("res://game/blood_ground.gdshader")
const MAX_DROPLETS := 2160
const MAX_STAINS := 512
const FLOOR_Y := preload("res://game/ground_plane.gd").STAIN
const GRAVITY := 16.8
const SPLASH_COOLDOWN := 0.09
const FALL_ACCELERATION := Vector3.DOWN * GRAVITY
const DROP_LIFETIME := 2.3
const DROP_RESERVE := MAX_DROPLETS * 4
const CLOCK_PERIOD := 4.0 # Larger than the entire flight. Keeps shader time precise.
# The original mesh, axis ratios, lighting and roughness are unchanged. The
# mesh instance stores the birth position and uniform radius. INSTANCE_CUSTOM
# stores the initial velocity and simulation time, independent of wall time.
const DROP_MOTION := """
shader_type spatial;
uniform float clock_s = 0.0;
uniform float gravity = 16.8;
uniform float period_s = 4.0;

void vertex() {
	float age = clock_s - INSTANCE_CUSTOM.w;
	if (age < -0.1) age += period_s;
	age = max(0.0, age);
	vec3 velocity = INSTANCE_CUSTOM.xyz;
	vec3 offset = velocity * age - vec3(0.0, 0.5 * gravity * age * age, 0.0);
	velocity.y -= gravity * age;
	float speed = length(velocity);
	vec3 back = speed > 0.00001 ? -velocity / speed : vec3(0., 0., 1.);
	vec3 up = abs(back.y) >= 0.973 ? vec3(0., 0., -1.) : vec3(0., 1., 0.);
	vec3 right = normalize(cross(up, back));
	mat3 axes = mat3(right, cross(back, right), back);
	vec3 shape = vec3(0.46, 0.42, 0.74 + min(0.52, speed * 0.065));
	float scale = max(0.000001, length(MODEL_MATRIX[0].xyz));
	VERTEX = axes * (VERTEX * shape) + offset / scale;
	NORMAL = axes * normalize(NORMAL / shape);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.57;
	SPECULAR = 0.5;
}
"""
const TRACER_PRESET := "res://addons/pd_gun_vfx/effects/Tracer_Yellow_PSX.tscn"
const TRACER_TINT := Color(1.0, 0.85, 0.4, 0.49)
const STREAK_SHADER := preload("res://game/tracer.gdshader")
const TRACER_FADE := 0.085


class Tracer extends Node3D:
	var streak: MeshInstance3D
	var view: Camera3D
	var width: float
	# The run hands over segments at physics ticks; the tracer draws them every frame, blending
	# between the last two ticks itself, so its start can sit exactly on the barrel tip (posed
	# every frame) while the muzzle flash rides it.
	var head_before: Vector3
	var head_now: Vector3
	var tail_before: Vector3
	var tail_now: Vector3
	var tick := -1
	var anchor: Node3D
	var anchor_left := 0.0
	var max_tail := INF
	var style := 0

	func draw_segment(tail: Vector3, head: Vector3) -> void:
		var now := Engine.get_physics_frames()
		if tick < 0:
			head_before = head
			tail_before = tail
		elif tick != now:
			head_before = head_now
			tail_before = tail_now
		head_now = head
		tail_now = tail
		tick = now
		_paint()

	func _process(delta: float) -> void:
		if tick < 0:
			return
		anchor_left -= delta
		_paint()

	func _paint() -> void:
		var blend := Engine.get_physics_interpolation_fraction() if Engine.get_physics_frames() == tick else 1.0
		var head := head_before.lerp(head_now, blend)
		var tail := tail_before.lerp(tail_now, blend)
		if anchor_left > 0.0 and is_instance_valid(anchor):
			tail = head.move_toward(anchor.global_position, max_tail)
		var length := tail.distance_to(head)
		global_position = head
		streak.visible = length > 0.01
		if streak.visible:
			_draw_streak(tail, head, length)

	func _draw_streak(tail: Vector3, head: Vector3, length: float) -> void:
		# The bright end of XG_Streak is at the top of the quad.
		var axis := (head - tail) / length
		var view_normal := view.global_basis.z if is_instance_valid(view) else Vector3.BACK
		var lateral := axis.cross(view_normal)
		if lateral.length_squared() < 0.0001:
			var across := view.global_basis.x if is_instance_valid(view) else Vector3.RIGHT
			lateral = across.slide(axis)
		lateral = lateral.normalized()
		var visible_width := width
		if is_instance_valid(view):
			var p := view.unproject_position(head)
			var pixels_per_unit := p.distance_to(view.unproject_position(head + lateral))
			visible_width = width / maxf(1.0, pixels_per_unit)
		var basis := Basis(lateral * visible_width, axis * length, lateral.cross(axis))
		streak.global_transform = Transform3D(basis, (tail + head) * 0.5)


class Droplet:
	var position: Vector3
	var velocity: Vector3
	var radius: float
	var color: Color
	var born: float
	var landing: float
	var gpu_slot: int
	var leaves_stain: bool
	var feeds_pool := false
	var primary: bool


var random := RandomNumberGenerator.new()
var bead := SphereMesh.new()
var streak_quad := QuadMesh.new()
var streak_material: ShaderMaterial
var camera: Camera3D
var ground_surface: StringName = &"earth"
var surface_at: Callable
# Optional horizontal distance to the nearest side of an elevated floor.
# Negative means there is no ground here at the stain height.
var floor_clearance: Callable
var droplets: Array[Droplet] = []
var droplet_batch: MultiMesh
var drop_material := ShaderMaterial.new()
var flight_clock := 0.0
var changed_slots := PackedInt32Array()
var spray_tint := Color("#932036").srgb_to_linear()
var wound_tint := Color("#85182a").srgb_to_linear()
var splash_tint := Color("#891c28").srgb_to_linear()
var wet_cells := {}
var water_clouds: Array[MeshInstance3D] = []
var water_mesh: PlaneMesh
var pools := {}
var pool_tiles := {}
var stain_material: Material
var stain_tiles := {}
var stain_batch: MultiMesh
var pellet_material := ShaderMaterial.new()
const BLOOD_DIR := "res://game/art/vefects_blood/"
var spray_mesh := QuadMesh.new()
var sprays: Array[MeshInstance3D] = []
var spray_slot := 0
var floor_audio_delay := 0.0


func _ready() -> void:
	_manual_draw=DisplayServer.get_name()=="headless"
	random.randomize()
	bead.radial_segments = 8
	bead.rings = 4
	streak_quad.size = Vector2.ONE
	streak_material = _create_streak_material()
	pellet_material.shader = preload("res://game/pellet_trace.gdshader")
	var motion := Shader.new()
	motion.code = DROP_MOTION
	drop_material.shader = motion
	drop_material.set_shader_parameter("gravity", GRAVITY)
	drop_material.set_shader_parameter("period_s", CLOCK_PERIOD)
	# Simulation-clock motion replaces per-instance CPU interpolation. Recycled
	# slots must never interpolate between two unrelated launch positions.
	droplet_batch = _create_batch(bead, drop_material, MAX_DROPLETS, true, "Blood Droplets", true)
	# Allocate the normal burst reserve once during level warm-up. This is
	# not an emission limit; unusually large salvos still grow the reserve.
	for i in MAX_DROPLETS:
		free_drops.append(Droplet.new())
	var ground := PlaneMesh.new()
	ground.size = Vector2(2.0, 2.0)
	var wet := ShaderMaterial.new()
	wet.shader = GROUND_SHADER
	wet.set_shader_parameter("splatter", Assets.texture("res://game/art/pump_trial/splatter.png"))
	var radial := Assets.texture(BLOOD_DIR+"radial.tga")
	if radial:
		wet.set_shader_parameter("radial_mask",radial)
		wet.set_shader_parameter("use_radial",true)
	var directional := Assets.texture(BLOOD_DIR+"directional.tga")
	if directional:
		var spray_material := ShaderMaterial.new()
		spray_material.shader = preload("res://game/blood_impact.gdshader")
		spray_material.set_shader_parameter("spray",directional)
		spray_mesh.material = spray_material
	stain_material = wet
	stain_batch = _create_batch(ground, wet, MAX_STAINS, true, "Blood Stains", floor_clearance.is_valid())
	impacts.setup(_create_batch)


func surface_impact(at: Vector3, normal: Vector3, surface: StringName, hot: bool, snow: bool) -> void:
	impacts.emit(at, normal, surface, hot, snow)


# A bounded reserve per material. Overflow can still render during bullet time.
var free_trails := [[],[],[]]
var trail_allocations := 0
var free_drops: Array[Droplet] = []
var batch_origin := Vector3.INF

func release_tracer(tracer: Tracer) -> void:
	tracer.tick=-1
	tracer.anchor=null
	tracer.anchor_left=0.
	tracer.max_tail=INF
	tracer.set_process(false)
	tracer.hide()
	if free_trails[tracer.style].size()<32:
		free_trails[tracer.style].append(tracer)
	else:
		tracer.queue_free()


func add_tracer(at: Vector3, rifle: bool, primary: bool, dragon := false, phase := 0.0) -> Tracer:
	var style := 2 if dragon else (1 if rifle else 0)
	var tracer: Tracer
	var mat: ShaderMaterial
	if free_trails[style].is_empty():
		tracer=Tracer.new()
		trail_allocations+=1
		tracer.style=style
		tracer.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(tracer)
		if dragon:
			mat=ShaderMaterial.new()
			mat.shader=preload("res://game/dragon_trail.gdshader")
			mat.render_priority=3
		else:
			mat=(streak_material if rifle else pellet_material).duplicate()
		tracer.streak=_mesh(tracer,streak_quad,mat)
	else:
		tracer=free_trails[style].pop_back()
		mat=tracer.streak.material_override as ShaderMaterial
		mat.set_shader_parameter("visibility_weight",1.)
		tracer.set_process(true)
		tracer.show()
	tracer.view=camera
	tracer.width=1.8 if rifle or primary else 1.5
	if dragon:
		mat.set_shader_parameter("phase",phase)
		tracer.width=17.0 if primary else 12.5
	tracer.draw_segment(at,at)
	return tracer


func blood_spray(point: Vector3, direction: Vector3, count: int, force := 1.0, surface: StringName = &"flesh") -> void:
	# Render the visible jet with the same ballistic particles that mark the ground.
	var axis := direction.normalized()
	if axis.is_zero_approx(): axis = Vector3.UP
	var side := axis.cross(Vector3.UP)
	if side.length_squared()<0.01: side=axis.cross(Vector3.RIGHT)
	side=side.normalized()
	var up := side.cross(axis)
	for i in count:
		var angle := random.randf_range(0,TAU)
		var cone := sqrt(random.randf())*0.39
		var jet := (axis+cone*(side*cos(angle)+up*sin(angle))).normalized()
		var velocity := jet*random.randf_range(2.6,5.9)*force + Vector3.UP*0.55
		var radius := random.randf_range(0.018,0.043)
		_add_droplet(point,velocity,radius,spray_tint,true,i==0)

var wounds: Array[Dictionary] = []

func attach_bleeding(skeleton: Skeleton3D, point: Vector3) -> void:
	var best := INF
	var nearest := -1
	var local := skeleton.to_local(point)
	for i in skeleton.get_bone_count():
		var d := skeleton.get_bone_global_pose(i).origin.distance_squared_to(local)
		if d<best:
			best=d
			nearest=i
	if nearest<0: return
	var attachment := BoneAttachment3D.new()
	skeleton.add_child(attachment)
	attachment.bone_idx=nearest
	var mark := Node3D.new()
	attachment.add_child(mark)
	mark.position=skeleton.get_bone_global_pose(nearest).affine_inverse()*local
	start_bleeding(mark,false)

func start_bleeding(anchor: Node3D, heavy: bool) -> void:
	if wounds.size()>=48: wounds.pop_front()
	wounds.append({"anchor":weakref(anchor),"time":3.6 if heavy else 2.8,"next":0.0,"heavy":heavy})

func _bleed(delta: float) -> void:
	for i in range(wounds.size()-1,-1,-1):
		var w := wounds[i]
		var anchor: Node3D = w.anchor.get_ref()
		w.time-=delta
		if not is_instance_valid(anchor) or w.time<=0:
			wounds.remove_at(i)
			continue
		w.next-=delta
		if w.next>0: continue
		w.next=0.055 if w.heavy else 0.10
		var strength := minf(1.0,w.time)
		var point := anchor.global_position
		for j in (6 if w.heavy else 3):
			var v := Vector3(random.randf_range(-0.6,0.6),-1.3,random.randf_range(-0.6,0.6))*strength
			_add_droplet(point,v,0.03+0.017*strength,wound_tint,true,false,true)


func _show_impact(point: Vector3, direction: Vector3, force: float) -> void:
	if sprays.size() < 12:
		var new_spray := MeshInstance3D.new()
		new_spray.mesh = spray_mesh
		new_spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(new_spray)
		sprays.append(new_spray)
	var spray := sprays[spray_slot]
	spray_slot = (spray_slot+1)%12
	var forward := (direction+Vector3.UP*0.12).slide(camera.global_basis.z).normalized()
	if forward.is_zero_approx(): forward = camera.global_basis.y
	var axes := Basis(forward,camera.global_basis.z.cross(forward),camera.global_basis.z)
	var size := clampf(force,0.6,2.0)
	spray.global_transform = Transform3D(axes.rotated(camera.global_basis.z,-3.0*PI/4.0),point)
	spray.scale = Vector3.ONE*size*0.38
	spray.transparency = 0.0
	spray.show()
	var old: Tween = spray.get_meta("animation",null) if spray.has_meta("animation") else null
	if old: old.kill()
	var tween := spray.create_tween().set_parallel()
	spray.set_meta("animation",tween)
	tween.tween_property(spray,"scale",Vector3.ONE*size*1.35,0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(spray,"transparency",1.0,0.18).set_delay(0.06)
	tween.chain().tween_callback(spray.hide)

func ground_splash(point: Vector3, velocity: Vector3, force := 1.0, surface: StringName = &"ground") -> void:
	if not point.is_finite() or not velocity.is_finite() or not is_finite(force):
		return
	var strength := clampf(force, 0.32, 2.45)
	var radius := 0.085 * sqrt(strength)
	_deposit(point, velocity, radius, _floor_hardness(point, surface), true)


func _add_droplet(point: Vector3, velocity: Vector3, radius: float, tint: Color, leaves_stain: bool, primary: bool, feeds_pool := false) -> void:
	if not point.is_finite() or not velocity.is_finite() or not is_finite(radius) or radius <= 0.0 or radius > 1.0:
		return
	var drop: Droplet = Droplet.new() if free_drops.is_empty() else free_drops.pop_back()
	drop.born = flight_clock
	drop.gpu_slot = -1
	# The descending root is when the floor contact simulation takes over.
	var discriminant := velocity.y * velocity.y + 2.0 * GRAVITY * (point.y - FLOOR_Y)
	drop.landing = (velocity.y + sqrt(maxf(0.0, discriminant))) / GRAVITY
	if point.y < FLOOR_Y and (discriminant <= 0.0 or velocity.y <= 0.0):
		drop.landing = 0.0
	changed_slots.append(droplets.size())
	drop.position = point
	drop.velocity = velocity
	drop.radius = radius
	drop.color = tint
	drop.feeds_pool = feeds_pool
	drop.leaves_stain = leaves_stain
	drop.primary = primary
	droplets.append(drop)


var _need_flush := false
var _manual_draw := false

func _process(_dt:float) -> void:
	if _need_flush:
		_need_flush=false
		_draw_blood()

func advance(delta: float) -> void:
	impacts.advance(delta, camera)
	_bleed(delta)
	for i in range(water_clouds.size()-1,-1,-1):
		var cloud := water_clouds[i]
		var age := float(cloud.get_meta("age"))+delta
		if age>=1.8:
			cloud.queue_free()
			water_clouds.remove_at(i)
			continue
		cloud.set_meta("age",age)
		cloud.position.x += delta*0.10
		cloud.scale = Vector3.ONE*(0.24+age*0.52)
		(cloud.material_override as ShaderMaterial).set_shader_parameter("fade",1.0-age/1.8)
	floor_audio_delay = maxf(0.0, floor_audio_delay - delta)
	if not droplets.is_empty() or droplet_batch.visible_instance_count>0:
		_advance_droplets(delta)
		if _manual_draw or not is_inside_tree() or not Engine.is_in_physics_frame():
			_draw_blood()
		else:
			_need_flush=true


func _advance_droplets(delta: float) -> void:
	if delta <= 0.0:
		return
	flight_clock += delta
	for i in range(droplets.size() - 1, -1, -1):
		var drop := droplets[i]
		var elapsed := flight_clock - drop.born
		if elapsed < drop.landing and elapsed < DROP_LIFETIME:
			continue
		# Swap-remove back to front. Secondary splashes are born at the end
		# of the tick and first move during the next advance, as before.
		var last := droplets.pop_back() as Droplet
		if last != drop:
			droplets[i] = last
			changed_slots.append(i)
		if drop.landing <= DROP_LIFETIME:
			var at := drop.position + drop.velocity * drop.landing
			at.y = FLOOR_Y
			var velocity := drop.velocity + FALL_ACCELERATION * drop.landing
			if at.is_finite() and velocity.is_finite():
				if drop.feeds_pool and (not surface_at.is_valid() or surface_at.call(at)!=&"water"):
					_grow_pool(at,drop.radius)
				if drop.leaves_stain:
					_deposit(at, velocity, drop.radius, _floor_hardness(at, ground_surface), drop.primary)
		if free_drops.size() < DROP_RESERVE:
			free_drops.append(drop)


func _deposit(at: Vector3, velocity: Vector3, radius: float, hardness: float, primary: bool) -> void:
	# Main drops can emit sound and launch secondary splashes. A drop past
	# the parapet has no floor contact and must do neither.
	if primary and floor_clearance.is_valid() and floor_clearance.call(at) <= 0.0:
		return
	if surface_at.is_valid() and surface_at.call(at-Vector3.BACK*radius*5.0)==&"water":
		if primary and surface_at.call(at)==&"water" and water_clouds.size()<12:
			if water_mesh==null:
				water_mesh = PlaneMesh.new()
				var material := ShaderMaterial.new()
				var shader := Shader.new()
				shader.code = "shader_type spatial; render_mode unshaded,depth_draw_never; uniform float fade=1.0; void fragment(){vec2 p=UV*2.0-1.0;float r=length(p)+0.07*sin(p.y*14.0+p.x*5.0);ALBEDO=vec3(0.22,0.048,0.045);ALPHA=0.48*fade*(1.0-smoothstep(0.12,0.96,r));}"
				material.shader = shader
				water_mesh.material = material
			var cloud := MeshInstance3D.new()
			cloud.mesh = water_mesh
			cloud.material_override = water_mesh.material.duplicate()
			cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(cloud)
			cloud.position = Vector3(at.x,-0.272,at.z)
			cloud.scale = Vector3.ONE*0.24
			cloud.set_meta("age",0.0)
			water_clouds.append(cloud)
		return
	at.y = FLOOR_Y
	var tangent := velocity.slide(Vector3.UP)
	var momentum := clampf(tangent.length() / maxf(absf(velocity.y) + 0.5, 1.0), 0.0, 1.0)
	var forward := _horizontal_direction(velocity)
	var width := clampf(radius * lerpf(1.5, 2.8, hardness) + radius * minf(absf(velocity.y), 8.0) * 0.06, 0.022, 0.60)
	var length := width * lerpf(1.08, 2.08, momentum)
	var opacity := clampf(0.58 + radius * 2.6 + absf(velocity.y) * 0.026, 0.64, 0.97)
	_add_stain(at, forward, width, length, hardness, momentum, opacity)
	if not primary:
		return
	if floor_audio_delay <= 0.0:
		floor_audio_delay = SPLASH_COOLDOWN
		floor_splash.emit(at)
	# The initial footprint is wet; a small crown arcs out and adds separated flecks.
	var count := 3 if radius > 0.075 else 2
	for index in count:
		var angle := random.randf_range(-1.18, 1.18) + (0.30 if index % 2 == 0 else -0.30)
		var spread := forward.rotated(Vector3.UP, angle)
		var kick := spread * random.randf_range(0.75, 1.75) * (0.76 + hardness * 0.50 + momentum * 0.50)
		kick.y = random.randf_range(0.63, 1.14)
		var drop := minf(0.034, radius * random.randf_range(0.34, 0.49))
		_add_droplet(at + spread * (width * 0.34) + Vector3.UP * 0.013, kick, drop, splash_tint, true, false)


func _add_stain(at: Vector3, forward: Vector3, width: float, length: float, hardness: float, momentum: float, opacity: float) -> void:
	if surface_at.is_valid() and surface_at.call(at-Vector3.BACK*maxf(width,length)) == &"water": return
	var room := INF
	if floor_clearance.is_valid():
		room = floor_clearance.call(at) - .001
		if room <= 0.0: return
		# The plane extends one unit to either side of its origin. Its half
		# diagonal bounds every corner even after the random rotation.
		var extent_sq := width*width + length*length
		if room*room < extent_sq:
			var fit := room/sqrt(extent_sq)
			width *= fit
			length *= fit
	var cell := Vector2i(floori(at.x/4.0),floori(at.z/4.0))
	if not stain_tiles.has(cell):
		var batch := stain_batch if stain_tiles.is_empty() else _create_batch(stain_batch.mesh,stain_material,MAX_STAINS,true,"Blood Stains",floor_clearance.is_valid())
		# Cull each tile by its own ground area, wherever the fight has moved.
		batch.custom_aabb = AABB(Vector3(cell.x * 4.0 - 6.0, -3.0, cell.y * 4.0 - 6.0), Vector3(16.0, 18.0, 16.0))
		stain_tiles[cell]={"mesh":batch,"next":0}
	var tile: Dictionary=stain_tiles[cell]
	var batch: MultiMesh=tile.mesh
	var spin := forward.rotated(Vector3.UP, random.randf_range(-0.26, 0.26))
	var basis := Basis.looking_at(spin, Vector3.UP).scaled_local(Vector3(width, 1.0, length))
	var pose := Transform3D(basis, at + Vector3.UP * random.randf_range(0.0, 0.003))
	var index := int(tile.next)
	tile.next=(index+1)%MAX_STAINS
	batch.set_instance_transform(index, global_transform.affine_inverse() * pose)
	batch.set_instance_color(index, Color(1.0, 1.0, 1.0, opacity))
	batch.set_instance_custom_data(index, Color(0.15, random.randf(), hardness, momentum))
	if batch.visible_instance_count<MAX_STAINS:batch.visible_instance_count+=1
	var w:=ceili(width*4.)
	var h:=ceili(length*4.)
	var du:=maxf(8.*width,.01)
	var dv:=maxf(8.*length,.01)
	# Sample rounding can reach beyond a tiny decal. Only check individual
	# grid cells near an edge (one-eighth metre cells, .089 m half diagonal).
	var check_edge := room < .089 + .125*sqrt(float(w*w+h*h))
	for x in range(-w,w+1):
		for z in range(-h,h+1):
			var sample := pose * Vector3(x / du, 0, z / dv)
			var key := Vector2i(floori(sample.x * 8.0), floori(sample.z * 8.0))
			if not check_edge or on_floor_cell(key):
				wet_cells[key] = true

func on_floor_cell(cell: Vector2i) -> bool:
	return not floor_clearance.is_valid() or floor_clearance.call(Vector3((cell.x+.5)*.125,FLOOR_Y,(cell.y+.5)*.125)) > 0.0

# Nearby drips feed a single patch. Keep its orientation and outline stable as its area grows.
func _grow_pool(at: Vector3, radius: float) -> void:
	var room := INF
	if floor_clearance.is_valid():
		room = floor_clearance.call(at) - .001
		if room <= 0.0: return
	var cell := Vector2i(roundi(at.x*2.0),roundi(at.z*2.0))
	var tile := Vector2i(floori(cell.x/8.0),floori(cell.y/8.0))
	if not pool_tiles.has(tile):
		pool_tiles[tile]=_create_batch(stain_batch.mesh,stain_material,64,true,"Pooling Blood",floor_clearance.is_valid())
		(pool_tiles[tile] as MultiMesh).custom_aabb = AABB(Vector3(tile.x * 4.0 - 5.0, -3.0, tile.y * 4.0 - 5.0), Vector3(14.0, 18.0, 14.0))
	var batch: MultiMesh=pool_tiles[tile]
	if not pools.has(cell):
		var index := batch.visible_instance_count
		batch.visible_instance_count=index+1
		# The pool stays centred on its first drop. Size later growth against
		# that origin, even when a subsequent drop is further from the edge.
		var limit := minf(1.4, room*room/(1.0+.8*.8))
		pools[cell]={"index":index,"area":0.0,"limit":limit,"at":Vector3(at.x,FLOOR_Y+0.004,at.z),"angle":random.randf()*TAU}
		batch.set_instance_color(index,Color.WHITE)
		batch.set_instance_custom_data(index,Color(0.02,random.randf(),0.5,0.0))
	var pool: Dictionary=pools[cell]
	if float(pool.area)>=float(pool.limit):
		return
	pool.area=minf(float(pool.limit),maxf(.01,float(pool.area))+radius*radius*5.0)
	var width := sqrt(float(pool.area))
	var pose := Transform3D(Basis(Vector3.UP,pool.angle).scaled_local(Vector3(width,1,width*0.8)),pool.at)
	batch.set_instance_transform(pool.index,global_transform.affine_inverse()*pose)

func wet_at(at: Vector3) -> bool:
	if floor_clearance.is_valid() and floor_clearance.call(at) <= 0.0:
		return false
	var key := Vector2i(floori(at.x * 8.0), floori(at.z * 8.0))
	for x in range(-1, 2):
		for z in range(-1, 2):
			if wet_cells.has(key + Vector2i(x, z)):
				return true
	return false


func _draw_blood() -> void:
	var count := droplets.size()
	var resized := count > droplet_batch.instance_count
	if resized:
		# Resizing invalidates the entire buffer. Grow geometrically and
		# republish all live instances once, including previously stable ones.
		droplet_batch.instance_count = maxi(droplet_batch.instance_count * 2, ceili(count / 512.0) * 512)
	if droplet_batch.visible_instance_count != count:
		droplet_batch.visible_instance_count = count
	if count:
		drop_material.set_shader_parameter("clock_s", fposmod(flight_clock, CLOCK_PERIOD))
	if count and (resized or not changed_slots.is_empty()):
		var to_local_fx := global_transform.affine_inverse()
		for slot in (count if resized else changed_slots.size()):
			var i := slot if resized else changed_slots[slot]
			if i >= count:
				continue
			var drop := droplets[i]
			if not resized and drop.gpu_slot == i:
				continue
			drop.gpu_slot = i
			var pose := Transform3D(Basis.from_scale(Vector3.ONE * (drop.radius * 1.4)), drop.position)
			var v := drop.velocity
			droplet_batch.set_instance_transform(i, to_local_fx * pose)
			droplet_batch.set_instance_color(i, drop.color)
			droplet_batch.set_instance_custom_data(i, Color(v.x, v.y, v.z, fposmod(drop.born, CLOCK_PERIOD)))
	changed_slots.clear()


# Airborne droplets are culled with the area around the player, not the world origin.
func follow_view(center: Vector3) -> void:
	if droplet_batch != null and batch_origin.distance_squared_to(center)>=16.:
		batch_origin=center
		droplet_batch.custom_aabb = AABB(Vector3(center.x - 70.0, -3.0, center.z - 70.0), Vector3(140.0, 24.0, 140.0))
		impacts.follow(droplet_batch.custom_aabb)


# Endless maps: forget stains, pools and wet ground far behind the player.
func forget_far(center: Vector3, radius: float) -> void:
	var limit := radius * radius
	var views := {}
	for child in get_children():
		if child is MultiMeshInstance3D:
			views[(child as MultiMeshInstance3D).multimesh] = child
	for cell: Vector2i in stain_tiles.keys():
		if Vector2(cell.x * 4.0 + 2.0, cell.y * 4.0 + 2.0).distance_squared_to(Vector2(center.x, center.z)) <= limit:
			continue
		var batch: MultiMesh = stain_tiles[cell].mesh
		stain_tiles.erase(cell)
		if batch == stain_batch:
			batch.visible_instance_count = 0
		elif views.has(batch):
			(views[batch] as Node).queue_free()
	for tile: Vector2i in pool_tiles.keys():
		if Vector2(tile.x * 4.0 + 2.0, tile.y * 4.0 + 2.0).distance_squared_to(Vector2(center.x, center.z)) <= limit:
			continue
		var batch: MultiMesh = pool_tiles[tile]
		pool_tiles.erase(tile)
		if views.has(batch):
			(views[batch] as Node).queue_free()
	for cell: Vector2i in pools.keys():
		if not pool_tiles.has(Vector2i(floori(cell.x / 8.0), floori(cell.y / 8.0))):
			pools.erase(cell)
	var wet_reach := radius * 8.0
	var here := Vector2(center.x * 8.0, center.z * 8.0)
	for key: Vector2i in wet_cells.keys():
		if Vector2(key).distance_squared_to(here) > wet_reach * wet_reach:
			wet_cells.erase(key)


func _create_batch(geometry: Mesh, material: Material, capacity: int, custom: bool, label: String, manual_motion := false) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = custom
	batch.mesh = geometry
	batch.instance_count = capacity
	batch.visible_instance_count = 0
	batch.custom_aabb = AABB(Vector3(-42.0, -3.0, -42.0), Vector3(84.0, 18.0, 84.0))
	var view := MultiMeshInstance3D.new()
	if manual_motion:
		view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.name = label
	view.multimesh = batch
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	return batch


func _horizontal_direction(direction: Vector3) -> Vector3:
	var horizontal := direction.slide(Vector3.UP).normalized()
	return Vector3.FORWARD if horizontal.is_zero_approx() else horizontal


func _floor_hardness(at: Vector3, default_surface: StringName) -> float:
	var surface: StringName = surface_at.call(at) if surface_at.is_valid() else default_surface
	return _hardness(surface)


func _hardness(surface: StringName) -> float:
	match surface:
		&"metal":
			return 0.94
		&"stone", &"concrete", &"ground":
			return 0.68
		_:
			return 0.34


func _mesh(parent: Node3D, geometry: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = geometry
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func _create_streak_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = STREAK_SHADER
	material.set_shader_parameter("tint", TRACER_TINT)
	if ResourceLoader.exists(TRACER_PRESET, "PackedScene"):
		var preset: Node3D = load(TRACER_PRESET).instantiate()
		var bullet := preset.get_node_or_null("Bullet") as GPUParticles3D
		if bullet != null and bullet.draw_pass_1 is QuadMesh:
			var source := bullet.draw_pass_1.material as ShaderMaterial
			if source:
				material.set_shader_parameter("tex", source.get_shader_parameter("tex"))
		preset.free()
	return material


func _color(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material
