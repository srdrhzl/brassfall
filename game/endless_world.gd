extends Node3D

const Mix32 := preload("res://game/mix32.gd")
## An endless survival world, streamed in 24 m chunks around a focus point.
##
## Every chunk is generated from the map seed and its grid key, so the same place always
## looks the same while it is loaded, and the world never ends. Each chunk batches its
## geometry into a handful of MultiMesh draws, adds bullet colliders for its landmarks
## and registers walk obstacles in a 4 m grid that fighters query when they move.
## The world also owns the map's light, fog, weather, street lamps and ambience.

const ProjectileSurfaces := preload("res://game/projectile_surfaces.gd")
const Woodland21 := preload("res://game/woodland21.gd")
const Finish := preload("res://game/landscape_finish.gd")
const GroundPhotos := preload("res://game/ground_photos.gd")
const ModelKit := preload("res://game/model_kit.gd")
const PlantKit := preload("res://game/plant_kit.gd")
# Scanned models used as landmarks and litter, with how far each recolours to the
# instance colour (rocks take the map's stone colours; the rest keep their photographed look).
const MODEL_TINTS := {
	"rock_a": 0.8, "rock_b": 0.8, "rock_c": 0.8, "stump_a": 0.0, "stump_b": 0.0,
	"barrier_striped": 0.0, "barrier_plain": 0.0, "crate": 0.0, "drum": 0.0, "lpg": 0.0,
	"tyre": 0.0, "trashbag": 0.0, "utility_a": 0.0, "utility_b": 0.0, "hydrant": 0.0,
}

const CHUNK := 24.0
const TILE := 48.0
const TILES := 5
const CELL := 4.0
const OBSTACLE_MARGIN := 1.0
const EMPTY_LIST := []
const CLEAR_START := 9.0
const LAMP_LIGHTS := 4
const BLOCK := 48.0
const ROAD_HALF := 5.0
const WALK_HALF := 7.0

const GROUND_SHADER := """
shader_type spatial;
uniform vec4 base_a : source_color;
uniform vec4 base_b : source_color;
uniform vec4 accent : source_color;
uniform int style = 0;
uniform float wet = 0.0;
uniform float grid_power = 1.0;
uniform float detail = 0.6;
// Photographed ground (ambientCG): albedo rgb = colour * occlusion, a = height;
// surface rg = tangent normal, b = roughness. Up to three materials per map.
uniform bool textured = false;
uniform sampler2D albedo_a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D albedo_b : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_b : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D albedo_c : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_c : filter_linear_mipmap_anisotropic, repeat_enable;
// Metres one repeat of each photo covers, so pebbles and cracks keep their real size.
uniform vec3 span = vec3(2.0, 2.0, 2.0);
// Each photo's own mean colour: the photo keeps its detail and the map keeps its palette.
uniform vec3 mean_a = vec3(0.4);
uniform vec3 mean_b = vec3(0.4);
uniform vec3 mean_c = vec3(0.4);
// Colour balance of each photo: lets photos shot in different light sit together.
uniform vec3 gain_a = vec3(1.0);
uniform vec3 gain_b = vec3(1.0);
uniform vec3 gain_c = vec3(1.0);
// 0 shows the photos as shot, 1 recolours them fully to the map palette.
uniform float grade = 0.5;
uniform float relief = 1.0;
varying vec2 world;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) { v += a * noise(p); p = p * 2.03 + vec2(17.0, 9.0); a *= 0.5; }
	return v;
}
// One material read twice, the second copy turned a quarter and scaled, crossfaded by a slow
// noise: the eye stops finding the repeat. The turned normal is turned back.
void layer(sampler2D albedo, sampler2D surface, vec2 p, float metres, float swap, out vec4 colour, out vec3 bump) {
	vec2 uv = p / metres;
	vec2 turned = vec2(uv.y, -uv.x) * 0.73 + vec2(0.37, 0.61);
	vec4 c1 = texture(albedo, uv);
	vec4 c2 = texture(albedo, turned);
	vec3 s1 = texture(surface, uv).rgb;
	vec3 s2 = texture(surface, turned).rgb;
	s2.xy = vec2(1.0 - s2.y, s2.x);
	// Height decides the seam, so pebbles of one copy sit on top of the other's dirt.
	float w = clamp((swap - 0.5) * 3.0 + (c2.a - c1.a) * 1.5 + 0.5, 0.0, 1.0);
	colour = mix(c1, c2, w);
	// The maps are read raw: the compatibility renderer does not linearise run-time loaded
	// textures, so the photo is decoded here the same way on every renderer.
	colour.rgb = pow(colour.rgb, vec3(2.2));
	bump = mix(s1, s2, w);
}
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	vec2 p = world;
	float broad = fbm(p * 0.045);
	float mid = noise(p * 0.37);
	float grain = noise(p * 13.0);
	vec3 palette = mix(base_a.rgb, base_b.rgb, smoothstep(0.22, 0.78, broad * 0.8 + mid * 0.3));
	vec3 color = palette * (0.93 + grain * 0.12);
	float rough = 0.95;
	float spec = 0.3;
	vec3 emit = vec3(0.0);
	vec3 bump = vec3(0.5, 0.5, 0.95);
	// Where the second (and for the suburb the third) material shows.
	float mask_b = 0.0;
	float mask_c = 0.0;
	float road = 0.0;
	float packed = 0.0;
	float bare = 0.0;
	float crust = 0.0;
	float walk = 0.0;
	vec2 d = abs(mod(p + 24.0, 48.0) - 24.0);
	float near_road = min(d.x, d.y);
	if (style == 0) {
		road = p.y - (0.22 * p.x + 9.0 * sin(p.x * 0.035));
		packed = 1.0 - smoothstep(2.6, 4.2, abs(road) + 1.3 * (mid - 0.5));
		mask_b = smoothstep(0.42, 0.68, fbm(p * 0.07 + 7.0)) * (1.0 - packed);
	} else if (style == 1) {
		// Some 6 m slabs were dug up and patched with asphalt.
		mask_b = step(0.83, hash(floor(p / 6.0) + 5.0));
	} else if (style == 2) {
		mask_b = smoothstep(0.38, 0.66, fbm(p * 0.08 + 4.0));
	} else if (style == 3) {
		bare = smoothstep(0.66, 0.80, fbm(p * 0.07 + 11.0));
		mask_b = bare;
	} else if (style == 4) {
		mask_b = 1.0 - smoothstep(4.95, 5.05, near_road);
		walk = (1.0 - smoothstep(6.95, 7.05, near_road)) * (1.0 - mask_b);
		mask_c = walk;
	} else if (style == 5) {
		crust = smoothstep(0.62, 0.86, fbm(p * 0.09 + 13.0));
		mask_b = crust;
	} else if (style == 6) {
		// Olive grove: dry grass, greener hollows and a winding stony path every 70 m. The same
		// curves are in endless_world.gd (grove_path, grove_lush), so grass and trees follow them.
		float bend = 0.28 * p.x + 7.0 * sin(p.x * 0.045) + 3.0 * sin(p.x * 0.11 + 1.3);
		float slope = 0.28 + 0.315 * cos(p.x * 0.045) + 0.33 * cos(p.x * 0.11 + 1.3);
		road = (mod(p.y - bend + 35.0, 70.0) - 35.0) / sqrt(1.0 + slope * slope);
		float width = 1.35 + 0.3 * sin(p.x * 0.07 + 0.6);
		packed = 1.0 - smoothstep(width - 0.45, width + 0.35, abs(road) + 0.6 * (mid - 0.5));
		float wx = p.x + 6.0 * sin(p.y * 0.061 + 1.0) + 3.0 * sin(p.y * 0.137 + p.x * 0.05);
		float wz = p.y + 6.0 * sin(p.x * 0.057 + 2.0) + 3.0 * sin(p.x * 0.149 - p.y * 0.04);
		float lush = sin(wx * 0.052 + wz * 0.031) + sin(wz * 0.067 - wx * 0.024 + 1.3) + 0.6 * sin(wx * 0.11 + wz * 0.09 + 0.4) + 0.4 * sin(wx * 0.19 - wz * 0.17);
		mask_b = smoothstep(0.15, 1.1, lush + (broad - 0.5) * 0.9 + (fbm(p * 0.31 + 5.0) - 0.5) * 0.9) * (1.0 - packed);
		// Bare earth shows through the dry grass in patches, as on a grazed hillside.
		float bare = smoothstep(0.56, 0.78, fbm(p * 0.11 + 9.0) + (mid - 0.5) * 0.25) * (1.0 - mask_b) * 0.9;
		mask_c = max(packed, bare);
	}
	if (textured) {
		float swap = smoothstep(0.3, 0.7, noise(p * 0.13 + 31.0));
		vec4 ca;
		vec3 sa;
		layer(albedo_a, surface_a, p, span.x, swap, ca, sa);
		ca.rgb *= gain_a;
		vec4 cb = ca;
		vec3 sb = sa;
		if (mask_b > 0.001) {
			layer(albedo_b, surface_b, p, span.y, swap, cb, sb);
			cb.rgb *= gain_b;
		}
		// A soft mask is sharpened by height: the higher material wins the border.
		float mb = mask_b;
		if (mb > 0.001 && mb < 0.999) mb = clamp((mb - 0.5) * 2.5 + (cb.a - ca.a) * 1.2 + 0.5, 0.0, 1.0);
		vec3 photo = mix(ca.rgb, cb.rgb, mb);
		vec3 mean = mix(mean_a * gain_a, mean_b * gain_b, mb);
		bump = mix(sa, sb, mb);
		if (mask_c > 0.001) {
			vec4 cc;
			vec3 sc;
			layer(albedo_c, surface_c, p, span.z, swap, cc, sc);
			cc.rgb *= gain_c;
			// The path's stones win its ragged edge over the grass.
			float mc = mask_c;
			if (style == 6 && mc < 0.999) mc = clamp((mc - 0.5) * 2.2 + (cc.a - 0.5) * 0.9 + 0.5, 0.0, 1.0);
			photo = mix(photo, cc.rgb, mc);
			mean = mix(mean, mean_c * gain_c, mc);
			bump = mix(bump, sc, mc);
		}
		// Keep the photo's detail around the map's palette, with a slow tone drift.
		vec3 graded = photo / max(mean, vec3(0.03)) * palette;
		color = mix(photo, graded, grade) * (0.9 + broad * 0.2);
		rough = bump.z;
	} else {
		color = mix(color, base_b.rgb, mask_b * 0.4);
	}
	if (style == 0) {
		color = mix(color, color * vec3(1.08, 1.04, 1.0), packed * 0.4);
		float rut = 1.0 - smoothstep(0.10, 0.32, abs(abs(road) - 0.95) + (grain - 0.5) * 0.16);
		color *= 1.0 - rut * packed * 0.25;
	} else if (style == 1) {
		vec2 cell = p / 6.0;
		vec2 f = fract(cell);
		float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)) * 6.0;
		color *= 0.9 + hash(floor(cell)) * 0.14;
		color *= mix(0.55, 1.0, smoothstep(0.02, 0.07, edge));
		float oil = smoothstep(0.70, 0.80, noise(p * 0.21 + 3.0));
		color = mix(color, color * 0.42, oil * 0.75);
		rough = mix(rough, 0.45, oil * 0.6);
		float lane = abs(fract(p.x / 30.0 + 0.5) - 0.5) * 30.0;
		float paint = (1.0 - smoothstep(0.10, 0.16, lane)) * step(0.45, fract(p.y / 5.0));
		// Worn paint: the photo's own grain eats into it.
		paint *= smoothstep(0.25, 0.55, grain + bump.z * 0.4);
		color = mix(color, accent.rgb, paint * 0.8);
	} else if (style == 2) {
		float soot = smoothstep(0.35, 0.8, fbm(p * 0.09 + 4.0));
		color = mix(color, color * 0.55, soot);
		// Sparse smouldering spots, each a ragged disc in its own 1.4 m cell.
		vec2 cell = floor(p * 0.7);
		vec2 local = fract(p * 0.7) - 0.5;
		float ember = step(0.94, hash(cell)) * (1.0 - smoothstep(0.05, 0.16 + 0.12 * noise(p * 4.0), length(local)));
		float pulse = 0.55 + 0.45 * sin(TIME * 2.6 + hash(cell + 3.0) * 6.283);
		emit = accent.rgb * ember * pulse * 1.6;
		color = mix(color, accent.rgb * 0.25, ember * 0.7);
		float char_ring = step(0.94, hash(cell)) * (1.0 - smoothstep(0.16, 0.42, length(local)));
		color *= 1.0 - char_ring * 0.35;
	} else if (style == 3) {
		float drift = smoothstep(0.35, 0.68, fbm(p * 0.11 + vec2(3.0)));
		color *= mix(0.86, 1.085, drift);
		float sparkle = step(0.985, hash(floor(p * 18.0))) * 0.35 * (1.0 - bare);
		color += sparkle;
		if (!textured) color = mix(color, accent.rgb * (0.7 + grain * 0.3), bare);
		float track = p.y - (0.18 * p.x + 11.0 * sin(p.x * 0.03));
		float rut = 1.0 - smoothstep(0.12, 0.34, abs(abs(track) - 1.0));
		color *= 1.0 - rut * 0.16;
		spec = 0.5;
		rough = min(rough, 0.7);
	} else if (style == 4) {
		float road_mask = mask_b;
		float curb = (1.0 - smoothstep(0.0, 0.18, abs(near_road - 5.0)));
		if (!textured) {
			vec3 asphalt = vec3(0.085, 0.09, 0.095) * (0.8 + grain * 0.3 + mid * 0.15);
			vec3 slab = vec3(0.30, 0.30, 0.29) * (0.82 + grain * 0.2);
			color = mix(color, slab, walk);
			color = mix(color, asphalt, road_mask);
		}
		// Pavement slabs 2 m long, kerb stone, then the road.
		color *= 1.0 - walk * (1.0 - smoothstep(0.02, 0.07, abs(fract(max(d.x, d.y) / 2.0) - 0.5))) * 0.35;
		color = mix(color, vec3(0.42, 0.41, 0.39), curb * 0.8);
		float along_x = (1.0 - step(5.0, d.y)) * step(5.0, d.x);
		float along_z = (1.0 - step(5.0, d.x)) * step(5.0, d.y);
		float dash = along_x * (1.0 - smoothstep(0.08, 0.13, d.y)) * step(0.5, fract(p.x / 4.0));
		dash += along_z * (1.0 - smoothstep(0.08, 0.13, d.x)) * step(0.5, fract(p.y / 4.0));
		dash *= smoothstep(0.2, 0.5, grain + bump.z * 0.4);
		color = mix(color, accent.rgb * 0.75, clamp(dash, 0.0, 1.0) * 0.85);
		if (!textured) rough = mix(0.95, 0.55, road_mask + walk * 0.5);
	} else if (style == 6) {
		// Two worn wheel tracks along the path, and the dry grass bleached by the sun.
		float rut = 1.0 - smoothstep(0.08, 0.3, abs(abs(road) - 0.55) + (grain - 0.5) * 0.14);
		color *= 1.0 - rut * packed * 0.16;
		// Broad light and dark drifts, as grass of different age and density gives from above.
		color *= 0.84 + broad * 0.32;
	} else if (style == 5) {
		float ripple = sin(p.x * 1.6 + p.y * 0.55 + fbm(p * 0.25) * 7.0);
		color *= 0.94 + 0.06 * ripple * (1.0 - crust);
		float dune = smoothstep(0.55, 0.9, fbm(p * 0.035 + 5.0));
		color = mix(color, color * 1.08, dune * 0.5);
		if (!textured) color = mix(color, accent.rgb, crust * 0.55);
	}
	if (wet > 0.0) {
		// Rain fills the low spots of the photo first.
		float low = textured ? (1.0 - bump.z) * 0.08 : 0.0;
		float puddle = smoothstep(0.60, 0.66, fbm(p * 0.13 + 21.0) + low);
		color *= mix(1.0, 0.6, wet);
		color = mix(color, color * 0.45, puddle * wet);
		rough = mix(rough, 0.32, wet * 0.6);
		rough = mix(rough, 0.03, puddle * wet);
		spec = mix(spec, 0.75, wet);
		bump = mix(bump, vec3(0.5, 0.5, 0.0), puddle * wet);
		// Cracked reflections and asynchronous ripples stay fixed in world space.
		vec2 tile = p * 1.55;
		float phase = fract(TIME * 1.27 + hash(floor(tile)) * 5.0);
		float radius = length(fract(tile) - 0.5);
		float ring = (1.0 - smoothstep(0.0, 0.039, abs(radius - phase * 0.46))) * (1.0 - phase);
		float film = 0.28 + 0.72 * puddle;
		float shine = 0.50 + (grain - 0.5) * 0.23 + (mid - 0.5) * 0.63;
		float sheen = noise(vec2(dot(p, vec2(0.77,-0.64)) * 1.6, dot(p, vec2(0.64,0.77)) * 0.24));
		emit += vec3(0.06, 0.116, 0.156) * (0.15 + film * (shine * 0.48 + sheen * 0.58) * (0.28 + grid_power * 0.72));
		emit += vec3(0.062, 0.11, 0.15) * film * ring;
		color += vec3(0.025, 0.065, 0.09) * shine;
	}
	// Cloud shadows and broken light are locked to world coordinates across chunk seams.
	float cloud = noise(p*.064+vec2(8.4,2.9))*.62 + broad*.26 + mid*.12;
	float shade = (style == 4 ? .085 : .23)*(1.-smoothstep(.20,.73,cloud));
	if (style == 2 || style == 6) {
		shade += .14*(1.-smoothstep(.23,.72,mid*.48+cloud*.52));
	}
	color *= vec3(1.0)-vec3(1.12,.94,.65)*shade;
	ALBEDO = color;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = emit;
	if (textured) {
		NORMAL_MAP = vec3(bump.xy, 1.0);
		NORMAL_MAP_DEPTH = relief;
	}
}
"""

