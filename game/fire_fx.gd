extends Node3D
## Fire, explosions and smoke built from fluid-simulation flipbooks (Unity Labs, CC0; see
## game/vfx/CREDITS.md). The timing follows real blasts: a white flash that is gone within a few
## hundredths of a second, a fireball that reaches its size in about a tenth of a second, turns
## orange, then rolls into black smoke that keeps rising and spreading for seconds. Spilt fuel
## keeps burning in separate tongues that die down unevenly under a column of smoke; burning
## scraps thrown out trail smoke and smoulder where they land.

const Assets := preload("res://game/asset_io.gd")

enum Blast { FUEL, ROCKET, EMBER }
enum Mode { FACING, UPRIGHT, FLAT }

const MAX_SPRITES := 220
const MAX_BODY_FLAMES := 14
const LIGHTS := 3
const WIND := Vector3(0.35, 0.0, 0.18)

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords, fog_disabled;

uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(5.0, 5.0);
uniform float frames = 25.0;
uniform float frame = 0.0;
uniform float looped = 0.0;
uniform vec2 size = vec2(1.0, 1.0);
uniform float spin = 0.0;
uniform float flip = 1.0;
uniform int mode = 0;
uniform float opacity = 1.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float heat = 1.0;
// Recolours the cool, smoky part of a fireball: black for burning fuel, grey-brown for a charge.
uniform vec4 smoke_color : source_color = vec4(0.1, 0.1, 0.1, 1.0);
uniform float smoke_mix = 0.0;

varying vec2 cell_uv;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec2 corner = vec2(UV.x - 0.5, 0.5 - UV.y);
	float c = cos(spin);
	float s = sin(spin);
	vec2 turned = vec2(corner.x * c - corner.y * s, corner.x * s + corner.y * c) * size;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	if (mode == 0) {
		// Facing the camera, pulled towards it so the lower half does not cut into the ground.
		vec3 toward = normalize(eye - origin);
		VERTEX = origin + INV_VIEW_MATRIX[0].xyz * turned.x + INV_VIEW_MATRIX[1].xyz * turned.y + toward * max(size.x, size.y) * 0.42;
	} else if (mode == 1) {
		// Upright, turning only about the vertical: flames stand on the ground and lick upwards.
		vec3 toward = eye - origin;
		toward.y = 0.0;
		toward = normalize(toward + vec3(0.0001, 0.0, 0.0));
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), toward));
		VERTEX = origin + right * corner.x * size.x + vec3(0.0, (corner.y + 0.5) * size.y, 0.0) + toward * 0.08;
	} else {
		VERTEX = origin + vec3(turned.x, 0.0, -turned.y);
	}
	cell_uv = vec2(flip < 0.0 ? 1.0 - UV.x : UV.x, UV.y);
}

vec4 cell_color(float index) {
	float row = floor((index + 0.5) / grid.x);
	float column = index - row * grid.x;
	return texture(sheet, (vec2(column, row) + cell_uv) / grid);
}

