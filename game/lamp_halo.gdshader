shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

// Screen-facing light scattered by rain. Only the four live lights own a quad.
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 v = UV - vec2(0.5, 0.319);
	float r = length(v * vec2(1.0, 1.25));
	float aura = exp(-r * 18.0) + 1.3 * exp(-r * 58.0);
	float down = smoothstep(-0.024, 0.06, v.y) * (1.0 - smoothstep(0.12, 0.63, v.y));
	float cone = 1.0 - smoothstep(0.0, 0.065 + max(0.0, v.y) * 0.65, abs(v.x));
	float streak = exp(-abs(v.y) * 350.0 - abs(v.x) * 8.0);
	// Write radiance directly. MSAA additive blending may use ONE instead
	// of SRC_ALPHA, which would otherwise expose the whole billboard.
	float intensity = clamp(0.65 * aura + 0.14 * down * cone + 0.36 * streak, 0.0, 1.0);
	ALBEDO = vec3(1.0, 0.63, 0.26) * intensity;
	ALPHA = 1.0;
}