const GLOW_SHADER := """
shader_type spatial;
render_mode unshaded;
uniform float energy = 2.4;
void fragment() {
	ALBEDO = COLOR.rgb * energy;
}
"""

class Obstacle:
	var owner_key: Vector2i
	var last_query := 0
	var center: Vector2
	var half: Vector2
	var axis := Vector2.RIGHT
	var side := Vector2.DOWN
	var round := true
	var reach := 0.0

class Chunk:
	var key: Vector2i
	var sites: Array = []
	var node: Node3D
	var obstacles: Array[Obstacle] = []
	var cells := {}
	var lamps := PackedVector3Array()
	var spots := PackedVector3Array()
	var bodies := {}

class Batch:
	var parts := {}
	var draws := {}
	func add(kind: StringName, pose: Transform3D, color: Color) -> void:
		var group: Array = parts.get(kind, EMPTY_LIST)
		if group.is_empty():
			group = [[], PackedColorArray()]
			parts[kind] = group
		group[0].append(pose)
		group[1].append(color)

var map: Dictionary = {}
var breakage: RefCounted
var seed_value := 1
var focus := Vector3.ZERO
var view_radius := 40.0
var chunks := {}
var queue: Array[Vector2i] = []
var cells := {}
var ground_tiles: Array[MeshInstance3D] = []
var ground_anchor := Vector2i(2147483647, 2147483647)
var ground_material: ShaderMaterial
var environment: Environment
var sun: DirectionalLight3D
var lamp_lights: Array[OmniLight3D] = []
var blackout_active := false
var quality := 1
var lamp_clock := 0.0
var flicker := 0.0
var flash := 0.0
var flash_pulse := 0.0
var lightning_clock := 9.0
var thunder_delay := -1.0
var thunder: AudioStreamPlayer
var ambience: AudioStreamPlayer
var base_sun := 1.0
var base_ambient := 1.0
var base_sky := Color.BLACK
var emitters: Array[GPUParticles3D] = []
var random := RandomNumberGenerator.new()
var style := 0
var chunk_loaded: Callable
var chunk_unloaded: Callable
var audio := true
var _center := Vector2i(2147483647, 2147483647)
var _reach := -1
var _build_frame := -1
var _detour_query := 0
var _shared := {}
var _dry_keys: Array[StringName] = []
var _green_keys: Array[StringName] = []
static var _sounds := {}


func setup(entry: Dictionary, world_seed: int, with_audio := true) -> void:
	map = entry
	seed_value = world_seed
	audio = with_audio
	style = int(map.get("style", 0))
	random.seed = world_seed
	name = "Endless " + str(map.id)
	_build_shared()
	_light()
	_ground()
	_weather(str(map.get("weather", "")))
	if bool(map.get("night", false)):
		for i in LAMP_LIGHTS:
			var lamp := OmniLight3D.new()
			lamp.light_color = Color("#ffc977")
			lamp.light_energy = 3.2
			lamp.omni_range = 12.0
			lamp.omni_attenuation = 1.3
			lamp.shadow_enabled = false
			lamp.visible = false
			lamp.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			add_child(lamp)
			if quality > 0:
				_add_lamp_halo(lamp)
			lamp_lights.append(lamp)
	if audio:
		_ambience()


## Build every chunk the current view needs at once (used while the run loads).
func prebuild(point: Vector3, view: float) -> void:
	follow(point, view)
	while not queue.is_empty():
		_build_chunk(queue.pop_front())


func follow(point: Vector3, view: float) -> void:
	focus = point
	view_radius = view
	_place_ground()
	var center := Vector2i(floori(point.x / CHUNK), floori(point.z / CHUNK))
	var reach := ceili(view / CHUNK)
	if center != _center or reach != _reach:
		var zooming_out := _reach > 0 and reach > _reach and center == _center
		_center = center
		_reach = reach
		_refresh(zooming_out)
	# A slow render can run several physics steps. Give them ONE shared background
	# build, not a fresh millisecond budget per step. Normal walking streams the
	# outer ring, beyond the view's 10 m margin. An explicit jump into unloaded
	# terrain needs the surrounding collision ring before the next movement query.
	if not queue.is_empty():
		var frame := Engine.get_process_frames()
		if not chunks.has(center) or (reach >= 2 and (queue.front() - center).length_squared() <= 2):
			while not queue.is_empty() and (queue.front() - center).length_squared() <= 2:
				_build_chunk(queue.pop_front())
			_build_frame = frame
		elif frame != _build_frame:
			_build_frame = frame
			_build_chunk(queue.pop_front())
	for emitter in emitters:
		emitter.global_position = Vector3(point.x, emitter.global_position.y, point.z)


func _process(delta: float) -> void:
	_update_lamps(delta)
	_update_lightning(delta)


func _refresh(zooming_out := false) -> void:
	var order: Array[Vector2i] = []
	for dz in range(-_reach, _reach + 1):
		for dx in range(-_reach, _reach + 1):
			var key := _center + Vector2i(dx, dz)
			if not chunks.has(key):
				order.append(key)
	if zooming_out:
		# When zoom expands the view all around us, stream the closest edges
		# first. Near a corner they can be a whole chunk closer than opposite ones.
		var distances := {}
		var eye := Vector2(focus.x, focus.z)
		for key in order:
			var corner := Vector2(key) * CHUNK
			distances[key] = eye.distance_squared_to(eye.clamp(corner, corner + Vector2.ONE * CHUNK))
		order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return distances[a] < distances[b])
	else:
		order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - _center).length_squared() < (b - _center).length_squared())
	queue = order
	for key: Vector2i in chunks.keys():
		var gap: Vector2i = (key - _center).abs()
		if maxi(gap.x, gap.y) > _reach + 1:
			_unload(key)


func _unload(key: Vector2i) -> void:
	var chunk: Chunk = chunks[key]
	chunks.erase(key)
	for cell: Vector2i in chunk.cells:
		var list: Array = cells[cell]
		# A boundary cell can contain obstacles from several chunks.
		for i in range(list.size() - 1, -1, -1):
			if list[i].owner_key == key:
				list.remove_at(i)
		if list.is_empty():
			cells.erase(cell)
	if chunk_unloaded.is_valid():
		chunk_unloaded.call(Rect2(key.x * CHUNK, key.y * CHUNK, CHUNK, CHUNK))
	chunk.node.queue_free()


# ---------------------------------------------------------------- movement queries

## Push a mover of the given radius out of every landmark it would overlap.
func resolve(from: Vector3, to: Vector3, radius: float) -> Vector3:
	var list: Array = cells.get(Vector2i(floori(to.x / CELL), floori(to.z / CELL)), EMPTY_LIST)
	if list.is_empty():
		return to
	var point := Vector2(to.x, to.z)
	for obstacle: Obstacle in list:
		var offset := point - obstacle.center
		if obstacle.round:
			var limit := obstacle.half.x + radius
			var squared := offset.length_squared()
			if squared < limit * limit:
				if squared < 0.000001:
					offset = Vector2(from.x, from.z) - obstacle.center
					if offset.length_squared() < 0.000001:
						offset = Vector2.RIGHT
				point = obstacle.center + offset.normalized() * limit
		else:
			var along := offset.dot(obstacle.axis)
			var across := offset.dot(obstacle.side)
			var reach_x := obstacle.half.x + radius
			var reach_z := obstacle.half.y + radius
			if absf(along) < reach_x and absf(across) < reach_z:
				if reach_x - absf(along) < reach_z - absf(across):
					along = reach_x if along >= 0.0 else -reach_x
				else:
					across = reach_z if across >= 0.0 else -reach_z
				point = obstacle.center + obstacle.axis * along + obstacle.side * across
	return Vector3(point.x, to.y, point.y)


## The direction to walk toward a goal, around the first landmark in the way.
func detour(from: Vector3, goal: Vector3, radius: float) -> Vector3:
	var start := Vector2(from.x, from.z)
	var path := Vector2(goal.x, goal.z) - start
	var length := path.length()
	if length < 0.05:
		return goal - from
	var heading := path / length
	var look := minf(length, 6.0)
	var nearest: Obstacle = null
	var nearest_t := INF
	# This movement query is synchronous on the main thread. Stamps prevent
	# repeat visits to obstacles spanning cells without allocating a set per actor.
	_detour_query += 1
	var previous := Vector2i.ZERO
	var probes := ceili(look / 2.0)
	for probe in range(probes + 1):
		var sample := start + heading * minf(probe * 2.0, look)
		var cell := Vector2i(floori(sample.x / CELL), floori(sample.y / CELL))
		if probe > 0 and cell == previous:
			continue
		previous = cell
		var list: Array = cells.get(cell, EMPTY_LIST)
		for obstacle: Obstacle in list:
			if obstacle.last_query == _detour_query:
				continue
			obstacle.last_query = _detour_query
			var relative := obstacle.center - start
			var t := relative.dot(heading)
			if t < -0.3 or t - obstacle.reach > look:
				continue
			if absf(heading.cross(relative)) < obstacle.reach + radius and t < nearest_t:
				nearest = obstacle
				nearest_t = t
	if nearest == null:
		return goal - from
	var offset := nearest.center - start
	var normal := Vector2(-heading.y, heading.x)
	var side := -1.0 if heading.cross(offset) > 0.0 else 1.0
	var waypoint := nearest.center + normal * side * (nearest.reach + radius + 0.6)
	var route := waypoint - start
	return Vector3(route.x, 0.0, route.y)


func clear_at(point: Vector3, clearance: float) -> bool:
	return resolve(point, point, clearance).distance_squared_to(point) < 0.0001


func floor_at(point: Vector3) -> StringName:
	match style:
		1: return ProjectileSurfaces.CONCRETE
		4: return ProjectileSurfaces.CONCRETE if _road_distance(point) < WALK_HALF else ProjectileSurfaces.EARTH
	return ProjectileSurfaces.EARTH


func step_at(point: Vector3) -> StringName:
	if style == 4:
		return &"stone" if _road_distance(point) < WALK_HALF else &"earth"
	if style == 6 and grove_path(point) < grove_path_width(point):
		return &"gravel"
	return StringName(map.get("step", &"earth"))


