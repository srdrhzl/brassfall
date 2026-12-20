extends Node3D
## Camera-facing, depth-tested liquid fire jet. Weapon space matches HeavyWeapons (-Z bore).
const RPG7 := preload("res://game/rpg7.gd")
const Mix := preload("res://game/mix32.gd")

const Grades := preload("res://game/arsenal36.gd")
const JET := preload("res://game/plume38.gdshader")

# A fixed-rate spray in world space. Perform one terrain query at launch.
# The nozzle, smoke and all independent flame billows share one draw.
# Separate lifetimes. Even at rank 3 there are < 80 active hit samples
# and < 120 visible eddies, including the smoke after they come to rest.
const PACKETS := 96
const LOBES := 128
const PERIOD := 1.0 / 74.0
const SPEED := 14.0
# Hit checks use the leading edge. Each visible eddy carries its own
# immutable launch ray and texture through the slower, expanding wake.
class Lobe:
	var origin := Vector3.ZERO
	var axis := Vector3.RIGHT
	var born := -1.
	var serial := 0
	var reach := 0.
	var stop := 0.
	var speed := 0.
	var dwell := 0.
	var phase := 0.
	var width := 0.
	var cutoff := -1.
	var casts_light := false

var _lobes: Array[Lobe] = []
var _latest := 0
var _glow_id := -1
const GROUND_SHADER := preload("res://game/hearth46.gdshader")
const GROUND_SAMPLES := 32
var _ground := MeshInstance3D.new()
var _ground_mat := ShaderMaterial.new()
var _points := PackedVector4Array()
var _stride := 0

const SERIAL_WRAP := 4096
# One charge of fuel can cross several targets. Keep ownership until the
# last ray expires, even across a tap, reload, rank change or weapon switch.
class Charge:
	var damage_scale := 1.0
	var landed := false
	var contacts := {}

var charge := Charge.new()
func begin_charge(power:float) -> void:
	charge = Charge.new()
	charge.damage_scale = power

class Packet:
	var source: Charge
	var origin := Vector3.ZERO
	var axis := Vector3.RIGHT
	var born := -1.0
	var serial := 0
	var limit := 0.0
	var reach := 0.0
	var contact: Dictionary
	var released := false
	var phase := 0.0
	var spread := 0.0
	var pos := Vector3.ZERO
	var distance := 0.0
	var life := 0.0
	var cold := 0.0

var _fuel: Array[Packet] = []
var _hot: Array[Packet] = []
var _impact: Packet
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
	_points.resize(GROUND_SAMPLES)
	var floor_patch:=PlaneMesh.new()
	floor_patch.size=Vector2.ONE
	_ground.name="KOR ground light"
	_ground.mesh=floor_patch
	_ground.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground_mat.shader=GROUND_SHADER
	_ground_mat.render_priority=-2
	var surface:=str(run.map_id) if "map_id" in run else ""
	var response:float={"grove":.495,"frost":.334,"glacier":.323,"tower":.28,"citadel":.30,"oasis":.31}.get(surface,.424)
	_ground_mat.set_shader_parameter("reflectance",response)
	if surface=="frost":
		_ground_mat.set_shader_parameter("walk_edge",run.Frost.WALK_EDGE)
	elif surface=="tower":
		_ground_mat.set_shader_parameter("paving",Vector2(run.Tower.PAVING_MIN,run.Tower.PAVING_MAX))
	_ground.material_override=_ground_mat
	add_child(_ground)
	_ground.global_position=run.player.global_position
	_legendary = run.legendary36
	_flame_slot = run.Loadout.FLAME
	_centres.resize(LOBES)
	_headings.resize(LOBES)
	_trails.resize(LOBES)
	if run.has_method("_surface_contact"):
		_wall = Callable(run,"_surface_contact")
	for i in PACKETS:
		_fuel.append(Packet.new())
	for i in LOBES:
		_lobes.append(Lobe.new())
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
	_plume.custom_aabb = AABB(Vector3(-25,-6,-25),Vector3(50,15,50))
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
		_ground.visible = false

