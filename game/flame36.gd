extends Node3D
## Camera-facing, depth-tested liquid fire jet. Weapon space matches HeavyWeapons (-Z bore).
const RPG7 := preload("res://game/rpg7.gd")
const Mix := preload("res://game/mix32.gd")

const Grades := preload("res://game/arsenal36.gd")
const JET := preload("res://game/plume38.gdshader")

# 35 m/s matches _jet36. One bank for the live stream and one for detached
# fuel. The circular buffer and every billboard share the original draw.
const PACKETS := 64
const PERIOD := 1.0 / 74.0
const SPEED := 35.0
# Soot, rolling flame and thin tongues drift at different fractions of the
# contact-front speed. The contact samples and aim stay at full game speed.
const FLOW := Vector3(0.17,0.33,0.54)
const SERIAL_WRAP := 4096
class Packet:
	var origin := Vector3.ZERO
	var axis := Vector3.RIGHT
	var born := -1.0
	var serial := 0
	var limit := 0.0
	var detached_at := -1.0
	var phase := 0.0
	var spread := 0.0
	var pos := Vector3.ZERO
	var distance := 0.0
	var life := 0.0
	var coast := 0.0
	var cooling_time := 0.0

var _fuel: Array[Packet] = []
var _centres := PackedVector4Array()
var _headings := PackedVector4Array()
var _trails := PackedVector4Array()
var _phase := 0.0
var _spread := 0.0
var _parcels := 0
var _wall: Callable
var _head := 0
var _serial := 0
var _carry := 0.0
var _live := false
var _bore := Vector3.ZERO
var _aim := Vector3.RIGHT
var _range := 1.0
var _max_range := 1.0
var _front := 0.0
var _legendary: Dictionary
var _flame_slot: int
var _fire
var _plume := MeshInstance3D.new()
var _mat := ShaderMaterial.new()
var _roar := AudioStreamPlayer.new()
var _lights: Array[OmniLight3D] = []
var _time := 0.0
var _pressure := 0.0
var _release := 0.0
var _smoke_at := 0.0
var _scar_at := 0.0
var _previous_scar := Vector3.INF
var _priming := true
var _random := RandomNumberGenerator.new()
static var _loop: AudioStreamWAV
static var _noise: ImageTexture
static var _batch: ArrayMesh

func setup(run) -> void:
	_fire = run.fire_fx
	_legendary = run.legendary36
	_flame_slot = run.Loadout.FLAME
	_centres.resize(PACKETS)
	_headings.resize(PACKETS)
	_trails.resize(PACKETS)
	if run.has_method("_surface_contact"):
		_wall = Callable(run,"_surface_contact")
	for i in PACKETS:
		_fuel.append(Packet.new())
	# Isolated from hits, loot and the simulation RNG.
	_random.randomize()
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if not _loop:
		_loop = _pressure_loop()
	_roar.stream = _loop
	_roar.bus = Mix.GUNS
	_roar.volume_db = -70.0
	add_child(_roar)
	if not _batch:
		_batch = _make_batch()
		var noise := FastNoiseLite.new()
		noise.seed = 156
		noise.frequency = 0.043
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.fractal_octaves = 5
		noise.fractal_gain = 0.60
		var field := noise.get_seamless_image(192,192)
		field.generate_mipmaps()
		_noise = ImageTexture.create_from_image(field)
	_mat.shader = JET
	_mat.render_priority = 4
	_mat.set_shader_parameter("eddies",_noise)
	_mat.set_shader_parameter("atlas",_fire.flame.texture)
	_mat.set_shader_parameter("vapor",_fire.smoke.texture)
	_mat.set_shader_parameter("billow",_fire.big.texture)
	_mat.set_shader_parameter("centres",_centres)
	_mat.set_shader_parameter("headings",_headings)
	_mat.set_shader_parameter("trails",_trails)
	_plume.mesh = _batch
	_plume.custom_aabb = AABB(Vector3(-18,-6,-18),Vector3(36,15,36))
	_plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plume.material_override = _mat
	add_child(_plume)
	# Draw the tiny zero-opacity plume once at load, never compile on the first shot.
	_plume.global_position = run.player.global_position + Vector3.UP
	if DisplayServer.get_name() != "headless":
		RenderingServer.frame_post_draw.connect(_primed, CONNECT_ONE_SHOT)
	else:
		_primed()
	for i in 2:
		var source := OmniLight3D.new()
		source.light_color = Color("#ff8931") if i == 0 else Color("#ff6724")
		source.omni_attenuation = 1.68
		source.omni_range = 3.8 + i
		source.shadow_enabled = false
		source.visible = false
		add_child(source)
		_lights.append(source)