## Distance across the grove's nearest path (as the ground shader draws it).
func grove_path(point: Vector3) -> float:
	var x := point.x
	var bend := 0.28 * x + 7.0 * sin(x * 0.045) + 3.0 * sin(x * 0.11 + 1.3)
	var slope := 0.28 + 0.315 * cos(x * 0.045) + 0.33 * cos(x * 0.11 + 1.3)
	return absf(fposmod(point.z - bend + 35.0, 70.0) - 35.0) / sqrt(1.0 + slope * slope)


func grove_path_width(point: Vector3) -> float:
	return 1.35 + 0.3 * sin(point.x * 0.07 + 0.6)


## Above about 0.6 the ground shader shows green grass, below it dry grass (it adds noise).
func grove_lush(point: Vector3) -> float:
	var wx := point.x + 6.0 * sin(point.z * 0.061 + 1.0) + 3.0 * sin(point.z * 0.137 + point.x * 0.05)
	var wz := point.z + 6.0 * sin(point.x * 0.057 + 2.0) + 3.0 * sin(point.x * 0.149 - point.z * 0.04)
	return sin(wx * 0.052 + wz * 0.031) + sin(wz * 0.067 - wx * 0.024 + 1.3) + 0.6 * sin(wx * 0.11 + wz * 0.09 + 0.4) + 0.4 * sin(wx * 0.19 - wz * 0.17)


# Olive trees stand in old orchard rows 8.5 m apart, with gaps where trees died; between the
# orchards they grow alone. Dry-stone walls, boulders, shrubs and dead wood fill the rest.
const GROVE_SPACING := 8.5


func _populate_grove(chunk: Chunk, batch: Batch, rng: RandomNumberGenerator, origin: Vector3) -> void:
	var trees := ["olive_a", "olive_b", "olive_c"]
	for gx in range(ceili(origin.x / GROVE_SPACING), ceili((origin.x + CHUNK) / GROVE_SPACING)):
		for gz in range(ceili(origin.z / GROVE_SPACING), ceili((origin.z + CHUNK) / GROVE_SPACING)):
			# Each grid point decides for itself, so a tree does not depend on which chunk builds it.
			var own := RandomNumberGenerator.new()
			own.seed = hash([seed_value, gx, gz, 61])
			var orchard := sin(gx * 0.19 + 1.7) + sin(gz * 0.23 + sin(gx * 0.11) * 1.5)
			if own.randf() > (0.8 if orchard > -0.4 else 0.12):
				continue
			var at := Vector3(gx * GROVE_SPACING + own.randf_range(-0.9, 0.9), 0.0, gz * GROVE_SPACING + own.randf_range(-0.9, 0.9))
			if at.x < origin.x or at.x >= origin.x + CHUNK or at.z < origin.z or at.z >= origin.z + CHUNK:
				continue
			if Vector2(at.x, at.z).length() < CLEAR_START + 2.0:
				continue
			if grove_path(at) < grove_path_width(at) + 2.2:
				continue
			var name: String = trees[own.randi() % trees.size()]
			var scale := own.randf_range(0.78, 1.05)
			var leaves := Color.WHITE.darkened(own.randf_range(0.0, 0.12))
			_plant(batch, name, at, own.randf() * TAU, scale, leaves)
			_block_circle(chunk, at, 0.55 * scale)
			_post_collider(chunk, ProjectileSurfaces.EARTH, at, 0.32 * scale, 2.2 * scale)
			chunk.spots.append(Vector3(at.x, 2.4, at.z))
	_path_walls(chunk, batch, origin)
	var weights: Dictionary = map.get("features", {})
	var density := float(map.get("density", 2.0))
	var count := floori(density) + (1 if rng.randf() < density - floorf(density) else 0)
	for i in count:
		var kind := _pick(rng, weights)
		var size := _feature_size(kind)
		var at := _free_spot(chunk, rng, origin, size)
		if not at.is_finite():
			continue
		match kind:
			"olive":
				var scale := rng.randf_range(0.85, 1.12)
				_plant(batch, trees[rng.randi() % trees.size()], at, rng.randf() * TAU, scale)
				_block_circle(chunk, at, 0.55 * scale)
				_post_collider(chunk, ProjectileSurfaces.EARTH, at, 0.32 * scale, 2.2 * scale)
			"shrub":
				var name := "shrub_%d" % rng.randi_range(0, 3)
				_plant(batch, name, at, rng.randf() * TAU, rng.randf_range(0.8, 1.15), Color.WHITE.darkened(rng.randf_range(0.0, 0.15)))
				_block_circle(chunk, at, 0.45)
			"wall":
				_dry_wall(chunk, batch, at, rng.randf() * TAU, rng.randf_range(6.0, 13.0), rng)
			"deadwood":
				_plant(batch, "deadwood_%d" % rng.randi_range(0, 2), at, rng.randf() * TAU, rng.randf_range(1.0, 1.6))
			_:
				_feature(kind, chunk, batch, rng, at)


# Field walls follow the paths: a chain of short straight pieces a little off the path's edge,
# on one side or the other, with stretches where the wall has fallen or was never built.
const WALL_STEP := 3.0


func _path_walls(chunk: Chunk, batch: Batch, origin: Vector3) -> void:
	var x := origin.x + WALL_STEP * 0.5
	while x < origin.x + CHUNK:
		var bend := 0.28 * x + 7.0 * sin(x * 0.045) + 3.0 * sin(x * 0.11 + 1.3)
		var slope := 0.28 + 0.315 * cos(x * 0.045) + 0.33 * cos(x * 0.11 + 1.3)
		var across := Vector3(-slope, 0.0, 1.0).normalized()
		var along := Vector3(1.0, 0.0, slope).normalized()
		var k := ceili((origin.z - 6.0 - bend) / 70.0)
		while bend + k * 70.0 < origin.z + CHUNK + 6.0:
			# Each 24 m stretch of each path decides its walls for itself, whichever chunk builds it.
			var own := RandomNumberGenerator.new()
			own.seed = hash([seed_value, k, floori(x / 24.0), 83])
			var plan := own.randf()
			var piece := RandomNumberGenerator.new()
			piece.seed = hash([seed_value, k, floori(x / WALL_STEP), 89])
			for side: float in [-1.0, 1.0]:
				if (side < 0.0 and plan > 0.45) or (side > 0.0 and (plan < 0.3 or plan > 0.75)):
					continue
				if piece.randf() < 0.12:
					continue
				var centre := Vector3(x, 0.0, bend + k * 70.0)
				var at := centre + across * side * (1.35 + 0.3 * sin(x * 0.07 + 0.6) + 1.4)
				if at.z < origin.z or at.z >= origin.z + CHUNK or Vector2(at.x, at.z).length() < CLEAR_START + 3.0:
					continue
				var length := WALL_STEP * sqrt(1.0 + slope * slope) + 0.1
				_dry_wall(chunk, batch, at, atan2(-along.z, along.x), length, piece, false)
			k += 1
		x += WALL_STEP


# A dry-stone wall: three staggered courses of scanned stones, each stretched into a rough
# block, smaller towards the top, with the odd stone missing or fallen beside it.
const WALL_COURSES := [[-0.05, 0.36, 0.82, 0.56], [0.25, 0.3, 0.7, 0.48], [0.5, 0.24, 0.56, 0.4]]


func _dry_wall(chunk: Chunk, batch: Batch, at: Vector3, yaw: float, length: float, rng: RandomNumberGenerator, gaps := true) -> void:
	if not _has_model("rock_a"):
		return
	var along := Vector3(cos(yaw), 0.0, -sin(yaw))
	var across := Vector3(sin(yaw), 0.0, cos(yaw))
	var tones: Array = map.get("wall_colors", [Color("#8c806b")])
	var gap_from := rng.randf_range(-0.3, 0.3) * length if gaps and rng.randf() < 0.5 else INF
	var gap_to := gap_from + rng.randf_range(0.8, 1.8)
	for course in WALL_COURSES.size():
		var spec: Array = WALL_COURSES[course]
		var t := -length * 0.5 + (0.0 if course % 2 == 0 else -float(spec[2]) * 0.5)
		while t < length * 0.5:
			var long := float(spec[2]) * rng.randf_range(0.8, 1.15)
			var middle := t + long * 0.5
			t += long * 0.9
			if middle < -length * 0.5 or middle > length * 0.5:
				continue
			if (middle > gap_from and middle < gap_to and course > 0) or (course == 2 and rng.randf() < 0.15):
				if course == 2 and rng.randf() < 0.5:
					# The stone fell off the top and lies beside the wall.
					_wall_stone(batch, at + along * middle + across * rng.randf_range(0.5, 0.9) * (1.0 if rng.randf() < 0.5 else -1.0) - Vector3.UP * 0.05, yaw + rng.randf_range(-0.8, 0.8), Vector3(long * 0.8, float(spec[1]), float(spec[3])), tones[rng.randi() % tones.size()], rng)
				continue
			var spot := at + along * middle + across * rng.randf_range(-0.04, 0.04) + Vector3.UP * float(spec[0])
			_wall_stone(batch, spot, yaw + rng.randf_range(-0.12, 0.12), Vector3(long, float(spec[1]) * rng.randf_range(0.9, 1.15), float(spec[3]) * rng.randf_range(0.9, 1.1)), tones[rng.randi() % tones.size()], rng)
	_block_box(chunk, at, Vector2(length * 0.5, 0.35), yaw)
	_box_collider(chunk, ProjectileSurfaces.STONE, at + Vector3.UP * 0.4, Vector3(length, 0.8, 0.6), yaw)
	chunk.spots.append(Vector3(at.x, length * 0.5 + 0.3, at.z))


func _wall_stone(batch: Batch, at: Vector3, yaw: float, extent: Vector3, color: Color, rng: RandomNumberGenerator) -> void:
	var name := "rock_a" if rng.randf() < 0.7 or not _has_model("rock_c") else "rock_c"
	var size := ModelKit.size(name)
	var basis := Basis.from_euler(Vector3(rng.randf_range(-0.08, 0.08), yaw, rng.randf_range(-0.08, 0.08)))
	# Lay the model's longest side along the wall.
	if size.z > size.x:
		basis = basis * Basis(Vector3.UP, PI * 0.5)
		size = Vector3(size.z, size.y, size.x)
	basis = basis.scaled_local(Vector3(extent.x / maxf(size.x, 0.01), extent.y / maxf(size.y, 0.01), extent.z / maxf(size.z, 0.01)))
	batch.add(StringName("m_" + name), Transform3D(basis, at), color.darkened(rng.randf_range(0.0, 0.12)))


# Grass grows in patches: green where the ground is lush, dry elsewhere, thinning on the path.
func _scatter_grass(batch: Batch, rng: RandomNumberGenerator, origin: Vector3) -> void:
	var amount := int(map.get("grass", 200))
	for i in amount:
		var at := origin + Vector3(rng.randf() * CHUNK, 0.0, rng.randf() * CHUNK)
		var path := grove_path(at) - grove_path_width(at)
		if path < -0.3 or (path < 0.4 and rng.randf() < 0.7):
			continue
		var lush := grove_lush(at) + rng.randf_range(-0.45, 0.45)
		# Dry stalks stand among the green too, as in any Mediterranean meadow by late spring.
		var keys := _green_keys if lush > 0.6 and rng.randf() < 0.75 else _dry_keys
		var scale := rng.randf_range(0.75, 1.45)
		var shade := Color.WHITE.darkened(rng.randf_range(0.0, 0.18))
		var variant := keys[rng.randi() % PlantKit.PATCH_VARIANTS]
		batch.add(variant, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(scale, scale * rng.randf_range(0.8, 1.2), scale)), at), shade)
	for i in int(map.get("bushes", 3)):
		var at := origin + Vector3(rng.randf() * CHUNK, 0.0, rng.randf() * CHUNK)
		if grove_path(at) < grove_path_width(at) + 0.3:
			continue
		_plant(batch, "bush_%d" % rng.randi_range(0, 4), at, rng.randf() * TAU, rng.randf_range(1.0, 1.8))


func _road_distance(point: Vector3) -> float:
	var dx := absf(fposmod(point.x + BLOCK * 0.5, BLOCK) - BLOCK * 0.5)
	var dz := absf(fposmod(point.z + BLOCK * 0.5, BLOCK) - BLOCK * 0.5)
	return minf(dx, dz)


func _track_distance(point: Vector3) -> float:
	if style == 3:
		return absf(point.z - (0.18 * point.x + 11.0 * sin(point.x * 0.03)))
	return absf(point.z - (0.22 * point.x + 9.0 * sin(point.x * 0.035)))


# ---------------------------------------------------------------- look and feel

func _light() -> void:
	var world := WorldEnvironment.new()
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	base_sky = map.get("sky", Color("#463e39"))
	environment.background_color = base_sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var ambient: Array = map.get("ambient", [Color("#d3d6dc"), 0.7])
	environment.ambient_light_color = ambient[0]
	environment.ambient_light_energy = ambient[1]
	base_ambient = ambient[1]
	# A photographed sky (Poly Haven HDRI, game/sky) lights the world: shade takes the sky's
	# colour and shiny things reflect it. The ambient colour still sets how strong it is.
	var hdri := str(map.get("hdri", ""))
	if hdri != "":
		var panorama := _sky_texture(hdri)
		if panorama != null:
			var sky_material := PanoramaSkyMaterial.new()
			sky_material.panorama = panorama
			sky_material.energy_multiplier = float(map.get("sky_energy", 1.0))
			var sky := Sky.new()
			sky.sky_material = sky_material
			sky.radiance_size = Sky.RADIANCE_SIZE_64
			environment.sky = sky
			environment.background_mode = Environment.BG_SKY
			environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			environment.ambient_light_sky_contribution = float(map.get("sky_ambient", 0.7))
			environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var fog: Array = map.get("fog", [])
	if not fog.is_empty():
		environment.fog_enabled = true
		environment.fog_light_color = fog[0]
		environment.fog_density = fog[1]
		environment.fog_sky_affect = 0.0
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	match str(map.get("tonemap", "")):
		"filmic":
			environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		"aces":
			environment.tonemap_mode = Environment.TONE_MAPPER_ACES
		"agx":
			environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = float(map.get("exposure", 1.0))
	environment.tonemap_white = float(map.get("white", 1.0))
	var adjust: Array = map.get("adjust", [])
	if not adjust.is_empty():
		environment.adjustment_enabled = true
		environment.adjustment_brightness = adjust[0]
		environment.adjustment_contrast = adjust[1]
		environment.adjustment_saturation = adjust[2]
	if bool(map.get("glow", false)):
		environment.glow_enabled = true
		environment.glow_intensity = 0.85
		environment.glow_strength = 1.0
		environment.glow_bloom = 0.02
		environment.glow_hdr_threshold = 1.0
		environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	world.environment = environment
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	var light: Array = map.get("sun", [Color("#fff1db"), 1.06, -26.0, -51.0])
	sun.light_color = light[0]
	sun.light_energy = light[1]
	base_sun = light[1]
	sun.rotation_degrees = Vector3(light[2], light[3], 0.0)
	# A single orthogonal frustum covers this orthographic view. Don't draw the
	# whole second cascade behind the floor or shadow geometry outside play.
	sun.shadow_enabled = quality > 0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 112.0
	sun.shadow_bias = 0.045
	sun.shadow_normal_bias = 0.7
	if quality == 0:
		environment.glow_enabled = false
	add_child(sun)