void fragment() {
	float f = looped > 0.5 ? mod(frame, frames) : clamp(frame, 0.0, frames - 1.0);
	float a = floor(f);
	float b = looped > 0.5 ? mod(a + 1.0, frames) : min(a + 1.0, frames - 1.0);
	vec4 color = mix(cell_color(a), cell_color(b), f - a);
	vec3 rgb = color.rgb * tint.rgb;
	float hot = smoothstep(0.4, 1.0, max(rgb.r, max(rgb.g, rgb.b)));
	float shade = dot(rgb, vec3(0.3, 0.5, 0.2));
	rgb = mix(rgb, smoke_color.rgb * (0.55 + shade * 1.6), smoke_mix * (1.0 - smoothstep(0.18, 0.5, shade)));
	ALBEDO = min(rgb * (1.0 + hot * (heat - 1.0)), vec3(1.0));
	// Feather upright flames where the bright bottom row meets a body or the floor.
	float edge = 1.0;
	if (mode == 1) {
		vec2 foot = vec2((cell_uv.x - .5)*2.1, (cell_uv.y - .63)*2.4);
		edge = (1.0 - smoothstep(.82, 1.03, cell_uv.y)) * (1.0 - smoothstep(.60,1.13, dot(foot,foot)*smoothstep(.4,.86,cell_uv.y)));
		edge *= smoothstep(0.,.075,min(cell_uv.x,1.-cell_uv.x));
	}
	ALPHA = clamp(color.a * tint.a * opacity * edge, 0.0, 1.0);
}
"""


class Sheet:
	var texture: Texture2D
	var grid := Vector2.ONE
	var frames := 1
	var aspect := 1.0


class Sprite:
	var node: MeshInstance3D
	var material: ShaderMaterial
	var sheet: Sheet
	var mode := 0
	var age := 0.0
	var delay := 0.0
	var life := 1.0
	var position := Vector3.ZERO
	var velocity := Vector3.ZERO
	var gravity := 0.0
	var drag := 0.0
	var width := 1.0
	var start_width := 1.0
	var grow_time := 0.1
	var spread := 0.0
	var play_time := 0.0
	var fps := 30.0
	var frame_start := 0.0
	var fade_in := 0.0
	var fade_out := 0.3
	var peak := 1.0
	var spin := 0.0
	var spin_rate := 0.0
	var shrink := 1.0
	var flicker := 0.0
	var phase := 0.0
	var follow: Node3D
	var follow_offset := Vector3.ZERO
	var flying := false
	var trail_clock := 0.0
	var smoke_trail := 0.0
	var thins := false


class Pool:
	var center := Vector3.ZERO
	var radius := 1.0
	var age := 0.0
	var life := 6.0
	var smoke_clock := 0.0
	var light: OmniLight3D
	var phase := 0.0


class Flash:
	var light: OmniLight3D
	var age := 0.0
	var peak := 8.0
	var tail := 2.0
	var tail_time := 0.6
	var follow: Node3D


var camera: Camera3D
var random := RandomNumberGenerator.new()
var big: Sheet
var small: Sheet
var flame: Sheet
var smoke: Sheet
var sprites: Array[Sprite] = []
var pools: Array[Pool] = []
var flashes: Array[Flash] = []
var lights: Array[OmniLight3D] = []
var quad := QuadMesh.new()
var shader := Shader.new()
var body_flames := 0
var embers42 := preload("res://game/embers42.gd").new()


func setup(view: Camera3D, rng: RandomNumberGenerator) -> void:
	camera = view
	# Its own stream: drawing from the run's generator would shift every seeded test.
	random.seed = hash(str(rng.seed) + "fire")
	shader.code = SHADER
	quad.size = Vector2.ONE
	big = _sheet("res://game/vfx/explosion_big.webp", Vector2(5, 5), 25)
	small = _sheet("res://game/vfx/explosion_small.webp", Vector2(5, 5), 25)
	flame = _sheet("res://game/vfx/flame.webp", Vector2(16, 4), 64)
	smoke = _sheet("res://game/vfx/smoke.webp", Vector2(8, 8), 64)
	add_child(embers42)
	embers42.setup(view.global_position-view.global_basis.z*4.,flame.texture,smoke.texture)
	for i in LIGHTS:
		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.omni_attenuation = 1.4
		light.visible = false
		light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(light)
		lights.append(light)


# Decoded once per session: the sheets are large and every run would otherwise pay for them.
static var _textures := {}

func _sheet(path: String, grid: Vector2, frames: int) -> Sheet:
	var sheet := Sheet.new()
	if not _textures.has(path):
		_textures[path] = Assets.texture(path)
	sheet.texture = _textures[path]
	sheet.grid = grid
	sheet.frames = frames
	if sheet.texture != null:
		sheet.aspect = (sheet.texture.get_height() / grid.y) / (sheet.texture.get_width() / grid.x)
	return sheet


func ready_to_draw() -> bool:
	return big != null and big.texture != null and flame.texture != null


# ------------------------------------------------------------------ public effects

## A blast at `at`. FUEL is a drum of fuel: the largest fireball, black smoke, burning spill and
## flaming scraps. ROCKET is a charge: a sharper fireball, grey smoke, dust thrown out along the
## ground. EMBER is a burning body bursting: a small, short fireball and a corpse fire.
func explosion(at: Vector3, radius: float, kind: int) -> void:
	if not ready_to_draw():
		return
	var ground := Vector3(at.x, 0.0, at.z)
	var fuel := kind == Blast.FUEL
	var ember := kind == Blast.EMBER
	var length := 3.4 if fuel else (2.7 if kind == Blast.ROCKET else 1.8)
	var across := radius * (2.25 if fuel else (1.75 if kind == Blast.ROCKET else 1.45))
	var smoky := Color(0.1, 0.095, 0.09) if fuel else (Color(0.5, 0.46, 0.4) if not ember else Color(0.32, 0.3, 0.28))
	var tone := 0.0 if fuel else (0.7 if not ember else 0.45)
	var core := _fireball(big if not ember else small, ground + Vector3.UP * (0.9 if not ember else 0.6), across, length, smoky, tone)
	core.velocity = Vector3.UP * (1.0 if fuel else 0.8)
	# Off-centre lobes, so the cloud has depth instead of reading as one flat card.
	for i in (2 if not ember else 1):
		var side := Vector3(random.randf_range(-1.0, 1.0), 0.0, random.randf_range(-1.0, 1.0)).normalized() * radius * random.randf_range(0.18, 0.32)
		var lobe := _fireball(small if not ember else big, ground + side + Vector3.UP * 0.7, across * random.randf_range(0.55, 0.72), length * 0.85, smoky, tone)
		lobe.delay = random.randf_range(0.03, 0.09)
		lobe.velocity = side * 0.6 + Vector3.UP * random.randf_range(0.9, 1.4)
	if fuel:
		# Burning vapour rolls upward faster than the rest of the cloud.
		var plume := _fireball(small, ground + Vector3.UP * 1.4, across * 0.5, 2.6, smoky, tone)
		plume.delay = 0.1
		plume.velocity = Vector3.UP * 2.4 + WIND
		plume.drag = 0.35
	_flash(ground + Vector3.UP * 1.6, 9.0 if fuel else (7.5 if not ember else 3.5), radius * (3.6 if not ember else 2.4), null)
	_scorch(ground, radius * (1.4 if not ember else 0.9), 32.0 if not ember else 14.0)
	if not ember:
		_dust_ring(ground, radius * (2.4 if kind == Blast.ROCKET else 2.0))
	if fuel:
		_spill(ground, radius * 0.48, random.randf_range(6.0, 9.0))
		for i in 5:
			_scrap(ground + Vector3.UP * 0.6, random.randf_range(3.0, 7.5), random.randf_range(4.0, 7.5))
	elif kind == Blast.ROCKET:
		for i in 2:
			_scrap(ground + Vector3.UP * 0.4, random.randf_range(3.0, 6.0), random.randf_range(3.5, 6.0))
		for i in 3:
			var puff := _smoke_puff(ground + Vector3(random.randf_range(-1, 1), 0.8, random.randf_range(-1, 1)), Color(0.72, 0.68, 0.62), random.randf_range(1.6, 2.4), 0.4, 3.0)
			puff.delay = random.randf_range(0.5, 1.0)
	else:
		for i in 2:
			var spot := ground + Vector3(random.randf_range(-0.4, 0.4), 0.0, random.randf_range(-0.4, 0.4))
			_flame_at(spot, random.randf_range(1.6, 2.2), random.randf_range(1.6, 2.8), 0.1 * i)


## A punctured fuel drum: a jet of flame from the hole that grows until it goes off.
func fuse(body: Node3D, seconds: float) -> void:
	if not ready_to_draw() or not is_instance_valid(body):
		return
	var jet := _flame_at(body.global_position, 1.0, seconds + 0.05, 0.0)
	jet.follow = body
	jet.follow_offset = Vector3(0.0, 0.45, 0.0)
	jet.start_width = 0.7
	jet.width = 1.9
	jet.grow_time = seconds * 0.7
	jet.fade_out = 0.02
	jet.shrink = 1.0
	_flash(body.global_position + Vector3.UP * 1.0, 0.0, 4.5, body, 1.3, seconds + 0.1)
	for i in 3:
		var puff := _smoke_puff(body.global_position + Vector3.UP * 1.1, Color(0.2, 0.19, 0.18), 0.6, 0.35, 1.4)
		puff.delay = i * seconds / 3.0


## A body caught in the flames. The fire rides on it and sinks to the ground when it falls.
func burn_body(body: Node3D, seconds: float) -> void:
	if not ready_to_draw() or body_flames >= MAX_BODY_FLAMES or not is_instance_valid(body):
		return
	body_flames += 1
	for i in 2:
		var tongue := _flame_at(body.global_position, (2.0 if i == 0 else 1.4) * random.randf_range(0.9, 1.1), seconds+.34-.05*i, 0.05 * i)
		tongue.fade_out = .42
		tongue.fps *= .58 if i == 0 else .72
		tongue.flicker = .035
		tongue.grow_time = .47
		tongue.follow = body
		tongue.follow_offset = Vector3(random.randf_range(-0.15, 0.15), 0.1 + 0.3 * i, random.randf_range(-0.15, 0.15))
		tongue.shrink = 0.6
		tongue.set_meta(&"body", i == 0)

func burn_remains(corpse:Node3D, body:Node3D, bulk:float, surface:Callable)->void:
	if not ready_to_draw():return
	# Crossfade the upright sheets into a single GPU batch attached to
	# the torso. Also release these cards promptly for early weapon kills.
	for sprite in sprites:
		if sprite.has_meta(&"body") and sprite.follow==body:
			sprite.follow=null
			sprite.life=minf(sprite.life,sprite.age+.23)
			sprite.fade_out=.24
	embers42.ignite(corpse,body,bulk,surface)


## Light wisps at the actual contact point. Leave the silhouette exposed.
func cooling_body(at: Vector3, bulk: float) -> void:
	if not ready_to_draw() or sprites.size() >= MAX_SPRITES:
		return
	var size := clampf(bulk, .88, 1.55)
	_smoke_puff(at+Vector3.UP*.23, Color("#514c48"), size*.55, .28, 1.12)


## Whether a point stands in burning fuel.
func burning_at(point: Vector3) -> bool:
	for pool in pools:
		if pool.age > pool.life - 0.9:
			continue
		# The burning patch shrinks with the flames as the fuel is used up.
		var fuel := 1.0 - smoothstep(pool.life * 0.55, pool.life, pool.age)
		if Vector2(point.x - pool.center.x, point.z - pool.center.z).length() < pool.radius * lerpf(0.55, 1.05, fuel):
			return true
	return false


## One of each kind of card and the lights, drawn once at load so nothing compiles mid-fight.
func warm(at: Vector3) -> Array[Node]:
	var made: Array[Node] = []
	if not ready_to_draw():
		return made
	for sheet in [big, small, flame, smoke]:
		for mode in [Mode.FACING, Mode.UPRIGHT, Mode.FLAT]:
			var card := _card(sheet, mode, 0)
			card.node.global_position = at
			made.append(card.node)
			sprites.erase(card)
	for light in lights:
		light.visible = true
		light.global_position = at + Vector3.UP
		light.light_energy = 0.01
	get_tree().create_timer(0.2, false).timeout.connect(func():
		for light in lights:
			if not _light_busy(light):
				light.visible = false)
	return made


func clear() -> void:
	if embers42.multimesh!=null:embers42.clear()
	for sprite in sprites:
		if is_instance_valid(sprite.node):
			sprite.node.queue_free()
	sprites.clear()
	pools.clear()
	flashes.clear()
	body_flames = 0
	for light in lights:
		light.visible = false


# ------------------------------------------------------------------ pieces

func _card(sheet: Sheet, mode: int, priority: int) -> Sprite:
	var sprite := Sprite.new()
	sprite.sheet = sheet
	sprite.mode = mode
	sprite.node = MeshInstance3D.new()
	sprite.node.mesh = quad
	sprite.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	sprite.node.custom_aabb = AABB(Vector3(-7, -1, -7), Vector3(14, 14, 14))
	sprite.material = ShaderMaterial.new()
	sprite.material.shader = shader
	sprite.material.render_priority = priority
	sprite.material.set_shader_parameter("sheet", sheet.texture)
	sprite.material.set_shader_parameter("grid", sheet.grid)
	sprite.material.set_shader_parameter("frames", float(sheet.frames))
	sprite.material.set_shader_parameter("mode", mode)
	sprite.material.set_shader_parameter("flip", -1.0 if random.randf() < 0.5 else 1.0)
	sprite.material.set_shader_parameter("opacity", 0.0)
	sprite.node.material_override = sprite.material
	add_child(sprite.node)
	sprite.phase = random.randf() * TAU
	if sprites.size() >= MAX_SPRITES:
		_retire(sprites[0])
		sprites.remove_at(0)
	sprites.append(sprite)
	return sprite


func _fireball(sheet: Sheet, at: Vector3, across: float, length: float, smoky: Color, tone: float) -> Sprite:
	var ball := _card(sheet, Mode.FACING, 3)
	ball.position = at
	ball.width = across
	ball.start_width = across * 0.92
	ball.grow_time = 0.12
	# The cooling cloud keeps spreading and thins out as it does.
	ball.spread = across * 0.12
	ball.thins = true
	ball.play_time = length
	ball.life = length
	ball.fade_out = length * 0.3
	ball.drag = 0.55
	ball.spin = random.randf() * TAU
	ball.spin_rate = random.randf_range(-0.12, 0.12)
	ball.material.set_shader_parameter("heat", 1.12)
	ball.material.set_shader_parameter("smoke_color", smoky)
	ball.material.set_shader_parameter("smoke_mix", tone)
	return ball


func _smoke_puff(at: Vector3, shade: Color, across: float, peak: float, life: float) -> Sprite:
	var puff := _card(smoke, Mode.FACING, 1)
	puff.position = at
	puff.width = across * 2.6
	puff.start_width = across
	puff.grow_time = life * 0.9
	puff.velocity = Vector3.UP * random.randf_range(1.1, 1.6) + WIND
	puff.drag = 0.25
	puff.fps = random.randf_range(14.0, 20.0)
	puff.frame_start = random.randf() * smoke.frames
	puff.life = life
	puff.fade_in = 0.25
	puff.fade_out = life * 0.65
	puff.peak = peak
	puff.spin = random.randf() * TAU
	puff.spin_rate = random.randf_range(-0.25, 0.25)
	puff.material.set_shader_parameter("tint", shade)
	return puff


func _flame_at(at: Vector3, across: float, life: float, delay: float) -> Sprite:
	var tongue := _card(flame, Mode.UPRIGHT, 2)
	tongue.position = at
	tongue.width = across
	tongue.start_width = 0.0
	tongue.grow_time = 0.35
	tongue.fps = random.randf_range(26.0, 34.0)
	tongue.frame_start = random.randf() * flame.frames
	tongue.life = life
	tongue.delay = delay
	tongue.fade_in = 0.12
	tongue.fade_out = minf(1.2, life * 0.35)
	tongue.shrink = 0.5
	tongue.flicker = 0.07
	tongue.material.set_shader_parameter("heat", 1.15)
	return tongue


func _scorch(at: Vector3, radius: float, life: float) -> void:
	var mark := _card(smoke, Mode.FLAT, -3)
	mark.position = at + Vector3.UP * 0.025
	mark.width = radius * 2.0
	mark.start_width = radius * 1.2
	mark.grow_time = 0.15
	mark.fps = 0.0
	mark.frame_start = float(random.randi_range(16, 40))
	mark.spin = random.randf() * TAU
	mark.life = life
	mark.fade_in = 0.08
	mark.fade_out = life * 0.25
	mark.peak = 0.9
	mark.material.set_shader_parameter("tint", Color(0.05, 0.04, 0.035))


func _dust_ring(at: Vector3, radius: float) -> void:
	for i in 2:
		var dust := _card(smoke, Mode.FLAT, -2)
		dust.position = at + Vector3.UP * (0.05 + 0.02 * i)
		dust.width = radius * 2.0 * (1.0 if i == 0 else 0.75)
		dust.start_width = radius * 0.4
		dust.grow_time = 0.16 + 0.06 * i
		dust.fps = 10.0
		dust.frame_start = random.randf() * smoke.frames
		dust.spin = random.randf() * TAU
		dust.spin_rate = 0.4
		dust.life = 0.9 + 0.3 * i
		dust.fade_out = dust.life * 0.85
		dust.peak = 0.62
		dust.material.set_shader_parameter("tint", Color(0.86, 0.79, 0.68))


func _spill(at: Vector3, radius: float, life: float) -> void:
	var pool := Pool.new()
	pool.center = at
	pool.radius = radius
	pool.life = life
	pool.phase = random.randf() * TAU
	# A burning pool keeps one light free for the next blast's flash.
	pool.light = _borrow_light(1)
	if pool.light != null:
		pool.light.light_color = Color(1.0, 0.55, 0.22)
		pool.light.omni_range = 7.5
		pool.light.global_position = at + Vector3.UP * 1.2
	pools.append(pool)
	for i in 7:
		var reach := sqrt(random.randf()) * radius
		var spot := at + Vector3(reach, 0.0, 0.0).rotated(Vector3.UP, random.randf() * TAU)
		# Tongues near the middle burn taller and longer; the edge burns out first.
		var middle := 1.0 - reach / maxf(radius, 0.01)
		_flame_at(spot, lerpf(2.0, 3.4, middle) * random.randf_range(0.85, 1.1), life * lerpf(0.78, 1.0, middle) * random.randf_range(0.92, 1.0), 0.05 + reach * 0.12)


func _scrap(at: Vector3, speed: float, lift: float) -> void:
	var chunk := _flame_at(at, 1.0, random.randf_range(2.0, 4.0), 0.0)
	var heading := Vector3(1, 0, 0).rotated(Vector3.UP, random.randf() * TAU)
	chunk.velocity = heading * speed + Vector3.UP * lift
	chunk.gravity = 9.8
	chunk.flying = true
	chunk.grow_time = 0.05
	chunk.start_width = 1.0
	chunk.shrink = 0.4
	chunk.smoke_trail = 0.07


func _flash(at: Vector3, peak: float, reach: float, follow: Node3D, tail := 2.4, tail_time := 0.7) -> void:
	var light := _borrow_light()
	if light == null:
		light = _take_pool_light()
	if light == null:
		return
	var flash := Flash.new()
	flash.light = light
	flash.peak = peak
	flash.tail = tail
	flash.tail_time = tail_time
	flash.follow = follow
	light.omni_range = reach
	light.global_position = at
	light.light_color = Color(1.0, 0.86, 0.62)
	flashes.append(flash)


# A free light, if more than `keep_free` are free.
func _borrow_light(keep_free := 0) -> OmniLight3D:
	var free: Array[OmniLight3D] = []
	for light in lights:
		if not _light_busy(light):
			free.append(light)
	if free.size() <= keep_free:
		return null
	free[0].visible = true
	free[0].light_energy = 0.0
	return free[0]


# A flash matters more than a pool's glow: take the light of the oldest burning pool.
func _take_pool_light() -> OmniLight3D:
	for pool in pools:
		if pool.light != null:
			var light := pool.light
			pool.light = null
			light.visible = true
			light.light_energy = 0.0
			return light
	return null


func _light_busy(light: OmniLight3D) -> bool:
	for flash in flashes:
		if flash.light == light:
			return true
	for pool in pools:
		if pool.light == light:
			return true
	return false


func _retire(sprite: Sprite) -> void:
	if sprite.has_meta(&"body") and sprite.get_meta(&"body"):
		body_flames = maxi(0, body_flames - 1)
	if is_instance_valid(sprite.node):
		sprite.node.queue_free()


# ------------------------------------------------------------------ simulation

func _process(delta: float) -> void:
	if sprites.is_empty() and pools.is_empty() and flashes.is_empty():
		return
	_advance_flashes(delta)
	_advance_pools(delta)
	for i in range(sprites.size() - 1, -1, -1):
		var sprite := sprites[i]
		if sprite.delay > 0.0:
			sprite.delay -= delta
			sprite.node.visible = false
			continue
		sprite.node.visible = true
		sprite.age += delta
		if sprite.age >= sprite.life:
			_retire(sprite)
			sprites.remove_at(i)
			continue
		_advance_sprite(sprite, delta)


func _advance_sprite(sprite: Sprite, delta: float) -> void:
	var age := sprite.age
	if sprite.follow != null:
		if is_instance_valid(sprite.follow) and sprite.follow.is_visible_in_tree():
			sprite.position = sprite.follow.global_position + sprite.follow_offset
			if sprite.has_meta(&"body"):
				sprite.position.y -= sprite.follow_offset.y * (1.0-smoothstep(0.0,.55,sprite.life-age))
		else:
			# What it rode on is gone: the flame sinks to the ground and burns out there.
			sprite.follow = null
			sprite.position.y = 0.0
			sprite.life = minf(sprite.life, age + random.randf_range(1.2, 2.4))
			sprite.fade_out = minf(sprite.fade_out, sprite.life - age)
	elif sprite.flying:
		sprite.velocity.y -= sprite.gravity * delta
		sprite.position += sprite.velocity * delta
		sprite.trail_clock -= delta
		if sprite.trail_clock <= 0.0:
			sprite.trail_clock = sprite.smoke_trail
			_smoke_puff(sprite.position, Color(0.18, 0.17, 0.16), 0.3, 0.45, 0.9)
		if sprite.position.y <= 0.0 and sprite.velocity.y < 0.0:
			sprite.position.y = 0.0
			sprite.flying = false
			sprite.velocity = Vector3.ZERO
			sprite.width = random.randf_range(1.4, 2.0)
	else:
		sprite.velocity *= maxf(0.0, 1.0 - sprite.drag * delta)
		sprite.position += sprite.velocity * delta
	sprite.spin += sprite.spin_rate * delta
	sprite.node.global_position = sprite.position

	var grown := 1.0 - exp(-age / maxf(sprite.grow_time, 0.001) * 2.3)
	var across := lerpf(sprite.start_width, sprite.width, grown) + sprite.spread * age
	if sprite.shrink < 1.0:
		across *= lerpf(1.0, sprite.shrink, smoothstep(0.0, 1.0, age / sprite.life))
	if sprite.flicker > 0.0:
		across *= 1.0 + sprite.flicker * (sin(age * 13.0 + sprite.phase) * 0.6 + sin(age * 31.0 + sprite.phase * 2.0) * 0.4)
	var tall := across * sprite.sheet.aspect
	if sprite.mode == Mode.UPRIGHT:
		# A dying flame gets shorter faster than it gets narrower.
		var left := clampf((sprite.life - age) / maxf(sprite.fade_out, 0.001), 0.0, 1.0)
		tall *= lerpf(0.45, 1.0, left)
	sprite.material.set_shader_parameter("size", Vector2(across, tall))
	sprite.material.set_shader_parameter("spin", sprite.spin)

	var frame: float
	if sprite.play_time > 0.0:
		# Fast through the flash and fireball, slow through the smoke: the sheet's own pacing
		# is replayed on a square-root clock, roughly how a real fireball cools.
		frame = (sprite.sheet.frames - 1) * sqrt(clampf(age / sprite.play_time, 0.0, 1.0))
		sprite.material.set_shader_parameter("looped", 0.0)
	else:
		frame = sprite.frame_start + age * sprite.fps
		sprite.material.set_shader_parameter("looped", 1.0)
	sprite.material.set_shader_parameter("frame", frame)

	var shown := sprite.peak
	if sprite.fade_in > 0.0:
		shown *= clampf(age / sprite.fade_in, 0.0, 1.0)
	if sprite.thins:
		shown *= lerpf(1.0, 0.68, smoothstep(0.22, 0.55, age / sprite.life))
	var remaining := sprite.life - age
	if remaining < sprite.fade_out:
		shown *= pow(clampf(remaining / maxf(sprite.fade_out, 0.001), 0.0, 1.0), 1.4)
	sprite.material.set_shader_parameter("opacity", shown)


func _advance_flashes(delta: float) -> void:
	for i in range(flashes.size() - 1, -1, -1):
		var flash := flashes[i]
		flash.age += delta
		var age := flash.age
		if flash.follow != null and is_instance_valid(flash.follow):
			flash.light.global_position = flash.follow.global_position + Vector3.UP * 1.0
		# A white spike gone in hundredths of a second, then the orange glow of the fireball.
		var spike := flash.peak * exp(-age / 0.06)
		var glow := flash.tail * exp(-maxf(0.0, age - 0.05) / maxf(flash.tail_time * 0.4, 0.01))
		if flash.peak <= 0.0:
			glow = flash.tail * smoothstep(0.0, flash.tail_time, age) * (0.8 + 0.2 * sin(age * 40.0))
		flash.light.light_energy = spike + glow
		flash.light.light_color = Color(1.0, 0.92, 0.78).lerp(Color(1.0, 0.5, 0.18), clampf(age / 0.25, 0.0, 1.0))
		if age > flash.tail_time + 0.05 and (flash.peak <= 0.0 or glow < 0.05):
			flash.light.visible = false
			flashes.remove_at(i)


func _advance_pools(delta: float) -> void:
	for i in range(pools.size() - 1, -1, -1):
		var pool := pools[i]
		pool.age += delta
		if pool.age >= pool.life:
			if pool.light != null:
				pool.light.visible = false
			pools.remove_at(i)
			continue
		var fuel := 1.0 - smoothstep(pool.life * 0.55, pool.life, pool.age)
		if pool.light != null:
			var t := pool.age * 1.0 + pool.phase
			var flutter := 0.72 + 0.16 * sin(t * 17.3) + 0.08 * sin(t * 29.1 + 1.3) + 0.04 * sin(t * 47.7)
			pool.light.light_energy = 2.2 * fuel * flutter * smoothstep(0.0, 0.3, pool.age)
		# Burning fuel sends up thick black smoke; less as it dies down.
		pool.smoke_clock -= delta
		if pool.smoke_clock <= 0.0 and pool.age > 0.5:
			pool.smoke_clock = lerpf(0.42, 0.2, fuel)
			var spot := pool.center + Vector3(random.randf_range(-1, 1), 0.0, random.randf_range(-1, 1)) * pool.radius * 0.6
			_smoke_puff(spot + Vector3.UP * 1.8, Color(0.13, 0.125, 0.12), lerpf(0.7, 1.3, fuel), lerpf(0.26, 0.46, fuel), random.randf_range(3.2, 4.4))
