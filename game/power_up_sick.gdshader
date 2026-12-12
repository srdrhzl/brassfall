shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
// Overlay on a poisoned or diseased walker: a sickly glow at the silhouette that throbs.
uniform vec4 color : source_color = vec4(0.4, 1.0, 0.2, 1.0);
uniform float phase = 0.0;

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(1.0 - facing, 2.0);
	float throb = 0.65 + 0.35 * sin(TIME * 7.0 + phase);
	ALBEDO = color.rgb * (0.22 + rim * 1.1) * throb;
}