static var _skies := {}


static func _sky_texture(name: String) -> Texture2D:
	if not _skies.has(name):
		var path := "res://game/sky/" + name + ".hdr"
		var image := Image.new()
		_skies[name] = ImageTexture.create_from_image(image) if FileAccess.file_exists(path) and image.load(path) == OK else null
	return _skies[name]


func _ground() -> void:
	var shader := Shader.new()
	shader.code = GROUND_SHADER
	ground_material = ShaderMaterial.new()
	ground_material.shader = shader
	var colors: Array = map.get("ground", [Color("#62533e"), Color("#a1865d"), Color("#777777")])
	ground_material.set_shader_parameter("base_a", colors[0])
	ground_material.set_shader_parameter("base_b", colors[1])
	ground_material.set_shader_parameter("accent", colors[2])
	ground_material.set_shader_parameter("style", style)
	ground_material.set_shader_parameter("detail", float(map.get("detail", 0.6)))
	ground_material.set_shader_parameter("wet", 1.0 if map.get("weather", "") == "rain" else 0.0)
	var surface: Array = map.get("surface", [])
	if not surface.is_empty():
		var spans := Vector3.ONE * 2.0
		# "balance" gives each photo the mean colour it should have (sRGB), so photos taken
		# under different skies match each other and the map's light.
		var balance: Array = map.get("balance", [])
		for slot in range(0, mini(surface.size(), 6), 2):
			var key: String = ["a", "b", "c"][slot / 2]
			var maps := GroundPhotos.material(str(surface[slot]))
			if maps.is_empty():
				continue
			ground_material.set_shader_parameter("albedo_" + key, maps[0])
			ground_material.set_shader_parameter("surface_" + key, maps[1])
			ground_material.set_shader_parameter("mean_" + key, maps[2])
			if slot / 2 < balance.size():
				var mean: Vector3 = maps[2]
				var target: Color = (balance[slot / 2] as Color).srgb_to_linear()
				var gain := Vector3(target.r / maxf(mean.x, 0.005), target.g / maxf(mean.y, 0.005), target.b / maxf(mean.z, 0.005))
				ground_material.set_shader_parameter("gain_" + key, gain.clamp(Vector3.ONE * 0.2, Vector3.ONE * 5.0))
			spans[slot / 2] = float(surface[slot + 1])
			if slot == 0:
				ground_material.set_shader_parameter("textured", true)
		ground_material.set_shader_parameter("span", spans)
		ground_material.set_shader_parameter("grade", float(map.get("grade", 0.5)))
		ground_material.set_shader_parameter("relief", float(map.get("relief", 1.0)))
	var plane := PlaneMesh.new()
	plane.size = Vector2(TILE, TILE)
	# Separate tiles keep each one under the per-object light limit of the compatibility renderer.
	for i in TILES * TILES:
		var tile := MeshInstance3D.new()
		tile.mesh = plane
		tile.material_override = ground_material
		tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(tile)
		ground_tiles.append(tile)
	var floor_body := StaticBody3D.new()
	floor_body.name = "Endless floor"
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(floor_shape)
	add_child(floor_body)


func _place_ground() -> void:
	var anchor := Vector2i(roundi(focus.x / TILE), roundi(focus.z / TILE))
	if anchor == ground_anchor:
		return
	ground_anchor = anchor
	var half := TILES / 2
	for i in ground_tiles.size():
		var tile := ground_tiles[i]
		var column := i % TILES - half
		var row := i / TILES - half
		tile.position = Vector3((anchor.x + column) * TILE, 0.0, (anchor.y + row) * TILE)


func _soft_dot() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 32
	texture.height = 32
	return texture


func _emitter(amount: int, lifetime: float, size: Vector2, color: Color, speed: Vector2, direction: Vector3, spread: float, height: float, extent: float, streak := false, glow := false, flat := false) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = lifetime
	particles.preprocess = lifetime
	particles.local_coords = false
	particles.visibility_aabb = AABB(Vector3(-extent - 10, -height - 4, -extent - 10), Vector3(extent * 2 + 20, height + 10, extent * 2 + 20))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(extent, 1.0 if not flat else 0.05, extent)
	process.direction = direction.normalized()
	process.spread = spread
	process.initial_velocity_min = speed.x
	process.initial_velocity_max = speed.y
	process.gravity = Vector3.ZERO
	process.scale_min = 0.6
	process.scale_max = 1.3
	if flat:
		var curve := Curve.new()
		curve.add_point(Vector2(0.0, 0.25))
		curve.add_point(Vector2(1.0, 1.0))
		var scale_curve := CurveTexture.new()
		scale_curve.curve = curve
		process.scale_curve = scale_curve
		var fade := Gradient.new()
		fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		var ramp := GradientTexture1D.new()
		ramp.gradient = fade
		process.color_ramp = ramp
	particles.process_material = process
	var quad := QuadMesh.new()
	quad.size = size
	if flat:
		quad.orientation = PlaneMesh.FACE_Y
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.albedo_color = color
	if glow:
		material.albedo_color = Color(color.r * 3.0, color.g * 3.0, color.b * 3.0, color.a)
	if not streak and not flat:
		material.albedo_texture = _soft_dot()
	if not flat:
		material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if streak else BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = material
	particles.draw_pass_1 = quad
	add_child(particles)
	particles.position = Vector3(focus.x, height, focus.z)
	emitters.append(particles)
	return particles


func _weather(kind: String) -> void:
	match kind:
		"snow":
			_emitter(1700, 10.0, Vector2(0.09, 0.09), Color(1, 1, 1, 0.9), Vector2(1.4, 2.4), Vector3(0.3, -1, 0.1), 14.0, 17.0, 38.0)
		"rain":
			_emitter(1350 if quality == 0 else 2950, 0.95, Vector2(0.022, 0.62), Color(0.72, 0.86, 1.0, 0.27), Vector2(17.0, 20.0), Vector3(0.14, -1, 0.04), 2.0, 17.0, 38.0, true)
			_emitter(380, 0.32, Vector2(0.22, 0.22), Color(0.8, 0.86, 1.0, 0.35), Vector2(0.0, 0.0), Vector3.UP, 0.0, 0.03, 26.0, false, false, true)
		"ash":
			_emitter(900, 11.0, Vector2(0.07, 0.07), Color(0.32, 0.30, 0.29, 0.85), Vector2(0.6, 1.4), Vector3(0.35, -1, 0.15), 25.0, 16.0, 38.0)
			var embers := _emitter(170, 6.0, Vector2(0.06, 0.06), Color(1.0, 0.45, 0.12, 1.0), Vector2(0.4, 1.0), Vector3(0.4, 1, 0.1), 30.0, 0.6, 30.0, false, true)
			(embers.process_material as ParticleProcessMaterial).gravity = Vector3(0.25, 0.35, 0.0)
		"motes":
			# Seeds and dust drifting in the low sun.
			_emitter(260, 9.0, Vector2(0.03, 0.03), Color(1.0, 0.93, 0.75, 0.6), Vector2(0.3, 0.9), Vector3(1, 0.1, 0.3), 30.0, 2.5, 36.0)
		"dust":
			_emitter(150, 9.0, Vector2(2.2, 2.2), Color(0.85, 0.72, 0.55, 0.07), Vector2(1.6, 3.0), Vector3(1, -0.05, 0.25), 8.0, 1.2, 36.0)
			_emitter(420, 7.0, Vector2(0.035, 0.035), Color(1.0, 0.92, 0.78, 0.55), Vector2(2.5, 4.5), Vector3(1, -0.12, 0.3), 10.0, 5.0, 36.0)


# Low health drains the colour from the world.
func set_vitality(health: float) -> void:
	if environment == null or not environment.adjustment_enabled:
		return
	var adjust: Array = map.get("adjust", [1.0, 1.0, 1.0])
	environment.adjustment_saturation = float(adjust[2]) * lerpf(0.3, 1.0, smoothstep(0.08, 0.45, health))


func _add_lamp_halo(lamp: OmniLight3D) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(6.0, 7.5)
	var material := ShaderMaterial.new()
	material.shader = preload("res://game/lamp_halo.gdshader")
	quad.material = material
	var halo := MeshInstance3D.new()
	halo.mesh = quad
	halo.position.y = -1.5
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.add_child(halo)


func set_blackout(on: bool) -> void:
	if lamp_lights.is_empty() or blackout_active == on:
		return
	blackout_active = on
	ground_material.set_shader_parameter("grid_power", 0.0 if on else 1.0)
	_shared[&"glow"][1].set_shader_parameter("energy", 0.025 if on else 2.4)
	for lamp in lamp_lights:
		lamp.visible = false
		lamp.light_energy = 3.2
	lamp_clock = 0.0
	# Parent _exit_tree runs after the children have left the scene. At that
	# point resetting the state is enough. Lamp transforms need a live world.
	if not on and is_inside_tree():
		_update_lamps(0.0)


func _update_lamps(delta: float) -> void:
	if lamp_lights.is_empty() or blackout_active:
		return
	flicker -= delta
	lamp_clock -= delta
	if lamp_clock <= 0.0:
		lamp_clock = 0.25
		var found: Array = []
		for key: Vector2i in chunks:
			var gap: Vector2i = (key - Vector2i(floori(focus.x / CHUNK), floori(focus.z / CHUNK))).abs()
			if maxi(gap.x, gap.y) > 2:
				continue
			var chunk: Chunk = chunks[key]
			for lamp in chunk.lamps:
				found.append(lamp)
		found.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(focus) < b.distance_squared_to(focus))
		for i in lamp_lights.size():
			var light := lamp_lights[i]
			light.visible = i < found.size()
			if light.visible:
				light.global_position = found[i] + Vector3.DOWN * 0.35
	# One failing lamp stutters now and then.
	if flicker <= 0.0:
		flicker = random.randf_range(0.04, 0.22) if random.randf() < 0.3 else random.randf_range(1.5, 4.0)
		var failing := lamp_lights[lamp_lights.size() - 1]
		failing.light_energy = random.randf_range(0.1, 1.7)


func _update_lightning(delta: float) -> void:
	if map.get("weather", "") != "rain" or environment == null:
		return
	lightning_clock -= delta
	if lightning_clock <= 0.0:
		lightning_clock = random.randf_range(8.0, 18.0)
		flash = 1.0
		flash_pulse = random.randf_range(0.12, 0.22)
		thunder_delay = random.randf_range(0.5, 1.8)
	if flash_pulse > 0.0:
		flash_pulse -= delta
		if flash_pulse <= 0.0:
			flash = maxf(flash, 0.8)
	flash = move_toward(flash, 0.0, delta * 3.2)
	var glare := 0.0 if blackout_active else flash * flash
	sun.light_energy = base_sun + glare * 2.6
	environment.ambient_light_energy = base_ambient * (0.48 if blackout_active else 1.0) + glare * 1.1
	environment.background_color = base_sky.lerp(Color("#9fb4d8"), glare * 0.6)
	if thunder_delay > 0.0:
		thunder_delay -= delta
		if thunder_delay <= 0.0 and thunder != null:
			thunder.pitch_scale = random.randf_range(0.8, 1.1)
			thunder.play()


func _ambience() -> void:
	var weather := str(map.get("weather", ""))
	ambience = AudioStreamPlayer.new()
	ambience.bus = Mix32.WORLD
	ambience.stream = _noise_loop(weather)
	ambience.volume_db = -12.0 if weather == "rain" else -6.0
	ambience.autoplay = true
	add_child(ambience)
	if weather == "rain":
		thunder = AudioStreamPlayer.new()
		thunder.bus = Mix32.WORLD
		thunder.stream = _thunder_clip()
		thunder.volume_db = -6.5
		add_child(thunder)