func _primed() -> void:
	_priming = false
	if _pressure <= 0.0 and _parcels == 0:
		_plume.visible = false

static func _make_batch() -> ArrayMesh:
	# Single indexed draw. Composite the sooty backs, rolling heads, internal
	# flame tongues, muzzle spray and incandescent droplets in that order.
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for kind in 5:
		var count: int = [PACKETS,PACKETS,PACKETS,5,PACKETS*2][kind]
		for i in count:
			for corner in [Vector2(0,0),Vector2(0,1),Vector2(1,0),Vector2(1,0),Vector2(0,1),Vector2(1,1)]:
				mesh.set_uv(corner)
				mesh.set_uv2(Vector2(kind,i))
				mesh.add_vertex(Vector3(corner.x,corner.y,0.0))
	mesh.index()
	return mesh.commit()

func _emit(delta:float, muzzle:Vector3, axis:Vector3, limit:float) -> void:
	# Clock the injector in game time, including all intermediate samples on
	# slower frames. A new burst cannot reconnect to the previous one.
	if not _live:
		_bore = muzzle
		_aim = axis
		_carry = 0.0
		_front = 0.0
	# Break interpolation between bursts or across a sudden change of aim.
	if not _live or axis.dot(_aim) <= 0.70:
		_serial = (_serial+1) % SERIAL_WRAP
		_phase = fposmod(_phase+_random.randf_range(1.54,4.78),TAU)
		_mat.set_shader_parameter("burst",_phase)
	_front = minf(_max_range,_front+delta*SPEED)
	_carry = minf(_carry + delta, PERIOD * PACKETS)
	while _carry >= PERIOD:
		_carry -= PERIOD
		var weight := minf(1.0,_carry/maxf(0.00001,delta))
		_head = (_head+1) % PACKETS
		var fuel := _fuel[_head]
		fuel.origin = muzzle.lerp(_bore,weight)
		fuel.axis = axis.slerp(_aim,weight) if axis.dot(_aim) > 0.70 else axis
		fuel.born = _time-_carry
		fuel.limit = _max_range
		fuel.detached_at = -1.0
		fuel.phase = _phase
		fuel.spread = _spread
		fuel.serial = _serial
		_serial = (_serial+1) % SERIAL_WRAP
	_bore = muzzle
	_aim = axis
	_range = limit

func _detach() -> void:
	# Release is local to each packet. A short tap may be released before
	# the contact front has reached a wall. Test its remaining path once.
	var cap := _range
	if _wall.is_valid() and _range+.01 >= _front and _front < _max_range:
		var contact: Dictionary = _wall.call(_bore,_aim,_max_range)
		cap = _max_range if contact.is_empty() else _bore.distance_to(contact.position)
	for fuel in _fuel:
		if fuel.born < 0.0 or fuel.detached_at >= 0.0: continue
		fuel.detached_at = _time
		var roll := sin(fuel.phase+fuel.life*8.5)
		var space := maxf(0.0,minf(cap,fuel.limit)-fuel.distance)
		fuel.coast = space*(.51+.065*roll)
		fuel.cooling_time = .34 + .39*minf(1.,fuel.life) + .073*roll + .028*sin(fuel.serial*1.32)


