shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D atlas : source_color, filter_linear, repeat_disable;

void fragment() {
	vec2 grid = vec2(6.0, 7.0);
	vec2 local = fract(UV * grid);
	vec2 edge = min(local, 1.0 - local);
	// Feather inside each photographed frame, before its cropped pixels end.
	float vertical_width = 0.20 + 0.045 * sin(local.x * 13.0);
	float feather = smoothstep(0.0, vertical_width, edge.y) * smoothstep(0.0, 0.065, edge.x);
	vec4 texel = texture(atlas, UV);
	ALBEDO = texel.rgb;
	ALPHA = texel.a * feather * COLOR.a;
}