static func _noise_loop(weather: String) -> AudioStreamWAV:
	var key := "loop_" + weather
	if _sounds.has(key):
		return _sounds[key]
	const RATE := 22050
	var seconds := 3.0
	var count := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	var noise := RandomNumberGenerator.new()
	noise.seed = 7177
	var low := 0.0
	var slow := 0.0
	var rain := weather == "rain"
	for i in count:
		var white := noise.randf_range(-1.0, 1.0)
		low = lerpf(low, white, 0.035 if not rain else 0.45)
		slow = lerpf(slow, white, 0.002)
		var phase := float(i) / count
		# Wind swells twice per loop; rain hisses with soft drops.
		var swell := 0.55 + 0.45 * sin(phase * TAU * 2.0)
		var sample := (low * 2.6 + slow * 8.0) * swell if not rain else (white - low) * 0.38 + low * 0.5
		# Fade the loop seam.
		var edge := minf(1.0, minf(phase, 1.0 - phase) * 40.0)
		sample *= lerpf(0.85, 1.0, edge)
		data.encode_s16(i * 2, clampi(roundi(sample * 9000.0), -32767, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = count
	_sounds[key] = stream
	return stream


static func _thunder_clip() -> AudioStreamWAV:
	if _sounds.has("thunder"):
		return _sounds["thunder"]
	const RATE := 22050
	var count := int(RATE * 3.2)
	var data := PackedByteArray()
	data.resize(count * 2)
	var noise := RandomNumberGenerator.new()
	noise.seed = 4411
	var low := 0.0
	var lower := 0.0
	for i in count:
		var time := float(i) / RATE
		var white := noise.randf_range(-1.0, 1.0)
		low = lerpf(low, white, 0.06)
		lower = lerpf(lower, low, 0.05)
		var crack := exp(-time * 9.0) * white * 0.5
		var rumble := (low * 1.4 + lower * 5.0) * exp(-time * 0.9) * (0.7 + 0.3 * sin(time * 7.0 + sin(time * 3.0) * 2.0))
		data.encode_s16(i * 2, clampi(roundi((crack + rumble) * 14000.0), -32767, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	_sounds["thunder"] = stream
	return stream


# ---------------------------------------------------------------- chunk content

func _build_shared() -> void:
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.88
	var wet_paint := Finish.aged(map.get("weather", "") == "rain")
	var glow_shader := Shader.new()
	glow_shader.code = GLOW_SHADER
	var glow := ShaderMaterial.new()
	glow.shader = glow_shader
	var box := BoxMesh.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.5
	cylinder.bottom_radius = 0.5
	cylinder.height = 1.0
	cylinder.radial_segments = 9
	cylinder.rings = 1
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.5
	cone.height = 1.0
	cone.radial_segments = 9
	cone.rings = 1
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 10
	ball.rings = 5
	var rock := SphereMesh.new()
	rock.radius = 0.5
	rock.height = 1.0
	rock.radial_segments = 6
	rock.rings = 3
	var tuft := SurfaceTool.new()
	tuft.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blades := RandomNumberGenerator.new()
	blades.seed = 31
	for i in 6:
		var length := blades.randf_range(0.15, 0.44)
		var root := Vector3(blades.randf_range(-0.15, 0.15), 0, blades.randf_range(-0.14, 0.14))
		var tip := root + root * 0.65 + Vector3.UP * length
		for vertex: Vector3 in [root - Vector3.RIGHT * 0.027, root + Vector3.RIGHT * 0.027, tip]:
			tuft.set_normal(Vector3.UP)
			tuft.add_vertex(vertex)
	var grass := StandardMaterial3D.new()
	grass.vertex_color_use_as_albedo = true
	grass.vertex_color_is_srgb = true
	grass.cull_mode = BaseMaterial3D.CULL_DISABLED
	grass.roughness = 1.0
	var wet := 1.0 if map.get("weather", "") == "rain" else 0.0
	var scanned := {}
	ModelKit.warm(MODEL_TINTS.keys() + ["barrel_red"])
	for model: String in MODEL_TINTS:
		var mesh := ModelKit.mesh(model)
		if mesh == null:
			continue
		scanned[StringName("m_" + model)] = [mesh, ModelKit.material(model, MODEL_TINTS[model], wet), true]
		# Charred copies for the ash forest.
		if model.begins_with("stump"):
			scanned[StringName("m_" + model + "_burnt")] = [mesh, ModelKit.material(model, 0.85, wet), true]
	_shared = {
		&"box": [box, wet_paint, true], &"cyl": [cylinder, wet_paint, true], &"cone": [cone, paint, true],
		&"ball": [ball, paint, true], &"rock": [rock, paint, true], &"pebble": [rock, paint, false],
		&"tuft": [tuft.commit(), grass, false], &"glow": [ball, glow, false], &"glowbox": [box, glow, false],
	}
	_shared.merge(scanned)
	Finish.register(_shared, style)
	if style == 3:
		_shared[&"snow_pine"] = Woodland21.shared(false)
	if style == 2:
		_shared[&"charred"] = Woodland21.shared(true)
	if style == 6:
		_share_plants()


## The grove's plants: three olive trees, shrubs, small bushes, dead wood and grass patches.
## Each plant mesh carries its own materials, so the MultiMesh gets no override.
func _share_plants() -> void:
	var olive: Dictionary = map.get("olive_look", {"tint": Color("#a2aa92"), "tint_amount": 0.8, "sway": 0.035, "brightness": 1.1})
	for name: String in ["olive_a", "olive_b", "olive_c"]:
		if PlantKit.exists(name):
			_shared[StringName("p_" + name)] = [PlantKit.mesh_with_materials(name, olive), null, true]
	var shrub := {"tint": Color("#7d8559"), "tint_amount": 0.35, "sway": 0.03}
	for i in 4:
		if PlantKit.exists("shrub_%d" % i):
			_shared[StringName("p_shrub_%d" % i)] = [PlantKit.mesh_with_materials("shrub_%d" % i, shrub), null, true]
	for i in 5:
		if PlantKit.exists("bush_%d" % i):
			_shared[StringName("p_bush_%d" % i)] = [PlantKit.mesh_with_materials("bush_%d" % i, {"sway": 0.02}), null, true]
	for i in 3:
		if PlantKit.exists("deadwood_%d" % i):
			_shared[StringName("p_deadwood_%d" % i)] = [PlantKit.mesh_with_materials("deadwood_%d" % i), null, true]
	var grass: Dictionary = map.get("grass_look", {})
	for kind: String in ["green", "dry"]:
		# Reuse these keys for hundreds of patches in every streamed chunk.
		var keys := _green_keys if kind == "green" else _dry_keys
		keys.clear()
		for i in PlantKit.PATCH_VARIANTS:
			var key := StringName("g_%s_%d" % [kind, i])
			keys.append(key)
			_shared[key] = [PlantKit.grass_patch(kind, i, grass.get(kind, {})), null, false]


func _plant(batch: Batch, name: String, at: Vector3, yaw: float, scale: float, color := Color.WHITE) -> void:
	var kind := StringName("p_" + name)
	if _shared.has(kind):
		batch.add(kind, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), at), color)


func _commit(batch: Batch, parent: Node3D) -> void:
	for kind: StringName in batch.parts:
		var poses: Array = batch.parts[kind][0]
		var colors: PackedColorArray = batch.parts[kind][1]
		var spec: Array = _shared[kind]
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.use_colors = true
		instances.mesh = spec[0]
		instances.instance_count = poses.size()
		for i in poses.size():
			instances.set_instance_transform(i, poses[i])
			instances.set_instance_color(i, colors[i])
		var draw := MultiMeshInstance3D.new()
		draw.multimesh = instances
		if breakage != null:
			batch.draws[kind] = instances
		draw.material_override = spec[1]
		draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if spec[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(draw)


func _build_chunk(key: Vector2i) -> void:
	if chunks.has(key):
		return
	var chunk := Chunk.new()
	chunk.key = key
	chunk.node = Node3D.new()
	chunk.node.name = "Chunk %d,%d" % [key.x, key.y]
	add_child(chunk.node)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, key.x, key.y])
	var batch := Batch.new()
	var origin := Vector3(key.x * CHUNK, 0.0, key.y * CHUNK)
	if style == 4:
		_populate_city(chunk, batch, rng, origin)
	elif style == 6:
		_populate_grove(chunk, batch, rng, origin)
	else:
		_populate(chunk, batch, rng, origin)
	_scatter(chunk, batch, rng, origin)
	Finish.scatter(self, batch, origin, key)
	_commit(batch, chunk.node)
	chunks[key] = chunk
	if breakage != null:
		breakage.restore(self, chunk)
	if chunk_loaded.is_valid():
		chunk_loaded.call(Rect2(origin.x, origin.z, CHUNK, CHUNK), rng)


func _scatter(chunk: Chunk, batch: Batch, rng: RandomNumberGenerator, origin: Vector3) -> void:
	if style == 6:
		_scatter_grass(batch, rng, origin)
	var stones: Array = map.get("rock_colors", [Color("#776b57")])
	for i in int(map.get("pebbles", 40)):
		var at := origin + Vector3(rng.randf() * CHUNK, 0.0, rng.randf() * CHUNK)
		if style == 4 and _road_distance(at) < WALK_HALF:
			continue
		var size := rng.randf_range(0.05, 0.2)
		if style == 6 and _has_model("rock_a"):
			# Photographed stones, not flat-coloured pebbles, on the photographed ground.
			var stone := ModelKit.size("rock_a")
			_model(batch, "rock_a", at - Vector3.UP * size * 0.15, rng.randf() * TAU, size * 1.6 / maxf(stone.x, stone.z), stones[rng.randi() % stones.size()].darkened(0.1), Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3)))
			continue
		batch.add(&"pebble", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size * 1.45, size * 0.4, size)), at), stones[rng.randi() % stones.size()])
	# Odd bits of litter: expected count per chunk for each scanned model.
	var litter: Dictionary = map.get("litter", {})
	for model: String in litter:
		if not _has_model(model):
			continue
		var amount: float = litter[model]
		var count := floori(amount) + (1 if rng.randf() < amount - floorf(amount) else 0)
		for i in count:
			var at := origin + Vector3(rng.randf() * CHUNK, 0.0, rng.randf() * CHUNK)
			if style == 4 and _road_distance(at) < ROAD_HALF:
				continue
			if model == "tyre" and rng.randf() < 0.7:
				# Most tyres lie flat.
				_model(batch, "tyre", at, rng.randf() * TAU, 1.0, Color.WHITE, Vector2(PI * 0.5, 0.0), Vector3(0, -0.3, 0))
			else:
				_model(batch, model, at, rng.randf() * TAU, rng.randf_range(0.85, 1.1))
	var dry: Array = map.get("tuft_colors", [Color("#aa8a50")])
	for i in int(map.get("tufts", 40)):
		var at := origin + Vector3(rng.randf() * CHUNK, 0.0, rng.randf() * CHUNK)
		if style == 4 and _road_distance(at) < WALK_HALF + 0.3:
			continue
		if style == 0 and _track_distance(at) < 2.6:
			continue
		var size := rng.randf_range(0.5, 1.5)
		batch.add(&"tuft", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), at), dry[rng.randi() % dry.size()])


func _pick(rng: RandomNumberGenerator, weights: Dictionary) -> String:
	var total := 0.0
	for kind: String in weights:
		total += float(weights[kind])
	var roll := rng.randf() * total
	for kind: String in weights:
		roll -= float(weights[kind])
		if roll <= 0.0:
			return kind
	return weights.keys()[0]


func _free_spot(chunk: Chunk, rng: RandomNumberGenerator, origin: Vector3, clearance: float) -> Vector3:
	for attempt in 8:
		var at := origin + Vector3(rng.randf_range(1.5, CHUNK - 1.5), 0.0, rng.randf_range(1.5, CHUNK - 1.5))
		if Vector2(at.x, at.z).length() < CLEAR_START + clearance:
			continue
		if (style == 0 or style == 3) and _track_distance(at) < 4.2 + clearance:
			continue
		if style == 6 and grove_path(at) < grove_path_width(at) + 0.6 + clearance:
			continue
		var crowded := false
		for spot in chunk.spots:
			if Vector2(spot.x, spot.z).distance_to(Vector2(at.x, at.z)) < spot.y + clearance + 1.2:
				crowded = true
				break
		if crowded:
			continue
		chunk.spots.append(Vector3(at.x, clearance, at.z))
		return at
	return Vector3.INF


func _populate(chunk: Chunk, batch: Batch, rng: RandomNumberGenerator, origin: Vector3) -> void:
	var weights: Dictionary = map.get("features", {})
	if weights.is_empty():
		return
	var density := float(map.get("density", 2.0))
	var count := floori(density) + (1 if rng.randf() < density - floorf(density) else 0)
	for i in count:
		var kind := _pick(rng, weights)
		var size := _feature_size(kind)
		var at := _free_spot(chunk, rng, origin, size)
		if not at.is_finite():
			continue
		_feature(kind, chunk, batch, rng, at)


func _feature_size(kind: String) -> float:
	match kind:
		"container": return 3.4
		"crane": return 5.5
		"mesa": return 3.4
		"truck": return 4.0
		"car": return 2.4
		"fence": return 4.0
		"tank": return 1.8
		"barrier": return 2.5
		"log": return 2.4
		"stump": return 1.4
		"tyres": return 1.3
		"olive": return 3.0
		"wall": return 6.5
		"shrub": return 1.0
	return 1.2


func _feature(kind: String, chunk: Chunk, batch: Batch, rng: RandomNumberGenerator, at: Vector3) -> void:
	var stones: Array = map.get("rock_colors", [Color("#776b57")])
	var yaw := rng.randf() * TAU
	match kind:
		"rock":
			_rock(chunk, batch, at, rng.randf_range(0.7, 1.9), stones[rng.randi() % stones.size()], rng)
		"deadtree":
			_dead_tree(chunk, batch, at, rng.randf_range(0.8, 1.25), rng, Color("#4b3a2b"))
		"burnt":
			_dead_tree(chunk, batch, at, rng.randf_range(1.0, 1.6), rng, Color("#1c1814"), true)
		"pine":
			_pine(chunk, batch, at, rng.randf_range(0.85, 1.4), rng)
		"car":
			var paints := [Color("#7a2e24"), Color("#3c4d5c"), Color("#5e6a4a"), Color("#8a7b5e"), Color("#2f3336"), Color("#9a9690")]
			_car(chunk, batch, at, yaw, paints[rng.randi() % paints.size()], rng, true)
		"truck":
			_truck(chunk, batch, at, yaw, rng)
		"container":
			var coats := [Color("#8a3b2c"), Color("#2f5a7a"), Color("#6b7a3a"), Color("#c98a2c"), Color("#5a5f66"), Color("#7c2f4a")]
			var stack := 2 if rng.randf() < 0.35 else 1
			_container(chunk, batch, at, yaw, coats[rng.randi() % coats.size()], stack)
			if rng.randf() < 0.55:
				var beside := at + Basis(Vector3.UP, yaw) * Vector3(0, 0, 2.6)
				_container(chunk, batch, beside, yaw, coats[rng.randi() % coats.size()], 1)
		"crane":
			_crane(chunk, batch, at, yaw)
		"crates":
			_crates(chunk, batch, at, rng)
		"lamp":
			_lamp(chunk, batch, at, yaw)
		"pole":
			_pole(chunk, batch, at, yaw)
		"fence":
			_fence(chunk, batch, at, yaw, rng.randf_range(5.0, 9.0), rng)
		"barrier":
			_barrier(chunk, batch, at, yaw, rng)
		"sandbags":
			_sandbags(chunk, batch, at, yaw)
		"tank":
			_tank(chunk, batch, at, rng.randf_range(1.0, 1.6), rng.randf_range(2.6, 4.2))
		"bones":
			_bones(batch, at, rng)
		"log":
			_log(chunk, batch, at, yaw, rng)
		"snowbank":
			for i in 3:
				var bump := at + Vector3(rng.randf_range(-1.6, 1.6), 0, rng.randf_range(-1.6, 1.6))
				batch.add(&"ball", _pose(bump, Vector3(rng.randf_range(2.2, 3.8), rng.randf_range(0.5, 0.9), rng.randf_range(1.6, 2.6)), rng.randf() * TAU), Color("#eef3f8"))
		"mesa":
			_mesa(chunk, batch, at, rng, stones)
		"cactus":
			_cactus(chunk, batch, at, rng.randf_range(0.8, 1.3), rng)
		"stump":
			_stump(chunk, batch, at, rng)
		"tyres":
			_tyres(chunk, batch, at, rng)
		"junk":
			_junk(batch, at, rng)
		"utility":
			_utility(chunk, batch, at, yaw, rng)


