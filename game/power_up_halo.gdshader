shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// A soft glow disc behind a power-up token; it pulses with TIME.
uniform vec4 color : source_color = vec4(1.0);

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float pulse = 0.82 + 0.18 * sin(TIME * 6.0);
	float core = exp(-r * r * 7.0);
	float rays = pow(max(0.0, cos(atan(UV.y - 0.5, UV.x - 0.5) * 6.0 + TIME * 1.6)), 6.0) * exp(-r * 3.0) * 0.5;
	float glow = (core * 0.9 + rays) * pulse * (1.0 - smoothstep(0.75, 1.0, r));
	ALBEDO = color.rgb * glow * 1.6;
	ALPHA = clamp(glow, 0.0, 1.0);
}