static func _make_batch() -> ArrayMesh:
	# Single indexed draw. Composite the sooty backs, rolling heads, internal
	# flame tongues, muzzle spray and incandescent droplets in that order.
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for kind in 5:
		var count: int = [LOBES,LOBES*2,LOBES,5,LOBES*2][kind]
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
	var jump := not _live or axis.dot(_aim) <= .70 or muzzle.distance_squared_to(_bore)>3.24
	if jump:
		_stride = 0
		# No fake bridge between a snap-turn and the old stream. The latter
		# continues on its own ballistic path, at its original speed.
		_bore = muzzle
		_aim = axis
		_carry = PERIOD-.00001
		_serial = (_serial+1) % SERIAL_WRAP
		_phase = fposmod(_phase+_random.randf_range(1.54,4.78),TAU)
		_mat.set_shader_parameter("burst",_phase)
	if not _live: _front = 0.0
	_front = minf(_max_range,_front+delta*SPEED)
	_carry = minf(_carry + delta, PERIOD * PACKETS)
	while _carry >= PERIOD:
		_carry -= PERIOD
		var weight := minf(1.0,_carry/maxf(0.00001,delta))
		_head = (_head+1) % PACKETS
		var fuel := _fuel[_head]
		fuel.origin = muzzle.lerp(_bore,weight)
		fuel.axis = axis.slerp(_aim,weight).normalized()
		fuel.born = _time-_carry
		# One finite sweep at emission. Later aim, walls and muzzle motion
		# cannot move, shorten or extend the path of a previous particle.
		fuel.reach = _max_range
		fuel.limit = _max_range
		fuel.contact = _wall.call(fuel.origin,fuel.axis,_max_range) if _wall.is_valid() else {}
		if not fuel.contact.is_empty():
			fuel.limit = clampf((fuel.contact.position-fuel.origin).dot(fuel.axis),0.,_max_range)
		elif limit+.01<_front and axis.dot(fuel.axis)>.99999 and muzzle.distance_squared_to(fuel.origin)<.001:
			fuel.limit = limit
		fuel.released = false
		fuel.source = charge
		fuel.cold = 0.0
		fuel.phase = _phase
		fuel.spread = _spread
		fuel.serial = _serial
		# Every ray carries fire. Dropping rays leaves holes during a sweep.
		_launch(fuel,0. if jump else fuel.axis.distance_to(_fuel[(_head+PACKETS-1)%PACKETS].axis))
		jump=false
		_serial = (_serial+1) % SERIAL_WRAP
	_bore = muzzle
	_aim = axis

func _launch(f:Packet, separation:float) -> void:
	_latest=(_latest+1)%LOBES
	var l:=_lobes[_latest]
	# Anchor every fourth sample to its original launch, including the
	# first packet of a tap. Never reassign light to the newest heading.
	l.casts_light=(_stride==0)
	_stride=(_stride+1)%4
	l.origin=f.origin
	l.axis=f.axis
	l.born=f.born
	l.serial=f.serial
	l.cutoff=-1.
	l.reach=f.reach
	# A shared transport velocity keeps consecutive slices in contact.
	# Low-frequency changes in the injected fuel travel with those slices.
	# Never connect two positions or interpolate towards a later heading.
	var swell:=sin(f.born*6.2+f.phase)+.5*sin(f.born*10.3-f.phase)
	l.phase=f.phase+.45*swell
	# Cover the angular step in a fast sweep at emission, then freeze it.
	# No screen-space joining across a snap or the previous trigger pull.
	var breadth:=f.spread*(1.+.12*swell+.078*sin(f.born*18.+f.phase))
	l.width=maxf(breadth,minf(f.spread*1.52,.044+1.04*separation))
	l.speed=SPEED
	l.stop=f.limit
	l.dwell=.49+.04*swell+_random.randf_range(-.018,.018)
	if l.stop<1.5: l.dwell*=.61

func _detach() -> void:
	for l in _lobes:
		if l.born>=0. and l.cutoff<0.: l.cutoff=_time
	for fuel in _hot:
		fuel.released = true

func has_tail_heat() -> bool:
	# _hot is chronological. A released burst always precedes new fuel.
	return not _hot.is_empty() and _hot[0].released

