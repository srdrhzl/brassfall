shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled, specular_schlick_ggx;
// A shell of ice around a frozen walker: clear at the middle, frosted at the rim, with cracks.
uniform vec4 tint : source_color = vec4(0.72, 0.9, 1.0, 1.0);
uniform float strength = 1.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float cracks(vec2 p) {
	vec2 cell = floor(p);
	vec2 local = fract(p);
	float first = 8.0;
	float second = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 r = o + vec2(hash(cell + o), hash(cell + o + 17.0)) - local;
			float d = dot(r, r);
			if (d < first) { second = first; first = d; } else if (d < second) { second = d; }
		}
	}
	return 1.0 - smoothstep(0.0, 0.06, sqrt(second) - sqrt(first));
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(1.0 - facing, 1.8);
	float crack = cracks(UV * vec2(9.0, 5.0));
	ALBEDO = mix(tint.rgb * 0.75, vec3(1.0), rim * 0.6 + crack * 0.5);
	EMISSION = tint.rgb * (0.12 + 0.35 * rim + 0.4 * crack);
	ROUGHNESS = 0.08;
	METALLIC = 0.0;
	ALPHA = clamp((0.22 + rim * 0.62 + crack * 0.35) * strength, 0.0, 0.92);
}
