shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D spray : filter_linear, repeat_disable;
uniform vec4 dark : source_color = vec4(0.24,0.018,0.027,1.0);
uniform vec4 light_red : source_color = vec4(0.58,0.075,0.095,1.0);
void vertex() {
	VERTEX.xy -= vec2(0.36,-0.36);
}
void fragment() {
	float mask = texture(spray,UV).g;
	ALBEDO = mix(dark.rgb,light_red.rgb,mask);
	ALPHA = smoothstep(0.025,0.27,mask);
}