func _advect(delta:float) -> void:
	_parcels = 0
	_hot.clear()
	_impact = null
	for i in PACKETS:
		var fuel := _fuel[(_head+i+1)%PACKETS]
		if fuel.born < 0.0:
			continue
		# Closing the valve only stops emission. The last fuel travels the
		# same path as the visible front before cooling to harmless smoke.
		var d:=(_time-fuel.born)*SPEED
		fuel.distance=minf(fuel.limit,d)
		fuel.life=d/fuel.reach
		fuel.cold=maxf(0.,d-fuel.limit)/(.12*SPEED)
		if fuel.life>=1.15 or fuel.cold>=1. or fuel.limit<=.001:
			fuel.born=-1.
			continue
		fuel.pos=fuel.origin+fuel.axis*fuel.distance
		if fuel.cold<=.34 and fuel.life<1.05:
			_hot.append(fuel)
			if fuel.distance>=fuel.limit and fuel.contact.has("collider") and is_instance_valid(fuel.contact.collider):
				_impact=fuel

	# Fronts decelerate over the last 8% of their range, then stay at
	# their own endpoint and lift vertically, even with the trigger held.
	var bright := -1
	var previous := -1
	for i in LOBES:
		var l:=_lobes[(_latest+i+1)%LOBES]
		_centres[i]=Vector4.ZERO
		if l.born<0. or l.stop<=.001: continue
		var age:=_time-l.born
		var duration:=l.stop/l.speed
		var brake:=maxf(0.,age-.92*duration)
		var lift_time:=maxf(0.,age-1.08*duration)
		# No global fade from the trigger-up time. Each part transitions to
		# soot at its own impact time. The trailing fuel loses pressure progressively.
		var cold:=lift_time/l.dwell
		if l.cutoff>=0.:
			var vent:=smoothstep(.015,.57,_time-l.cutoff)
			var loss:=vent*(.072+.115*smoothstep(.29,1.,age/duration))
			cold+=loss*maxf(0.,1.-cold)
		if cold>=1.:
			l.born=-1.
			continue
		var dist:=l.stop if lift_time>0. else l.speed*(age-brake*brake/(.32*duration))
		var ray:=l.axis*dist
		var up:=lift_time*(.69+1.32*lift_time)*(.48+dist/l.reach)
		var center:=l.origin+ray+Vector3.UP*up
		_centres[i]=Vector4(center.x,center.y,center.z,dist/l.reach)
		_headings[i]=Vector4(ray.x,ray.y,ray.z,l.serial)
		_trails[i]=Vector4(l.phase,lift_time,cold,l.width)
		if l.serial==_glow_id and cold<.24: previous=i
		if bright<0 and l.stop>=.91*l.reach and cold<.12: bright=i
		_parcels+=1
	_ground_light()
	# Keep the far reflection with one lobe through impact, then hand it
	# over at low intensity. Never slide a light across unlit terrain.
	var glow:=_lights[1]
	var slot:=previous if previous>=0 else bright
	if slot>=0:
		var p:=_centres[slot]
		var shine:=smoothstep(.12,.68,p.w)*(1.-smoothstep(.014,.241,_trails[slot].z))
		if previous<0: glow.light_energy=0.
		_glow_id=int(_headings[slot].w)
		glow.global_position=Vector3(p.x,p.y,p.z)
		glow.omni_range=3.24+p.w*1.32
		glow.light_energy=minf(glow.light_energy+delta*21.,shine*4.27)
		glow.visible=glow.light_energy>.01
	else:
		_glow_id=-1
		glow.visible=false
	_mat.set_shader_parameter("centres",_centres)
	_mat.set_shader_parameter("headings",_headings)
	_mat.set_shader_parameter("trails",_trails)

