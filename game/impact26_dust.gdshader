shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
float random_cell(vec2 p) {
	vec3 v = fract(vec3(p.xyx) * vec3(0.1031,0.1030,0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}
float noise_cell(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(random_cell(i),random_cell(i+vec2(1,0)),f.x),
		mix(random_cell(i+vec2(0,1)),random_cell(i+vec2(1)),f.x),f.y);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 q = p * 3.2 + vec2(COLOR.a * 1.33, -COLOR.a * 0.84);
	float detail = noise_cell(q) * 0.57 + noise_cell(q * 2.7) * 0.28 + noise_cell(q * 6.9) * 0.15;
	float density = 1.0 - smoothstep(0.04, 0.90, length(p) + (0.50 - detail) * 0.43);
	ALBEDO = COLOR.rgb * (0.54 + detail * 0.61 + (1.0 - UV.y) * 0.18);
	ALPHA = COLOR.a * density * smoothstep(0.08, 0.72, detail);
}