func _advect() -> void:
	_parcels = 0
	for i in PACKETS:
		var fuel := _fuel[(_head+i+1)%PACKETS]
		_centres[i] = Vector4.ZERO
		if fuel.born < 0.0:
			continue
		if fuel.detached_at >= 0.0:
			var elapsed := _time-fuel.detached_at
			var cold := elapsed/fuel.cooling_time
			if cold >= 1.0:
				fuel.born = -1.0
				continue
			var travel := fuel.coast*(1.0-exp(-elapsed*3.95))
			var lifted := fuel.pos + fuel.axis*travel
			lifted.y += elapsed*(.38+1.17*elapsed)*(.6+fuel.life*.7)
			_centres[i] = Vector4(lifted.x,lifted.y,lifted.z,fuel.life+.72*travel/fuel.limit)
			var distance := fuel.distance+travel
			_headings[i] = Vector4(fuel.axis.x*distance,fuel.axis.y*distance,fuel.axis.z*distance,fuel.serial)
			_trails[i] = Vector4(fuel.phase,elapsed,cold,fuel.spread)
			_parcels += 1
			continue
		var age := _time-fuel.born
		var d := age*SPEED
		# The tip slows as the fuel disperses. Earlier fluid keeps its own
		# direction at release. Clip against the same wall as the damage test.
		if _range+0.01 < _front and fuel.axis.dot(_aim) > 0.88:
			fuel.limit = minf(fuel.limit,_range)
		var life := d/maxf(0.01,fuel.limit)
		if life >= 1.15:
			fuel.born = -1.0
			continue
		if life > 0.76:
			d -= (life-0.76)*(life-0.76)*fuel.limit
		var centre := fuel.origin + fuel.axis*d
		var aim_at := _bore + _aim*d
		if fuel.axis.dot(_aim) > .70:
			centre = aim_at + (centre-aim_at).limit_length(d*.175)*smoothstep(.04,.67,life)
		fuel.pos = centre
		fuel.life = life
		fuel.distance = d
		_centres[i] = Vector4(centre.x,centre.y,centre.z,life)
		_headings[i] = Vector4(fuel.axis.x*d,fuel.axis.y*d,fuel.axis.z*d,fuel.serial)
		_trails[i] = Vector4(fuel.phase,0.,0.,fuel.spread)
		_parcels += 1
	_mat.set_shader_parameter("centres",_centres)
	_mat.set_shader_parameter("headings",_headings)
	_mat.set_shader_parameter("trails",_trails)

func advance(delta:float, firing:bool, muzzle:Vector3, direction:Vector3, reach:float, rank:int) -> void:
	var live := firing and reach > 0.03 and not direction.is_zero_approx()
	if not live and _release <= 0.0 and _parcels == 0 and not _live:
		return
	if _live and (not live or direction.dot(_aim) <= .70):
		_detach()
	_time += delta
	_pressure = move_toward(_pressure,1.0 if live else 0.0,delta*(26.0 if live else 6.0))
	_release = move_toward(_release,1.0 if live else 0.0,delta*(26.0 if live else 2.62))
	if _release > 0.0:
		if not _roar.playing:
			_roar.play()
		_roar.pitch_scale = 1.025 + sin(_time*5.15)*0.019-0.026*(rank-1)
		_roar.volume_db = -4.5+linear_to_db(_release*_release)
	elif _roar.playing:
		_roar.stop()
	_mat.set_shader_parameter("injecting",_pressure if live else pow(_pressure,3.))
	_mat.set_shader_parameter("timer",_time)
	# Shift each layer back along the sampled path by the unused fraction
	# of its forward speed. Keep the fractional part precise in long runs.
	var steps := _time / PERIOD
	_mat.set_shader_parameter("scroll",Vector3(
		fposmod(steps*(1.0-FLOW.x),SERIAL_WRAP),
		fposmod(steps*(1.0-FLOW.y),SERIAL_WRAP),
		fposmod(steps*(1.0-FLOW.z),SERIAL_WRAP)))
	if live:
		_max_range = Grades.REACH[rank]
		_spread = .102+.012*rank+(.036 if _legendary.get(_flame_slot,false) else 0.0)
		_emit(delta,muzzle,direction,reach)
		_plume.global_position = muzzle
		_mat.set_shader_parameter("axis",direction)
		_mat.set_shader_parameter("reach",reach)
		_traces(delta,muzzle,direction,reach,rank)
	_advect()
	_plume.visible = _priming or live or _parcels > 0 or _pressure > 0.
	_live = live
	for i in _lights.size():
		var source := _lights[i]
		source.visible = _release > 0.0
		source.global_position = _bore + _aim * minf(_range, (0.21 if i == 0 else 0.73)*_range+(1.0-_release)*_range)
		source.omni_range = 2.65+0.72*i+0.31*rank+0.06*_range
		var flicker := 1.0+0.054*sin(_time*18.15+i*3.5)+0.071*sin(_time*8.91)
		source.light_energy = _release*flicker*(2.75+0.7*i+rank*0.38)

