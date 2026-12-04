shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D tex : hint_default_white, filter_nearest;
uniform vec4 tint : source_color = vec4(1.0);
instance uniform float visibility_weight = 1.0;

void fragment() {
	float edge = 1.0 - smoothstep(0.16, 0.50, abs(UV.x - 0.5));
	float strength = mix(0.55, 0.95, 1.0 - UV.y);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * strength * edge * mix(0.9, 1.0, texture(tex, UV).r) * visibility_weight;
}
