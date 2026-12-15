shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 wet_color : source_color = vec4(0.32, 0.047, 0.063, 1.0);
uniform vec4 dry_color : source_color = vec4(0.20, 0.047, 0.039, 1.0);
varying flat vec4 pattern;
varying flat float opacity;

void vertex() {
	pattern = INSTANCE_CUSTOM;
	opacity = COLOR.a;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 g = fract(p);
	vec2 smooth_g = g * g * (3.0 - 2.0 * g);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), smooth_g.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0)), smooth_g.x), smooth_g.y);
}

uniform sampler2D splatter : filter_linear;
uniform sampler2D radial_mask : filter_linear, repeat_disable;
uniform bool use_radial = false;
void fragment() {
	float dryness = pattern.x;
	float seed = 18.0 * pattern.y;
	float hardness = pattern.z;
	float momentum = pattern.w;
	vec2 p = UV * 2.0 - 1.0;
	vec2 body = p + vec2(0.022, 0.09 * momentum);
	float angle = atan(body.y, body.x);
	float outline = 0.57 + 0.074 * sin(5.0 * angle + seed)
		+ 0.053 * sin(9.0 * angle - seed) + 0.030 * sin(14.0 * angle + seed);
	outline += 0.038 * noise(body * 21.0 + seed);
	float radius = length(body);
	float pool = 1.0 - smoothstep(outline - 0.040, outline + 0.018 + (1.0 - hardness) * 0.017, radius);
	float shape;
	if (!use_radial) {
	float flecks = 0.0;
	for (int i = 0; i < 5; i++) {
		float id = float(i);
		float row = hash(vec2(seed, id + 8.0));
		float a = mix(-2.85, 0.10, row);
		vec2 center = vec2(cos(a), sin(a)) * mix(0.60, 0.87, hash(vec2(seed + 7.0, id)));
		center.y -= momentum * 0.08;
		vec2 oval = (p - center) / vec2(0.027 + row * 0.028, 0.051 + row * 0.034);
		flecks = max(flecks, 1.0 - smoothstep(0.67, 1.00, length(oval)));
	}
	shape = max(max(pool, flecks * 0.84), smoothstep(0.03, 0.38, texture(splatter, UV).g));
	} else {
		float radial = texture(radial_mask, UV).g;
		shape = max(smoothstep(0.018,0.31,radial), pool * (1.0-smoothstep(0.16,0.47,radius)));
	}
	if (shape < 0.01) {
		discard;
	}
	float grain = noise(p * 31.0 + seed);
	float core = noise(p * 4.1 - seed);
	float edge = smoothstep(outline - 0.10, outline, radius);
	vec3 liquid = mix(wet_color.rgb, dry_color.rgb, dryness);
	liquid *= mix(0.76, 1.11, grain) * mix(0.90, 1.07, core);
	float sheen = (1.0 - dryness) * smoothstep(0.75, 0.90, core * 0.58 + grain * 0.42);
	liquid += vec3(0.071, 0.039, 0.031) * sheen * mix(0.48, 0.82, hardness);
	ALBEDO = liquid;
	ALPHA = shape * opacity * mix(0.93, 0.69, edge) * mix(0.79, 1.0, grain);
}