func _populate_city(chunk: Chunk, batch: Batch, rng: RandomNumberGenerator, origin: Vector3) -> void:
	# Every chunk is a quarter block: one yard square beside two half roads.
	var low := Vector2(origin.x, origin.z)
	var high := low + Vector2(CHUNK, CHUNK)
	var yard_low := low
	var yard_high := high
	if is_zero_approx(posmod(low.x, BLOCK)):
		yard_low.x += WALK_HALF + 0.5
	else:
		yard_high.x -= WALK_HALF + 0.5
	if is_zero_approx(posmod(low.y, BLOCK)):
		yard_low.y += WALK_HALF + 0.5
	else:
		yard_high.y -= WALK_HALF + 0.5
	var yard_center := (yard_low + yard_high) * 0.5
	var yard_size := yard_high - yard_low
	# The road corner of this chunk faces the nearest intersection.
	var corner := Vector2(low.x if is_zero_approx(posmod(low.x, BLOCK)) else high.x, low.y if is_zero_approx(posmod(low.y, BLOCK)) else high.y)
	var facing := (corner - yard_center).normalized()
	var start_clear := yard_center.length() > CLEAR_START + 6.0
	if rng.randf() < 0.86 and start_clear:
		var width := rng.randf_range(7.0, minf(10.5, yard_size.x - 2.0))
		var depth := rng.randf_range(6.0, minf(9.0, yard_size.y - 2.0))
		var walls := [Color("#8c8273"), Color("#6f7a80"), Color("#9a8a6a"), Color("#7a6a5c"), Color("#5f6a5a"), Color("#a19a8e")]
		var roofs := [Color("#4a2e28"), Color("#2e3438"), Color("#523a2a"), Color("#3a3a3a")]
		var center := Vector3(yard_center.x + rng.randf_range(-0.8, 0.8), 0.0, yard_center.y + rng.randf_range(-0.8, 0.8))
		_house(chunk, batch, center, Vector2(width, depth), walls[rng.randi() % walls.size()], roofs[rng.randi() % roofs.size()], rng, facing)
		chunk.spots.append(Vector3(center.x, maxf(width, depth) * 0.6, center.z))
		# A tree or fence in the yard corner.
		var yard_corner := Vector3(yard_center.x - facing.x * yard_size.x * 0.4, 0, yard_center.y - facing.y * yard_size.y * 0.4)
		if rng.randf() < 0.6:
			_dead_tree(chunk, batch, yard_corner, rng.randf_range(0.8, 1.1), rng, Color("#2e2a24"))
	# Lamp at the sidewalk corner.
	var lamp_at := Vector3(corner.x - signf(corner.x - yard_center.x) * (WALK_HALF - 0.9), 0.0, corner.y - signf(corner.y - yard_center.y) * (WALK_HALF - 0.9))
	if rng.randf() < 0.85:
		_lamp(chunk, batch, lamp_at, atan2(corner.x - lamp_at.x, corner.y - lamp_at.z))
	# A hydrant at the kerb and rubbish bags by the yard, as a street really has.
	if _has_model("hydrant") and rng.randf() < 0.45:
		var along := rng.randf_range(6.0, CHUNK - 6.0)
		var kerb := WALK_HALF - 1.6
		var hydrant := Vector3(corner.x - signf(corner.x - yard_center.x) * kerb, 0.0, low.y + along) if rng.randf() < 0.5 else Vector3(low.x + along, 0.0, corner.y - signf(corner.y - yard_center.y) * kerb)
		if Vector2(hydrant.x, hydrant.z).length() > CLEAR_START:
			_model(batch, "hydrant", hydrant, rng.randf() * TAU, 1.0)
			_block_circle(chunk, hydrant, 0.25)
			_post_collider(chunk, ProjectileSurfaces.METAL, hydrant, 0.14, 0.8)
	if _has_model("trashbag") and rng.randf() < 0.5 and start_clear:
		var pile := Vector3(yard_center.x + facing.x * (yard_size.x * 0.5 - 0.4), 0.0, yard_center.y + facing.y * (yard_size.y * 0.5 - 0.4))
		_junk(batch, pile, rng)
	# Parked or crashed cars along the two half roads.
	var paints := [Color("#6a2a22"), Color("#2c3d4c"), Color("#4e5a3e"), Color("#7a6b4e"), Color("#232628"), Color("#8a8680"), Color("#1f3a5a")]
	for side in 2:
		if rng.randf() > 0.55:
			continue
		var along := rng.randf_range(4.0, CHUNK - 4.0)
		var spot: Vector3
		var yaw: float
		if side == 0:
			spot = Vector3(corner.x - signf(corner.x - yard_center.x) * 3.3, 0.0, low.y + along)
			yaw = PI * 0.5 + rng.randf_range(-0.12, 0.12)
		else:
			spot = Vector3(low.x + along, 0.0, corner.y - signf(corner.y - yard_center.y) * 3.3)
			yaw = rng.randf_range(-0.12, 0.12)
		if rng.randf() < 0.25:
			yaw += rng.randf_range(-0.9, 0.9)
		if Vector2(spot.x, spot.z).length() < CLEAR_START + 3.0:
			continue
		_car(chunk, batch, spot, yaw, paints[rng.randi() % paints.size()], rng, rng.randf() < 0.3)
	if rng.randf() < 0.12 and start_clear:
		_barrier(chunk, batch, Vector3(corner.x, 0, low.y + CHUNK * 0.5) if rng.randf() < 0.5 else Vector3(low.x + CHUNK * 0.5, 0, corner.y), rng.randf() * PI, rng)


# ---------------------------------------------------------------- scanned models

func _has_model(name: String) -> bool:
	return _shared.has(StringName("m_" + name))


func _model(batch: Batch, name: String, at: Vector3, yaw: float, scale: float, color := Color.WHITE, tilt := Vector2.ZERO, offset := Vector3.ZERO) -> void:
	var kind := StringName("m_" + name)
	if not _shared.has(kind):
		return
	var basis := Basis.from_euler(Vector3(tilt.x, yaw, tilt.y)).scaled_local(Vector3.ONE * scale)
	# A model laid on its side would sink by half its depth: lift it, and the offset (in the
	# model's own axes) moves its centre back over the spot.
	var lift := Vector3.ZERO
	if absf(tilt.x) > 1.0:
		lift = Vector3.UP * ModelKit.size(name).z * scale * 0.5
	batch.add(kind, Transform3D(basis, at + lift + basis * offset), color)


func _stump(chunk: Chunk, batch: Batch, at: Vector3, rng: RandomNumberGenerator) -> void:
	var name := "stump_a" if rng.randf() < 0.5 else "stump_b"
	if not _has_model(name):
		return
	var scale := rng.randf_range(0.8, 1.25)
	if style == 2:
		_model(batch, name + "_burnt", at, rng.randf() * TAU, scale, Color("#1c1814"))
	else:
		_model(batch, name, at, rng.randf() * TAU, scale)
	_block_circle(chunk, at, 0.6 * scale)
	_post_collider(chunk, ProjectileSurfaces.EARTH, at, 0.45 * scale, 0.5 * scale)


# A dumped pile of tyres: some stacked flat, one or two standing on their tread.
func _tyres(chunk: Chunk, batch: Batch, at: Vector3, rng: RandomNumberGenerator) -> void:
	if not _has_model("tyre"):
		return
	var thick := ModelKit.size("tyre").z
	var stack := rng.randi_range(1, 4)
	for i in stack:
		var wobble := Vector3(rng.randf_range(-0.06, 0.06), 0.0, rng.randf_range(-0.06, 0.06))
		_model(batch, "tyre", at + wobble + Vector3.UP * thick * i, rng.randf() * TAU, 1.0, Color.WHITE, Vector2(PI * 0.5, 0.0), Vector3(0, -0.3, 0))
	for i in rng.randi_range(0, 2):
		var spot := at + Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0))
		_model(batch, "tyre", spot, rng.randf() * TAU, 1.0, Color.WHITE, Vector2(rng.randf_range(-0.25, 0.25), 0.0))
	_block_circle(chunk, at, 0.55)


func _junk(batch: Batch, at: Vector3, rng: RandomNumberGenerator) -> void:
	if not _has_model("trashbag"):
		return
	for i in rng.randi_range(2, 4):
		var spot := at + Vector3(rng.randf_range(-0.6, 0.6), 0.0, rng.randf_range(-0.6, 0.6))
		_model(batch, "trashbag", spot, rng.randf() * TAU, rng.randf_range(0.85, 1.15))
	if rng.randf() < 0.35:
		_model(batch, "tyre", at + Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)), rng.randf() * TAU, 1.0, Color.WHITE, Vector2(PI * 0.5, 0.0), Vector3(0, -0.3, 0))


func _utility(chunk: Chunk, batch: Batch, at: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	var name := "utility_a" if rng.randf() < 0.5 else "utility_b"
	if not _has_model(name):
		return
	var extent := ModelKit.size(name)
	_model(batch, name, at, yaw, 1.0)
	_block_box(chunk, at, Vector2(extent.x * 0.5, extent.z * 0.5), yaw)
	_box_collider(chunk, ProjectileSurfaces.METAL, at + Vector3.UP * extent.y * 0.5, extent, yaw)


# ---------------------------------------------------------------- primitives

func _pose(at: Vector3, size: Vector3, yaw := 0.0, tilt := Vector2.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(tilt.x, yaw, tilt.y)).scaled_local(size), at)


# A cylinder or box running from a base point along a direction.
func _limb(batch: Batch, kind: StringName, base: Vector3, direction: Vector3, length: float, thickness: float, color: Color) -> void:
	var up := direction.normalized()
	var helper := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := up.cross(helper).normalized()
	var z := x.cross(up)
	var basis := Basis(x, up, z).scaled_local(Vector3(thickness, length, thickness))
	batch.add(kind, Transform3D(basis, base + up * length * 0.5), color)


func _block_circle(chunk: Chunk, at: Vector3, radius: float) -> void:
	var obstacle := Obstacle.new()
	obstacle.center = Vector2(at.x, at.z)
	obstacle.half = Vector2(radius, radius)
	obstacle.reach = radius
	_register(chunk, obstacle)


func _block_box(chunk: Chunk, at: Vector3, half: Vector2, yaw: float) -> void:
	var obstacle := Obstacle.new()
	obstacle.round = false
	obstacle.center = Vector2(at.x, at.z)
	obstacle.half = half
	obstacle.axis = Vector2(cos(yaw), -sin(yaw))
	obstacle.side = Vector2(sin(yaw), cos(yaw))
	obstacle.reach = half.length()
	_register(chunk, obstacle)


func _register(chunk: Chunk, obstacle: Obstacle) -> void:
	obstacle.owner_key = chunk.key
	chunk.obstacles.append(obstacle)
	var span := obstacle.reach + OBSTACLE_MARGIN
	for cx in range(floori((obstacle.center.x - span) / CELL), floori((obstacle.center.x + span) / CELL) + 1):
		for cz in range(floori((obstacle.center.y - span) / CELL), floori((obstacle.center.y + span) / CELL) + 1):
			var cell := Vector2i(cx, cz)
			if not cells.has(cell):
				cells[cell] = []
			cells[cell].append(obstacle)
			chunk.cells[cell] = true


func _collider(chunk: Chunk, surface: StringName, shape: Shape3D, pose: Transform3D) -> void:
	var body: StaticBody3D = chunk.bodies.get(surface)
	if body == null:
		body = StaticBody3D.new()
		body.collision_layer = ProjectileSurfaces.LAYER
		body.collision_mask = 0
		body.set_meta(&"projectile_surface", surface)
		chunk.node.add_child(body)
		chunk.bodies[surface] = body
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.transform = pose
	body.add_child(holder)


func _box_collider(chunk: Chunk, surface: StringName, center: Vector3, size: Vector3, yaw := 0.0) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_collider(chunk, surface, shape, Transform3D(Basis(Vector3.UP, yaw), center))