func _traces(delta:float, origin:Vector3, axis:Vector3, reach:float, rank:int) -> void:
	_smoke_at -= delta
	_scar_at -= delta
	if reach < 0.3 or _smoke_at > 0.0 or not _fire.ready_to_draw():
		return
	_smoke_at = 0.14
	# Residue rises independently in the world after the player sweeps away.
	var end := origin+axis*reach
	var width := clampf(0.17*reach,0.36,1.65)
	var center := origin.lerp(end,_random.randf_range(0.68,0.96))
	if _fire.sprites.size() < _fire.MAX_SPRITES-12:
		var soot = _fire._smoke_puff(center+Vector3.UP*0.32,Color(0.18,0.15,0.14),width*1.54,0.48,1.91)
		soot.velocity = soot.velocity*0.64 + axis*0.76 + Vector3.UP*0.22
		soot.fade_in = 0.38
		soot.fps *= 0.63
		soot.spin_rate *= 0.68
		var at := Vector3(center.x,0.0,center.z)
		if _scar_at <= 0.0 and center.y < 1.65 and _previous_scar.distance_squared_to(at) > 0.92:
			_previous_scar = at
			_scar_at = 0.27
			_fire._scorch(at,width*(0.98+0.12*rank),3.1)

# Pressure roar, turbulence and hot crackle. The last 0.12 s crossfades back to
# the start, keeping seam transients out of a sustained burst. Cached across runs.
static func _pressure_loop() -> AudioStreamWAV:
	const RATE := 22050
	const LENGTH := 2*RATE
	const JOIN := 2646
	var rng := RandomNumberGenerator.new()
	rng.seed = 406
	var buff := PackedByteArray()
	buff.resize(LENGTH*2)
	var prelude := PackedFloat32Array()
	prelude.resize(JOIN)
	var low := 0.0
	var bass := 0.0
	var rumble := 0.0
	var fizz := 0.0
	var pulse := 0.0
	var grit := 0.0
	for i in LENGTH+JOIN:
		var white := rng.randf()*2.0-1.0
		low += (white-low)*0.039
		bass += (low-bass)*0.014
		rumble += (bass-rumble)*0.008
		fizz += (white-fizz)*0.36
		pulse += (white-pulse)*0.002
		if rng.randf() < 0.002:
			grit += 0.49*rng.randf()
		grit *= 0.90
		var sample := ((low-bass)*2.08+(bass-rumble)*3.55+(fizz-low)*0.214+white*grit)*(0.85+clampf(pulse*8.0,-0.32,0.32))
		if i < JOIN:
			prelude[i] = sample
		else:
			if i >= LENGTH:
				sample = lerpf(sample,prelude[i-LENGTH],smoothstep(0.0,float(JOIN),i-LENGTH))
			buff.encode_s16((i-JOIN)*2,int(26000*tanh(sample)))
	var stream := AudioStreamWAV.new()
	stream.mix_rate = RATE
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	# Keep interpolation taps at the fractional loop boundary inside valid
	# PCM when pitch modulation straddles the wrap point.
	buff.append_array(buff.slice(0,32))
	stream.data = buff
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = LENGTH
	return stream