func _ground_light() -> void:
	var count:=0
	var lo:=Vector2(INF,INF)
	var hi:=Vector2(-INF,-INF)
	for i in range(LOBES-1,-1,-1):
		var center:=_centres[i]
		if center.w<=0. or not _lobes[(_latest+i+1)%LOBES].casts_light:continue
		var state:=_trails[i]
		# Match the local combustion, including the dimmer released tail.
		var loss:=state.z+.062*smoothstep(.83,1.,center.w)
		var heat:=1.-smoothstep(.015,.232,loss)
		if heat<.004:continue
		var xz:=Vector2(center.x,center.z)
		var radius:=2.53+2.08*center.w+maxf(0.,state.w-.12)*3.8
		heat*=smoothstep(0.,.045,center.w)*(.63+.37*smoothstep(.02,.59,center.w))
		heat*=1.+.065*sin(_time*12.2+state.x+center.w*7.)+.032*sin(_time*19.3-center.w*9.)
		heat*=1.-.52*smoothstep(1.36,2.9,center.y)
		_points[count]=Vector4(xz.x,xz.y,1./(radius*radius),heat)
		var edge:=Vector2.ONE*(radius+.94)
		lo=lo.min(xz-edge)
		hi=hi.max(xz+edge)
		count+=1
		if count>=GROUND_SAMPLES:break
	_ground.visible=count>0 or _priming
	if count==0:return
	var mid:=(lo+hi)*.5
	_ground.global_position=Vector3(mid.x,.027,mid.y)
	_ground.scale=Vector3(hi.x-lo.x,1.,hi.y-lo.y)
	_ground_mat.set_shader_parameter("firelights",_points)
	_ground_mat.set_shader_parameter("sources",count)

# Return the actual piece of the plume touching this target. A straight ray
# to the current cursor would scorch empty space in the middle of a turn.
func hot_packet(point:Vector3,bulk:float) -> Packet:
	for fuel in _hot:
		var gap := point - fuel.pos
		var along := gap.dot(fuel.axis)
		var dist := fuel.distance + along
		if dist < -.45 or dist > fuel.limit+.04: continue
		var radius := .50*bulk + maxf(0.,dist)*fuel.spread
		if absf(along) > .26+.5*radius: continue
		var across := gap - fuel.axis*along
		across.y *= .48
		if across.length_squared() <= radius*radius:
			return fuel
	return null

func hit_contact() -> Packet:
	return _impact

func advance(delta:float, firing:bool, muzzle:Vector3, direction:Vector3, reach:float, rank:int) -> void:
	var live := firing and reach > 0.03 and not direction.is_zero_approx()
	if not live and _release <= 0.0 and _parcels == 0 and not _live:
		return
	if _live and not live:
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
	_mat.set_shader_parameter("timer",_time*.68)
	if live:
		_max_range = Grades.REACH[rank]
		_spread = .102+.012*rank+(.036 if _legendary.get(_flame_slot,false) else 0.0)
		_emit(delta,muzzle,direction,reach)
		_plume.global_position = muzzle
		_mat.set_shader_parameter("axis",direction)
		_mat.set_shader_parameter("reach",reach)
	_advect(delta)
	_plume.visible = _priming or live or _parcels > 0 or _pressure > 0.
	_live = live
	if live and not _hot.is_empty():
		var trail := _hot[floori(float(_hot.size()-1)*.19)]
		_traces(delta,trail,rank)
	# Only the pilot light follows the bore. Hold the last pose on release.
	var source:=_lights[0]
	source.visible=_pressure>0.
	if source.visible:
		if live: source.global_position=muzzle+direction*minf(.64,reach)
		source.omni_range=2.65+.31*rank
		var flicker:=1.+.054*sin(_time*18.15)+.071*sin(_time*8.91)
		source.light_energy=_pressure*flicker*(2.75+rank*.38)

func _traces(delta:float, trail:Packet, rank:int) -> void:
	_smoke_at -= delta
	_scar_at -= delta
	if trail.distance < 0.3 or _smoke_at > 0.0 or not _fire.ready_to_draw():
		return
	_smoke_at = 0.14
	# Residue rises independently in the world after the player sweeps away.
	var width := clampf(0.17*trail.distance,0.36,1.65)
	var center := trail.pos
	if _fire.sprites.size() < _fire.MAX_SPRITES-12:
		var soot = _fire._smoke_puff(center+Vector3.UP*0.32,Color(0.18,0.15,0.14),width*1.54,0.48,1.91)
		soot.velocity = soot.velocity*0.64 + trail.axis*0.76 + Vector3.UP*0.22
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