func _post_collider(chunk: Chunk, surface: StringName, at: Vector3, radius: float, height: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	_collider(chunk, surface, shape, Transform3D(Basis.IDENTITY, at + Vector3.UP * height * 0.5))


# ---------------------------------------------------------------- landmarks

func _rock(chunk: Chunk, batch: Batch, at: Vector3, size: float, color: Color, rng: RandomNumberGenerator) -> void:
	if _has_model("rock_b"):
		# A scanned boulder or slab, sunk a little so no edge floats, with loose stones around.
		var boulder := "rock_b" if rng.randf() < 0.55 else "rock_c"
		var extent := ModelKit.size(boulder)
		var scale := size * 1.35 / maxf(extent.x, extent.z)
		var tilt := Vector2(rng.randf_range(-0.08, 0.08), rng.randf_range(-0.08, 0.08))
		_model(batch, boulder, at - Vector3.UP * extent.y * scale * 0.06, rng.randf() * TAU, scale, color, tilt)
		var stone := ModelKit.size("rock_a")
		for i in rng.randi_range(1, 3):
			var chip := rng.randf_range(0.2, 0.45) * size
			var near := at + Vector3(rng.randf_range(-1.2, 1.2), 0, rng.randf_range(-1.2, 1.2)) * size
			_model(batch, "rock_a", near - Vector3.UP * chip * 0.05, rng.randf() * TAU, chip * 1.3 / stone.z, color.darkened(0.1))
		_block_circle(chunk, at, size * 0.6)
		if size > 0.9:
			_post_collider(chunk, ProjectileSurfaces.STONE, at, size * 0.58, size * 0.75)
		return
	batch.add(&"rock", _pose(at + Vector3.UP * size * 0.18, Vector3(size * 1.3, size * 0.78, size), rng.randf() * TAU, Vector2(rng.randf_range(-0.2, 0.2), rng.randf_range(-0.2, 0.2))), color)
	for i in rng.randi_range(1, 3):
		var chip := rng.randf_range(0.2, 0.45) * size
		var near := at + Vector3(rng.randf_range(-1.2, 1.2), 0, rng.randf_range(-1.2, 1.2)) * size
		batch.add(&"rock", _pose(near + Vector3.UP * chip * 0.15, Vector3(chip * 1.3, chip * 0.7, chip), rng.randf() * TAU), color.darkened(0.1))
	_block_circle(chunk, at, size * 0.6)
	if size > 0.9:
		_post_collider(chunk, ProjectileSurfaces.STONE, at, size * 0.58, size * 0.75)


func _dead_tree(chunk: Chunk, batch: Batch, at: Vector3, size: float, rng: RandomNumberGenerator, bark: Color, burnt := false) -> void:
	var height := (3.4 if not burnt else rng.randf_range(3.6, 5.6)) * size
	var lean := Vector3(rng.randf_range(-0.12, 0.12), 1.0, rng.randf_range(-0.12, 0.12)).normalized()
	if burnt:
		Woodland21.charred(batch, at, size, height, lean, rng)
	else:
		_limb(batch, &"cyl", at, lean, height, 0.3 * size, bark)
		batch.add(&"cone", _pose(at + Vector3.UP * 0.25 * size, Vector3(0.7, 0.55, 0.7) * size, rng.randf() * TAU), bark.darkened(0.15))
		for i in rng.randi_range(2, 4):
			var rise := rng.randf_range(0.45, 0.9) * height
			var spin := rng.randf() * TAU
			var direction := Vector3(cos(spin), rng.randf_range(0.5, 1.2), sin(spin)).normalized()
			_limb(batch, &"cyl", at + lean * rise, direction, rng.randf_range(0.8, 1.6) * size, 0.11 * size, bark)
	if burnt and rng.randf() < 0.6:
		batch.add(&"glow", _pose(at + Vector3(0.18, 0.12, 0.1) * size, Vector3(0.22, 0.12, 0.2) * size), Color(1.0, 0.36, 0.08))
	_block_circle(chunk, at, 0.32 * size)
	_post_collider(chunk, ProjectileSurfaces.EARTH, at, 0.2 * size, height)


func _pine(chunk: Chunk, batch: Batch, at: Vector3, size: float, rng: RandomNumberGenerator) -> void:
	Woodland21.pine(batch, at, size, rng)
	_block_circle(chunk, at, 0.55 * size)
	_post_collider(chunk, ProjectileSurfaces.EARTH, at, 0.6 * size, 3.6 * size)


func _car(chunk: Chunk, batch: Batch, at: Vector3, yaw: float, paint: Color, rng: RandomNumberGenerator, wrecked: bool) -> void:
	var site = breakage.start(chunk, batch, &"car", at, yaw) if breakage != null else null
	var basis := Basis(Vector3.UP, yaw)
	var roll := rng.randf_range(-0.07, 0.07) if wrecked else 0.0
	var coat := paint.darkened(rng.randf_range(0.0, 0.35)) if wrecked else paint
	if wrecked and rng.randf() < 0.5:
		coat = coat.lerp(Color("#6a3a22"), 0.45)
	var lift := Vector3.UP * (0.04 if wrecked else 0.0)
	batch.add(&"box", _pose(at + Vector3.UP * 0.62 + lift, Vector3(4.3, 0.72, 1.84), yaw, Vector2(roll, 0)), coat)
	batch.add(&"box", _pose(at + basis * Vector3(-0.35, 1.23, 0) + lift, Vector3(2.25, 0.58, 1.66), yaw, Vector2(roll, 0)), Color("#1a2024"))
	batch.add(&"box", _pose(at + basis * Vector3(-0.35, 1.53, 0) + lift, Vector3(2.05, 0.06, 1.6), yaw, Vector2(roll, 0)), coat)
	for corner: Vector2 in [Vector2(1.38, 0.86), Vector2(-1.38, 0.86), Vector2(1.38, -0.86), Vector2(-1.38, -0.86)]:
		if wrecked and rng.randf() < 0.15:
			continue
		var wheel := Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5).scaled_local(Vector3(0.66, 0.26, 0.66)), at + basis * Vector3(corner.x, 0.33, corner.y))
		batch.add(&"cyl", wheel, Color("#141414"))
	# Lights: dead and dark, or still glowing on the night streets.
	var lit := bool(map.get("night", false)) and not wrecked and rng.randf() < 0.3
	for z: float in [-0.62, 0.62]:
		batch.add(&"glowbox" if lit else &"box", _pose(at + basis * Vector3(2.16, 0.72, z), Vector3(0.05, 0.14, 0.3), yaw), Color(1.0, 0.92, 0.7) if lit else Color("#c9c3b4"))
		batch.add(&"glowbox" if lit else &"box", _pose(at + basis * Vector3(-2.16, 0.72, z), Vector3(0.05, 0.12, 0.28), yaw), Color(1.0, 0.1, 0.05) if lit else Color("#5a1a14"))
	_block_box(chunk, at, Vector2(2.2, 0.98), yaw)
	_box_collider(chunk, ProjectileSurfaces.METAL, at + Vector3.UP * 0.8, Vector3(4.3, 1.6, 1.84), yaw)
	if site != null:
		for x: float in [-1.31, 0.61]:
			for z: float in [-0.74, 0.74]:
				batch.add(&"box", _pose(at + basis * Vector3(x, 1.23, z) + lift, Vector3(0.1, 0.62, 0.1), yaw), coat)
		breakage.register(self, chunk, batch, site)


