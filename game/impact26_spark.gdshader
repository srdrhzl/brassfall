shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float along = 1.0 - smoothstep(0.65, 1.0, abs(p.x));
	float tip = smoothstep(-1.0, 0.77, p.x);
	float core = exp(-p.y * p.y * 42.0) * along * (0.28 + 0.72 * tip);
	float glow = exp(-p.y * p.y * 4.0) * along * tip;
	ALBEDO = mix(vec3(1.0, 0.25, 0.025), COLOR.rgb, COLOR.a) + vec3(0.37, 0.50, 0.52) * core;
	ALPHA = COLOR.a * (core + 0.32 * glow);
}
