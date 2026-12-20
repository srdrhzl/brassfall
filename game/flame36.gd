extends Node3D
## Camera-facing, depth-tested liquid fire jet. Weapon space matches HeavyWeapons (-Z bore).
const RPG7 := preload("res://game/rpg7.gd")
const Mix := preload("res://game/mix32.gd")

# All sheets are already resident in FireFx. One indexed mesh, one material, no
# particle node churn. Cards along the plume are animated in world metres so that
# when the front reaches a wall, the base keeps emitting at exactly the same rate.
const JET := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D vapor : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D eddies : filter_linear_mipmap, repeat_enable;
uniform vec3 axis;
uniform float reach;
uniform float timer;
uniform float strength;
uniform float envelope;
varying vec2 point;
varying vec4 data;
varying float pass_id;

float rnd(float s) { return fract(sin(s)*4537.51); }

void vertex() {
	vec3 eye = INV_VIEW_MATRIX[2].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 side = cross(eye, axis);
	side = length(side) > 0.001 ? normalize(side) : INV_VIEW_MATRIX[0].xyz;
	vec3 front = normalize(cross(side, eye));
	float view_length = max(0.22,dot(axis,front));
	vec3 pos = MODEL_MATRIX[3].xyz;
	float id = UV2.y;
	float seed = rnd(id*31.0+11.3);
	float roll = rnd(id*17.1+7.33);
	float wobble = rnd(id*49.2+2.98);
	vec2 q = vec2(UV.x-0.5,0.5-UV.y);
	point = UV;
	data = vec4(0.0);
	pass_id = UV2.x;
	if (pass_id < 0.5) {
		// Continuous fuel centre. Wide margins for the halo and turbulent tip.
		float span = 0.13 + reach*0.25*strength;
		pos += axis * (UV.x*reach) + side*q.y*2.0*span;
		data = vec4(UV.x*reach,2.0*q.y*span,0.0,0.0);
	} else if (pass_id < 2.5) {
		bool soot = pass_id < 1.5;
		float n = soot ? 11.0 : 27.0;
		float period = max(4.0, reach);
		float speed = soot ? 4.8+roll*4.0 : 13.0+roll*7.0;
		float t = fract((id+0.31*seed)/n+timer*speed/period);
		float d = t*reach;
		float width = (0.10+0.127*d)*strength;
		float billow = sin(roll*46.6+timer*5.6+t*4.0);
		float drift = (soot ? 0.62 : 0.48)*(2.0*seed-1.0)+0.16*billow;
		vec3 rotated = side;
		vec3 tangent = front;
		float lift = width*t*(soot ? 0.68+roll : 0.28);
		pos += axis*d+side*(drift*width)+vec3(0.0,lift,0.0);
		float spin = 0.18*billow + (0.5-wobble)*(soot ? 5.5 : 0.90);
		float c = cos(spin);
		float s = sin(spin);
		rotated = side*c-front*s;
		tangent = side*s+front*c;
		float size = width*(1.49+1.13*roll);
		float cross_size = size*(soot ? 1.5 : 0.85);
		float along_size = size*(soot ? 1.7 : 1.9)*mix(0.55,1.0,view_length);
		pos += rotated*q.x*cross_size + tangent*q.y*along_size;
		if (seed > 0.5) {point.x=1.0-point.x;}
		float frame = mod(roll*61.0 + timer*(soot ? 16.0 : 36.0)+wobble*21.0,64.0);
		float alpha = smoothstep(0.0,soot ? 0.63 : 0.11,t)*(1.0-smoothstep(0.78,1.0,t));
		data = vec4(frame,alpha,t,seed);
	} else {
		// Minute burning droplets, brighter near the core and cooling as they rise.
		float t = fract(timer*(1.5+2.15*seed)+roll*11.3);
		float d = t*reach;
		float width = (0.09 + d*(0.20+0.10*roll))*strength;
		float radial = 2.0*wobble-1.0;
		vec3 rising = vec3(0.0,1.0,0.0);
		pos += axis*d + side*radial*width + rising*((seed-0.26)*width*t);
		vec3 velocity = normalize(front + side*0.24*radial + up*(seed-0.4)*0.7*t);
		float length_m = (0.065 + roll*0.29)*(1.0-0.54*t);
		pos += q.y*velocity*length_m+q.x*side*(0.026+0.032*seed);
		data = vec4(0.0,smoothstep(0.0,0.24,t)*(1.0-smoothstep(0.77,1.0,t)),t,seed);
	}
	VERTEX = pos;
}
vec4 frame_at(sampler2D sheet, float index, vec2 grid) {
	vec2 coord = vec2(mod(index,grid.x),floor(index/grid.x));
	return texture(sheet,(coord+mix(vec2(0.018),vec2(0.982),point))/grid);
}
float turb(vec2 p) {
	return texture(eddies,p).r * 0.62 + texture(eddies,p*2.6+0.71).r * 0.38;
}
vec3 heat(float h) {
	vec3 cold = mix(vec3(0.29,0.024,0.007),vec3(1.0,0.19,0.01),smoothstep(0.0,0.56,h));
	vec3 hot = mix(vec3(1.0,0.49,0.025),vec3(1.0,0.98,0.81),smoothstep(0.62,0.98,h));
	return mix(cold,hot,smoothstep(0.32,0.77,h));
}
void fragment() {
	vec3 color = vec3(0.0);
	float alpha = 0.0;
	if (pass_id < 0.5) {
		float x = data.x;
		float y = data.y;
		float r = (0.074 + x*0.145)*strength;
		vec2 uv = vec2(0.139*x-1.82*timer,0.202*y+timer*0.083);
		float drift = turb(uv*0.71 + vec2(0.016,0.28));
		float distortion = turb(uv + vec2(drift*0.18,drift*0.28));
		float flow = turb(vec2(uv.x*1.5,uv.y*2.0)+distortion*0.17);
		float v = y/r+(drift-0.5)*1.68;
		float edge = abs(v) + (flow-0.5)*1.53 + (distortion-0.5)*1.14;
		float tip = 1.0-smoothstep(0.46,1.0,point.x+(flow-0.5)*0.34);
		float inner = 1.0-smoothstep(0.02,1.04,edge);
		float glow = exp(-1.75*v*v)*0.41;
		color = heat(clamp(inner*0.60+tip*0.38+(drift-0.5)*0.48,0.0,1.0));
		color = mix(vec3(0.65,0.88,1.0),color,smoothstep(0.0,0.37,x));
		alpha = min(1.0,(inner*1.23+glow)*tip)*(1.0-smoothstep(0.92,1.0,point.x));
	} else if (pass_id < 2.5) {
		float a = floor(data.x);
		float b = mod(a+1.0,64.0);
		vec4 raw;
		if (pass_id < 1.5) {
			raw = mix(frame_at(vapor,a,vec2(8.0)),frame_at(vapor,b,vec2(8.0)),fract(data.x));
			color = mix(vec3(0.076,0.06,0.055),vec3(0.53,0.34,0.24),raw.r);
			alpha = sqrt(raw.a)*data.y*0.32;
		} else {
			raw = mix(frame_at(atlas,a,vec2(16.0,4.0)),frame_at(atlas,b,vec2(16.0,4.0)),fract(data.x));
			float temperature = raw.r*0.45+raw.g*0.40+raw.b*0.15;
			color = mix(raw.rgb,heat(temperature+0.22*(1.0-data.z)),0.62);
			// The original upright flipbook touches the bottom edge at full
			// brightness. Taper the foot into the jet instead of flashing squares.
			vec2 norm = (point-vec2(0.5,0.46))*vec2(1.98,2.14);
			float soft = 1.0-smoothstep(0.35,1.0,dot(norm,norm));
			float tail = 1.0-smoothstep(0.42,0.85,point.y);
			color *= vec3(1.0,0.82,0.64);
			alpha = raw.a*data.y*soft*tail*(0.86+data.w*0.14);
		}
		// Prevent the surrounding atlas cells from bleeding at distant zooms.
		vec2 border = smoothstep(vec2(0.0),vec2(0.085),min(point,1.0-point));
		alpha *= border.x*border.y;
	} else {
		vec2 p = point*2.0-1.0;
		alpha = data.y*exp(-dot(p,p)*3.6)*1.5;
		color = heat(mix(0.94,0.54,data.z)+data.w*0.1);
	}
	ALBEDO = color;
	ALPHA = clamp(alpha*envelope,0.0,1.0);
}
"""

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
static var _code: Shader

func setup(run) -> void:
	_fire = run.fire_fx
	_random.seed = 0xFC36
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if not _loop:
		_loop = _pressure_loop()
	_roar.stream = _loop
	_roar.bus = Mix.GUNS
	_roar.volume_db = -70.0
	add_child(_roar)
	if not _batch:
		_batch = _make_batch()
		_code = Shader.new()
		_code.code = JET
		var noise := FastNoiseLite.new()
		noise.seed = 156
		noise.frequency = 0.043
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.fractal_octaves = 5
		noise.fractal_gain = 0.60
		var field := noise.get_seamless_image(192,192)
		field.generate_mipmaps()
		_noise = ImageTexture.create_from_image(field)
	_mat.shader = _code
	_mat.render_priority = 4
	_mat.set_shader_parameter("eddies",_noise)
	_mat.set_shader_parameter("atlas",_fire.flame.texture)
	_mat.set_shader_parameter("vapor",_fire.smoke.texture)
	_mat.set_shader_parameter("axis",Vector3.RIGHT)
	_mat.set_shader_parameter("strength",1.0)
	_mat.set_shader_parameter("reach",0.1)
	_mat.set_shader_parameter("envelope",0.0)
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
	if _pressure <= 0.0:
		_plume.visible = false

static func _make_batch() -> ArrayMesh:
	# Alpha order: dark vapor, animated flame lobes, white jet, sparks.
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for kind in [1,2,0,3]:
		var count: int = [1,11,27,83][kind]
		for i in count:
			for corner in [Vector2(0,0),Vector2(0,1),Vector2(1,0),Vector2(1,0),Vector2(0,1),Vector2(1,1)]:
				mesh.set_uv(corner)
				mesh.set_uv2(Vector2(kind,i))
				mesh.add_vertex(Vector3(corner.x,corner.y,0.0))
	mesh.index()
	return mesh.commit()

func advance(delta:float, firing:bool, muzzle:Vector3, direction:Vector3, reach:float, rank:int) -> void:
	var live := firing and reach > 0.03 and not direction.is_zero_approx()
	if not live and _release <= 0.0:
		return
	_time += delta
	_pressure = move_toward(_pressure, 1.0 if live else 0.0,delta*(26.0 if live else 7.2))
	_release = move_toward(_release, 1.0 if live else 0.0,delta*(24.0 if live else 3.6))
	if _release > 0.0:
		if not _roar.playing:
			_roar.play()
		_roar.pitch_scale = 1.025 + sin(_time*5.15)*0.019-0.026*(rank-1)
		_roar.volume_db = -4.5+linear_to_db(_release)
	else:
		_roar.stop()
	_plume.visible = _priming or _pressure > 0.0
	_mat.set_shader_parameter("envelope",_pressure)
	_mat.set_shader_parameter("timer",_time)
	if live:
		_plume.global_position = muzzle
		_mat.set_shader_parameter("strength",0.94+0.12*(rank-1))
		_mat.set_shader_parameter("axis",direction)
		_mat.set_shader_parameter("reach",reach)
		_traces(delta,muzzle,direction,reach,rank)
	for i in _lights.size():
		var source := _lights[i]
		source.visible = _pressure > 0.0
		if live:
			source.global_position = muzzle + direction * (0.21 if i == 0 else 0.73)*reach
			source.omni_range = 2.65+0.72*i+0.31*rank+0.06*reach
		var flicker := 1.0+0.095*sin(_time*37.35+i*3.5)+0.083*sin(_time*17.79)
		source.light_energy = _pressure*flicker*(2.75+0.7*i+rank*0.38)

func _traces(delta:float, origin:Vector3, axis:Vector3, reach:float, rank:int) -> void:
	_smoke_at -= delta
	_scar_at -= delta
	if reach < 0.3 or _smoke_at > 0.0 or not _fire.ready_to_draw():
		return
	_smoke_at = 0.09
	# Residue rises independently in the world after the player sweeps away.
	var end := origin+axis*reach
	var width := clampf(0.17*reach,0.36,1.65)
	var center := origin.lerp(end,_random.randf_range(0.68,0.96))
	if _fire.sprites.size() < _fire.MAX_SPRITES-12:
		var soot = _fire._smoke_puff(center+Vector3.UP*0.32,Color(0.18,0.15,0.14),width*1.2,0.34,1.46)
		soot.velocity += axis*0.46
		var tongue = _fire._fireball(_fire.small,center-Vector3.UP*0.19,width*1.51,0.57,Color(0.2,0.14,0.11),0.63)
		tongue.velocity = axis*0.72 + Vector3.UP*0.88
		tongue.grow_time = 0.16
		tongue.fade_out = 0.29
		tongue.peak = 0.69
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