func _truck(chunk: Chunk, batch: Batch, at: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var coat: Color = [Color("#6a2a22"), Color("#2c4a5c"), Color("#5a5a4a")][rng.randi() % 3]
	batch.add(&"box", _pose(at + basis * Vector3(2.9, 1.25, 0), Vector3(2.0, 2.1, 2.3), yaw), coat)
	batch.add(&"box", _pose(at + basis * Vector3(3.35, 1.7, 0), Vector3(1.0, 0.7, 2.1), yaw), Color("#1a2024"))
	batch.add(&"box", _pose(at + basis * Vector3(-1.0, 1.65, 0), Vector3(5.6, 2.7, 2.45), yaw), Color("#9a958c"))
	batch.add(&"box", _pose(at + basis * Vector3(-1.0, 3.04, 0), Vector3(5.5, 0.12, 2.35), yaw), Color("#f2f6fa"))
	batch.add(&"box", _pose(at + basis * Vector3(2.9, 2.33, 0), Vector3(1.9, 0.1, 2.2), yaw), Color("#f2f6fa"))
	for x: float in [2.9, -0.4, -2.6]:
		for z: float in [1.08, -1.08]:
			batch.add(&"cyl", Transform3D(basis * Basis(Vector3.RIGHT, PI * 0.5).scaled_local(Vector3(0.95, 0.34, 0.95)), at + basis * Vector3(x, 0.48, z)), Color("#141414"))
	_block_box(chunk, at + basis * Vector3(0.55, 0, 0), Vector2(4.05, 1.25), yaw)
	_box_collider(chunk, ProjectileSurfaces.METAL, at + basis * Vector3(0.55, 1.5, 0), Vector3(8.1, 3.0, 2.45), yaw)


func _container(chunk: Chunk, batch: Batch, at: Vector3, yaw: float, coat: Color, stack: int) -> void:
	var site = breakage.start(chunk, batch, &"container", at, yaw) if breakage != null else null
	var basis := Basis(Vector3.UP, yaw)
	for level in stack:
		var tint := coat if level == 0 else coat.lerp(Color("#5a6066"), 0.5)
		var lift := 1.3 + level * 2.6
		batch.add(&"box", _pose(at + Vector3.UP * lift, Vector3(6.06, 2.59, 2.44), yaw), tint)
		for rib in 5:
			var x := -2.4 + rib * 1.2
			for z: float in [1.235, -1.235]:
				batch.add(&"box", _pose(at + basis * Vector3(x, lift, z), Vector3(0.16, 2.45, 0.05), yaw), tint.darkened(0.25))
		if site != null and level == 0:
			for side: float in [-1.0, 1.0]:
				batch.add(&"box", _pose(at + basis * Vector3(3.07, lift, side * 0.6), Vector3(0.08, 2.5, 1.18), yaw), tint.darkened(0.25))
				batch.add(&"box", _pose(at + basis * Vector3(3.14, lift, side * 0.24), Vector3(0.07, 2.3, 0.06), yaw), Color("#acb2aa"))
		else:
			batch.add(&"box", _pose(at + basis * Vector3(3.04, lift, 0), Vector3(0.05, 2.5, 2.38), yaw), tint.darkened(0.35))
	_block_box(chunk, at, Vector2(3.03, 1.22), yaw)
	_box_collider(chunk, ProjectileSurfaces.METAL, at + Vector3.UP * 1.3 * stack, Vector3(6.06, 2.6 * stack, 2.44), yaw)
	if site != null:
		breakage.register(self, chunk, batch, site)


func _crane(chunk: Chunk, batch: Batch, at: Vector3, yaw: float) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var steel := Color("#c9952f")
	for corner: Vector2 in [Vector2(4.0, 3.2), Vector2(-4.0, 3.2), Vector2(4.0, -3.2), Vector2(-4.0, -3.2)]:
		var foot := at + basis * Vector3(corner.x, 0, corner.y)
		batch.add(&"box", _pose(foot + Vector3.UP * 6.5, Vector3(0.6, 13.0, 0.6), yaw), steel)
		_block_circle(chunk, foot, 0.5)
		_box_collider(chunk, ProjectileSurfaces.METAL, foot + Vector3.UP * 2.0, Vector3(0.6, 4.0, 0.6), yaw)
	for z: float in [3.2, -3.2]:
		batch.add(&"box", _pose(at + basis * Vector3(0, 12.6, z), Vector3(8.6, 0.7, 0.7), yaw), steel)
	batch.add(&"box", _pose(at + basis * Vector3(3.0, 13.3, 0), Vector3(20.0, 0.8, 1.2), yaw), steel.darkened(0.1))
	batch.add(&"box", _pose(at + basis * Vector3(-1.0, 14.2, 0), Vector3(3.0, 1.6, 2.4), yaw), Color("#4a4f55"))
	batch.add(&"cyl", _pose(at + basis * Vector3(9.0, 9.0, 0), Vector3(0.05, 8.0, 0.05), yaw), Color("#202020"))


func _crates(chunk: Chunk, batch: Batch, at: Vector3, rng: RandomNumberGenerator) -> void:
	var wood := [Color("#8a6a42"), Color("#7a5a36"), Color("#96784c")]
	var count := rng.randi_range(2, 4)
	if _has_model("crate"):
		# A dump of chests, drums and gas bottles; the first chest may carry another.
		var chest := ModelKit.size("crate")
		for i in count:
			var spot := at + Vector3(rng.randf_range(-0.9, 0.9), 0, rng.randf_range(-0.9, 0.9))
			var spin := rng.randf() * TAU
			var pick := rng.randf()
			if i == 0 or pick < 0.5:
				var scale := rng.randf_range(1.0, 1.25)
				_model(batch, "crate", spot, spin, scale)
				if i == 0 and rng.randf() < 0.5:
					_model(batch, "crate", spot + Vector3.UP * chest.y * scale, spin + rng.randf_range(-0.3, 0.3), scale * 0.95)
			elif pick < 0.8:
				_model(batch, "drum", spot, spin, 0.96)
			else:
				_model(batch, "lpg", spot, spin, 1.0)
		_block_circle(chunk, at, 1.45)
		_post_collider(chunk, ProjectileSurfaces.EARTH, at, 1.2, 1.3)
		return
	for i in count:
		var size := rng.randf_range(0.9, 1.25)
		var spot := at + Vector3(rng.randf_range(-0.9, 0.9), 0, rng.randf_range(-0.9, 0.9))
		var spin := rng.randf() * TAU
		batch.add(&"box", _pose(spot + Vector3.UP * size * 0.5, Vector3.ONE * size, spin), wood[rng.randi() % wood.size()])
		if i == 0 and rng.randf() < 0.5:
			batch.add(&"box", _pose(spot + Vector3.UP * size * 1.45, Vector3.ONE * size * 0.88, spin + 0.3), wood[rng.randi() % wood.size()])
	_block_circle(chunk, at, 1.45)
	_post_collider(chunk, ProjectileSurfaces.EARTH, at, 1.2, 1.3)


func _lamp(chunk: Chunk, batch: Batch, at: Vector3, yaw: float) -> void:
	var site = breakage.start(chunk, batch, &"lamp", at, yaw) if breakage != null else null
	var basis := Basis(Vector3.UP, yaw)
	batch.add(&"cyl", _pose(at + Vector3.UP * 2.6, Vector3(0.14, 5.2, 0.14)), Color("#3a3d40"))
	batch.add(&"box", _pose(at + basis * Vector3(0, 5.15, 0.75), Vector3(0.1, 0.1, 1.5), yaw), Color("#3a3d40"))
	batch.add(&"box", _pose(at + basis * Vector3(0, 5.08, 1.45), Vector3(0.36, 0.12, 0.5), yaw), Color("#2a2c2e"))
	var bulb := at + basis * Vector3(0, 4.98, 1.45)
	batch.add(&"glow", _pose(bulb, Vector3(0.3, 0.1, 0.42), yaw), Color(1.0, 0.82, 0.5))
	chunk.lamps.append(bulb)
	_block_circle(chunk, at, 0.2)
	if site != null:
		breakage.register(self, chunk, batch, site)


func _pole(chunk: Chunk, batch: Batch, at: Vector3, yaw: float) -> void:
	var site = breakage.start(chunk, batch, &"pole", at, yaw) if breakage != null else null
	batch.add(&"cyl", _pose(at + Vector3.UP * 3.5, Vector3(0.24, 7.0, 0.24), 0.0, Vector2(0.03, -0.02)), Color("#4e3c2c"))
	batch.add(&"box", _pose(at + Vector3.UP * 6.5, Vector3(2.2, 0.13, 0.13), yaw), Color("#4e3c2c"))
	for x: float in [-0.9, 0.0, 0.9]:
		batch.add(&"cyl", _pose(at + Basis(Vector3.UP, yaw) * Vector3(x, 6.66, 0), Vector3(0.08, 0.2, 0.08)), Color("#7d8a86"))
	_block_circle(chunk, at, 0.22)
	if site != null:
		breakage.register(self, chunk, batch, site)


func _fence(chunk: Chunk, batch: Batch, at: Vector3, yaw: float, length: float, rng: RandomNumberGenerator) -> void:
	var site = breakage.start(chunk, batch, &"fence", at, yaw) if breakage != null else null
	var basis := Basis(Vector3.UP, yaw)
	var wood := Color("#6a5640")
	var posts := maxi(2, roundi(length / 2.4) + 1)
	var spacing := length / (posts - 1)
	var broken := rng.randi_range(-1, posts - 2)
	for i in posts:
		var x := -length * 0.5 + i * spacing
		batch.add(&"cyl", _pose(at + basis * Vector3(x, 0.65, 0), Vector3(0.11, 1.3, 0.11), 0.0, Vector2(rng.randf_range(-0.08, 0.08), rng.randf_range(-0.08, 0.08))), wood)
		if i < posts - 1 and i != broken:
			for rail: float in [0.45, 1.0]:
				batch.add(&"box", _pose(at + basis * Vector3(x + spacing * 0.5, rail, 0), Vector3(spacing, 0.09, 0.05), yaw), wood.lightened(0.08))
	if broken >= 0:
		var gap := -length * 0.5 + (broken + 0.5) * spacing
		var left := (gap - spacing * 0.5 + length * 0.5) * 0.5
		var right := (length * 0.5 - gap - spacing * 0.5) * 0.5
		if left > 0.1:
			_block_box(chunk, at + basis * Vector3(-length * 0.5 + left, 0, 0), Vector2(left, 0.15), yaw)
		if right > 0.1:
			_block_box(chunk, at + basis * Vector3(length * 0.5 - right, 0, 0), Vector2(right, 0.15), yaw)
	else:
		_block_box(chunk, at, Vector2(length * 0.5, 0.15), yaw)
	if site != null:
		breakage.register(self, chunk, batch, site)


func _barrier(chunk: Chunk, batch: Batch, at: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var count := rng.randi_range(2, 4)
	if _has_model("barrier_striped"):
		# Precast concrete blocks: a row of one kind, each set down slightly off line.
		var block := "barrier_striped" if rng.randf() < 0.6 else "barrier_plain"
		var extent := ModelKit.size(block)
		for i in count:
			var x := (i - (count - 1) * 0.5) * (extent.x + 0.06)
			var spin := yaw + rng.randf_range(-0.08, 0.08)
			var spot := at + basis * Vector3(x, 0, rng.randf_range(-0.15, 0.15))
			_model(batch, block, spot, spin, 1.0)
			_block_box(chunk, spot, Vector2(extent.x * 0.5, extent.z * 0.5), spin)
			_box_collider(chunk, ProjectileSurfaces.CONCRETE, spot + Vector3.UP * extent.y * 0.5, extent, spin)
		return
	for i in count:
		var x := (i - (count - 1) * 0.5) * 2.25
		var spin := yaw + rng.randf_range(-0.12, 0.12)
		var spot := at + basis * Vector3(x, 0, rng.randf_range(-0.2, 0.2))
		batch.add(&"box", _pose(spot + Vector3.UP * 0.42, Vector3(2.05, 0.84, 0.62), spin), Color("#a7a49c"))
		batch.add(&"box", _pose(spot + Vector3.UP * 0.62, Vector3(2.06, 0.14, 0.64), spin), Color("#c94a2c") if i % 2 == 0 else Color("#e8e2d0"))
		_block_box(chunk, spot, Vector2(1.03, 0.34), spin)
		_box_collider(chunk, ProjectileSurfaces.CONCRETE, spot + Vector3.UP * 0.42, Vector3(2.05, 0.84, 0.62), spin)


func _sandbags(chunk: Chunk, batch: Batch, at: Vector3, yaw: float) -> void:
	for row in 2:
		for i in 7:
			var angle := yaw + (i - 3) * 0.32 + row * 0.16
			var spot := at + Vector3(sin(angle), 0, cos(angle)) * 2.0
			batch.add(&"ball", _pose(spot + Vector3.UP * (0.16 + row * 0.27), Vector3(0.78, 0.3, 0.42), angle + PI * 0.5), Color("#8a7a58") if (i + row) % 2 == 0 else Color("#7a6c4c"))
	for i in 3:
		var angle := yaw + (i - 1) * 0.75
		var spot := at + Vector3(sin(angle), 0, cos(angle)) * 2.0
		_block_circle(chunk, spot, 0.65)
		_post_collider(chunk, ProjectileSurfaces.EARTH, spot, 0.6, 0.6)


func _tank(chunk: Chunk, batch: Batch, at: Vector3, radius: float, height: float) -> void:
	batch.add(&"cyl", _pose(at + Vector3.UP * height * 0.5, Vector3(radius * 2.0, height, radius * 2.0)), Color("#b8b2a4"))
	batch.add(&"cone", _pose(at + Vector3.UP * (height + 0.25), Vector3(radius * 2.0, 0.5, radius * 2.0)), Color("#a09a8c"))
	batch.add(&"cyl", _pose(at + Vector3.UP * height * 0.3, Vector3(radius * 2.02, 0.3, radius * 2.02)), Color("#8a3a2a"))
	batch.add(&"box", _pose(at + Vector3(radius + 0.06, height * 0.5, 0), Vector3(0.06, height, 0.4)), Color("#55504a"))
	_block_circle(chunk, at, radius)
	_post_collider(chunk, ProjectileSurfaces.METAL, at, radius, height)


func _bones(batch: Batch, at: Vector3, rng: RandomNumberGenerator) -> void:
	var bone := Color("#ddd4bc")
	batch.add(&"ball", _pose(at + Vector3(0.4, 0.12, 0.2), Vector3(0.26, 0.22, 0.3), rng.randf() * TAU), bone)
	for i in 6:
		var direction := Vector3(1, rng.randf_range(0.2, 0.6), rng.randf_range(-0.3, 0.3)).normalized()
		_limb(batch, &"cyl", at + Vector3(-0.4 + i * 0.14, 0.02, -0.25), direction.rotated(Vector3.UP, rng.randf_range(-0.4, 0.4) + PI * 0.5), 0.55, 0.05, bone)
	for i in 3:
		_limb(batch, &"cyl", at + Vector3(rng.randf_range(-1.2, 1.2), 0.03, rng.randf_range(-1.2, 1.2)), Vector3(rng.randf_range(-1, 1), 0.05, rng.randf_range(-1, 1)), rng.randf_range(0.3, 0.6), 0.06, bone)


func _log(chunk: Chunk, batch: Batch, at: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	var length := rng.randf_range(3.5, 5.0)
	var bark := Color("#3a2a20") if style != 3 else Color("#4a3628")
	batch.add(&"cyl", Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, PI * 0.5).scaled_local(Vector3(0.5, length, 0.5)), at + Vector3.UP * 0.25), bark)
	batch.add(&"cyl", _pose(at + Basis(Vector3.UP, yaw) * Vector3(length * 0.5 + 0.4, 0.3, 0), Vector3(0.55, 0.6, 0.55)), bark.darkened(0.1))
	if style == 3:
		batch.add(&"box", Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(length * 0.95, 0.08, 0.32)), at + Vector3.UP * 0.52), Color("#eef3f8"))
	_block_box(chunk, at, Vector2(length * 0.5, 0.3), yaw)
	_box_collider(chunk, ProjectileSurfaces.EARTH, at + Vector3.UP * 0.25, Vector3(length, 0.5, 0.5), yaw)


func _mesa(chunk: Chunk, batch: Batch, at: Vector3, rng: RandomNumberGenerator, stones: Array) -> void:
	var base := stones[rng.randi() % stones.size()] as Color
	var radius := rng.randf_range(2.4, 3.3)
	var height := 0.0
	var spin := rng.randf() * TAU
	for layer in 4:
		var width := radius * (1.0 - layer * 0.16) * 2.0
		var tall := rng.randf_range(1.6, 2.6)
		var band := base.lightened(0.08) if layer % 2 == 0 else base.darkened(0.08)
		batch.add(&"rock", _pose(at + Vector3.UP * (height + tall * 0.5), Vector3(width, tall * 1.25, width * 0.85), spin + layer * 0.7), band)
		height += tall * 0.9
	_block_circle(chunk, at, radius * 0.95)
	_post_collider(chunk, ProjectileSurfaces.STONE, at, radius * 0.9, height)


func _cactus(chunk: Chunk, batch: Batch, at: Vector3, size: float, rng: RandomNumberGenerator) -> void:
	var skin: Color = [Color("#4f7a3a"), Color("#5c8442"), Color("#46703a")][rng.randi() % 3]
	var tall := 2.6 * size
	batch.add(&"cyl", _pose(at + Vector3.UP * tall * 0.5, Vector3(0.42, tall, 0.42) * Vector3(size, 1, size)), skin)
	batch.add(&"ball", _pose(at + Vector3.UP * tall, Vector3(0.42, 0.42, 0.42) * size), skin)
	for side: float in [-1.0, 1.0]:
		if rng.randf() < 0.3:
			continue
		var rise := rng.randf_range(0.9, 1.5) * size
		var spin := rng.randf() * PI
		var out := Vector3(cos(spin), 0, sin(spin)) * side
		_limb(batch, &"cyl", at + Vector3.UP * rise, out, 0.55 * size, 0.3 * size, skin)
		var elbow := at + Vector3.UP * rise + out * 0.55 * size
		_limb(batch, &"cyl", elbow, Vector3.UP, rng.randf_range(0.6, 1.0) * size, 0.28 * size, skin)
	_block_circle(chunk, at, 0.35 * size)
	_post_collider(chunk, ProjectileSurfaces.EARTH, at, 0.25 * size, tall)


func _house(chunk: Chunk, batch: Batch, at: Vector3, size: Vector2, wall: Color, roof: Color, rng: RandomNumberGenerator, facing: Vector2) -> void:
	var height := rng.randf_range(2.9, 3.6)
	batch.add(&"box", _pose(at + Vector3.UP * height * 0.5, Vector3(size.x, height, size.y)), wall)
	batch.add(&"box", _pose(at + Vector3.UP * 0.2, Vector3(size.x + 0.2, 0.4, size.y + 0.2)), wall.darkened(0.3))
	# Gable roof: two slabs meeting along the long axis.
	var pitch := 0.5
	var span := size.y * 0.5 / cos(pitch) + 0.35
	for sign: float in [-1.0, 1.0]:
		var slab := Transform3D(Basis(Vector3.RIGHT, sign * pitch).scaled_local(Vector3(size.x + 0.6, 0.16, span)), at + Vector3(0, height + tan(pitch) * size.y * 0.25, sign * size.y * 0.25))
		batch.add(&"box", slab, roof)
		batch.add(&"box", _pose(at + Vector3(sign * size.x * 0.5, height + 0.42, 0), Vector3(0.06, 0.8, size.y * 0.55)), wall.darkened(0.08))
	# Door and windows on the street side; at night some windows are still lit.
	var x_facing := absf(facing.x) > absf(facing.y)
	var front := Vector3(signf(facing.x) * (size.x * 0.5 + 0.03), 0, 0) if x_facing else Vector3(0, 0, signf(facing.y) * (size.y * 0.5 + 0.03))
	var along := Vector3(0, 0, 1) if x_facing else Vector3(1, 0, 0)
	var face_length := size.y if x_facing else size.x
	batch.add(&"box", _pose(at + front + Vector3.UP * 1.05, Vector3(0.06, 2.1, 0.95) if x_facing else Vector3(0.95, 2.1, 0.06)), Color("#2a1e16"))
	var night := bool(map.get("night", false))
	for offset: float in [-0.3, 0.3]:
		var lit := night and rng.randf() < 0.45
		var pane := _pose(at + front + along * offset * face_length + Vector3.UP * 1.75, Vector3(0.06, 0.9, 1.1) if x_facing else Vector3(1.1, 0.9, 0.06))
		batch.add(&"glowbox" if lit else &"box", pane, Color(1.0, 0.72, 0.38) if lit else Color("#1a2228"))
	for sign: float in [-1.0, 1.0]:
		var side := Vector3(0, 0, sign * (size.y * 0.5 + 0.03)) if x_facing else Vector3(sign * (size.x * 0.5 + 0.03), 0, 0)
		var lit := night and rng.randf() < 0.25
		var pane := _pose(at + side + Vector3.UP * 1.75, Vector3(1.1, 0.9, 0.06) if x_facing else Vector3(0.06, 0.9, 1.1))
		batch.add(&"glowbox" if lit else &"box", pane, Color(1.0, 0.68, 0.34) if lit else Color("#1a2228"))
	_block_box(chunk, at, Vector2(size.x * 0.5 + 0.1, size.y * 0.5 + 0.1), 0.0)
	_box_collider(chunk, ProjectileSurfaces.CONCRETE, at + Vector3.UP * height * 0.5, Vector3(size.x, height, size.y))