# Original industrial "Kor" silhouette: blackened fluted bell, bright brass
# retaining rings, caged side cylinders, hose and a small incandescent pilot.
# The cached surfaces are shared by player, world drop and enemy.
static var _weapon: ArrayMesh

static func build_weapon() -> Node3D:
	if not _weapon:
		_weapon = _model()
	var weapon := Node3D.new()
	weapon.name = "Kor"
	var model := MeshInstance3D.new()
	model.name = "Isı kalkanı"
	model.mesh = _weapon
	weapon.add_child(model)
	return weapon

static func _model() -> ArrayMesh:
	var parts := Node3D.new()
	var steel := RPG7.material(&"steel")
	var dark := RPG7.material(&"dark")
	var brass := RPG7.material(&"fuze")
	var rubber := RPG7.material(&"rubber")
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("#ba3820")
	paint.metallic = 0.26
	paint.roughness = 0.42
	var ember := StandardMaterial3D.new()
	ember.albedo_color = Color("#ffbb38")
	ember.emission_enabled = true
	ember.emission = Color("#ff6a0b")
	ember.emission_energy_multiplier = 2.3
	# Heat-stained fluted shroud, inner bore and a visible amber pilot.
	RPG7._part(parts,RPG7.lathe([
		Vector2(0.0,0.033),Vector2(0.0,0.050),Vector2(0.011,0.051),
		Vector2(0.065,0.044),Vector2(0.129,0.044),Vector2(0.162,0.028),
		Vector2(0.43,0.028),Vector2(0.43,0.0)],20),steel)
	RPG7._part(parts,RPG7.lathe([Vector2(0.002,0.0),Vector2(0.002,0.034),Vector2(0.02,0.034)],16),rubber)
	RPG7._part(parts,RPG7.lathe([Vector2(0.0,0.007),Vector2(0.0,0.024),Vector2(0.005,0.025)],20),ember)
	for i in 8:
		var angle := TAU*float(i)/8.0
		var rib := RPG7._box(parts,Vector3(0.044*cos(angle),0.044*sin(angle),0.079),Vector3(0.007,0.015,0.109),dark)
		rib.rotation.z = angle
	for z in [0.013,0.129]:
		RPG7._part(parts,RPG7.lathe(RPG7._band(z,0.051,0.012),20),brass)
	for z in [0.158,0.174,0.190,0.236,0.248]:
		RPG7._part(parts,RPG7.lathe(RPG7._band(z,0.032,0.007),18),dark)
	for x in [-0.026,0.026]:
		RPG7._box(parts,Vector3(x,0.023,0.257),Vector3(0.009,0.010,0.195),brass)
	# Handguard, trigger block, angular stock.
	RPG7._box(parts,Vector3(0.0,0.0,0.465),Vector3(0.080,0.086,0.32),steel)
	RPG7._box(parts,Vector3(0.0,0.033,0.518),Vector3(0.059,0.040,0.40),dark)
	RPG7._box(parts,Vector3(0.0,0.065,0.375),Vector3(0.015,0.026,0.018),brass)
	RPG7._grip(parts,Vector3(0,-0.080,0.412),0.147,0.054,rubber).rotation.x = 0.30
	RPG7._box(parts,Vector3(0,-0.010,0.655),Vector3(0.09,0.106,0.182),paint)
	RPG7._box(parts,Vector3(0,0.030,0.667),Vector3(0.094,0.029,0.10),dark)
	RPG7._grip(parts,Vector3(0,-0.105,0.680),0.162,0.051,rubber).rotation.x = -0.24
	RPG7._box(parts,Vector3(0,-0.085,0.616),Vector3(0.011,0.039,0.011),dark).rotation.x = 0.47
	RPG7._box(parts,Vector3(0,-0.115,0.625),Vector3(0.019,0.010,0.079),steel)
	RPG7._box(parts,Vector3(0,-0.023,0.819),Vector3(0.061,0.075,0.186),dark).rotation.x = 0.27
	RPG7._box(parts,Vector3(0,-0.065,0.920),Vector3(0.063,0.129,0.041),rubber)
	# Enamel side pods with contrast badges, clamps and a guarded pressure dial.
	var cylinder := RPG7.lathe([
		Vector2(0.345,0.0),Vector2(0.345,0.026),Vector2(0.351,0.038),
		Vector2(0.369,0.045),Vector2(0.540,0.045),Vector2(0.558,0.038),
		Vector2(0.569,0.021),Vector2(0.569,0.0)],16)
	for sign_x in [-1.0,1.0]:
		var x: float = sign_x*0.066
		var offset := Vector3(x,0.012,0.0)
		RPG7._part(parts,cylinder,paint).position = offset
		for z in [0.381,0.529]:
			RPG7._part(parts,RPG7.lathe(RPG7._band(z,0.049,0.020),16),dark).position = offset
		RPG7._part(parts,RPG7.lathe(RPG7._band(0.395,0.046,0.011),16),brass).position = offset
		RPG7._part(parts,RPG7.lathe(RPG7._band(0.565,0.029,0.016),12),brass).position = offset
		RPG7._box(parts,Vector3(x*1.48,0.043,0.46),Vector3(0.035,0.006,0.069),dark).rotation.z = -sign_x*0.86
		for z in [0.45,0.47]:
			RPG7._box(parts,Vector3(x*1.56,0.049,z),Vector3(0.022,0.004,0.007),brass).rotation.z = -sign_x*0.86
		for z in [0.59,0.63,0.67]:
			RPG7._box(parts,Vector3(sign_x*0.047,0.008,z),Vector3(0.006,0.033,0.011),dark).rotation.x = -0.5
	var dial := RPG7._part(parts,RPG7.lathe([Vector2(0,0.0),Vector2(0,0.035),Vector2(0.032,0.035),Vector2(0.032,0.0)],14),brass)
	dial.position = Vector3(0,0.055,0.596)
	dial.rotation.x = -1.17
	var dial_face := RPG7._part(parts,RPG7.lathe([Vector2(0.0325,0.0),Vector2(0.0325,0.029)],14),dark)
	dial_face.transform = dial.transform
	RPG7._box(parts,Vector3(0.0,0.087,0.61),Vector3(0.032,0.007,0.005),ember).rotation.y = 0.53
	# Curled connector running along the underside.
	var path := [Vector3(0.066,0.01,0.568),Vector3(0.07,-0.02,0.603),
		Vector3(0.07,-0.086,0.575),Vector3(0.063,-0.115,0.496),
		Vector3(0.060,-0.11,0.404),Vector3(0.047,-0.075,0.312),
		Vector3(0.022,-0.017,0.281)]
	for i in range(1,path.size()):
		var a: Vector3 = path[i-1]
		var b: Vector3 = path[i]
		var tube := RPG7._part(parts,RPG7.lathe([Vector2(-0.006,0.012),Vector2(a.distance_to(b)+0.006,0.012)],10),rubber)
		tube.transform = Transform3D(Basis.looking_at(a-b),a)
	var assembled := ArrayMesh.new()
	for material in [dark,steel,rubber,paint,brass,ember]:
		var batch := SurfaceTool.new()
		batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		for child: MeshInstance3D in parts.get_children():
			if child.material_override == material:
				# Boxes are indexed, profiles are triangle soups. Normalize
				# indexing before appending so raised details cannot disappear.
				var part := child.mesh
				if not part.surface_get_arrays(0)[Mesh.ARRAY_INDEX]:
					var indexed := SurfaceTool.new()
					indexed.create_from(part,0)
					indexed.index()
					part = indexed.commit()
				batch.append_from(part,0,child.transform)
		batch.set_material(material)
		batch.commit(assembled)
	parts.free()
	return assembled
