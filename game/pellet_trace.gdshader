shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float visibility_weight = 1.0;

void fragment() {
	// The quad's top edge follows the pellet and its bottom edge trails behind.
	float along = 1.0 - UV.y;
	float cross_distance = abs(2.0 * UV.x - 1.0);
	float coverage = 1.0 - smoothstep(0.28, 1.0, cross_distance);
	float tail = smoothstep(0.0, 0.34, along);
	float nose = smoothstep(0.0, 0.009, UV.y);
	ALBEDO = vec3(0.72, 0.48, 0.085);
	ALPHA = coverage * tail * nose * (0.37 + 0.31 * along) * visibility_weight;
}
