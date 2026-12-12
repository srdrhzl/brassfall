shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// The shield bubble: a bright rim, hex cells and a sweep of light running up it.
uniform float strength = 1.0;
uniform vec4 color : source_color = vec4(0.35, 0.85, 1.0, 1.0);

float hex_edge(vec2 p) {
	p *= vec2(1.0, 1.1547);
	vec2 a = mod(p, vec2(1.0, 1.732)) - vec2(0.5, 0.866);
	vec2 b = mod(p - vec2(0.5, 0.866), vec2(1.0, 1.732)) - vec2(0.5, 0.866);
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	vec2 q = abs(g);
	float d = max(q.x * 0.866 + q.y * 0.5, q.y);
	return smoothstep(0.40, 0.48, d);
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(1.0 - facing, 2.6);
	float cells = hex_edge(UV * vec2(18.0, 9.0));
	float band = exp(-pow((fract(UV.y + TIME * 0.45) - 0.5) * 9.0, 2.0));
	float glow = (rim * 1.3 + cells * (0.10 + 0.35 * band) + 0.05) * strength;
	ALBEDO = color.rgb * glow;
	ALPHA = clamp(glow, 0.0, 1.0);
}
