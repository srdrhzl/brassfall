shader_type canvas_item;
// Bullet time: the world drains to a cold green, the edges smear and darken like a lens at speed.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform float amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 from_center = uv - 0.5;
	vec3 color = texture(screen_texture, uv).rgb;
	vec3 smear = texture(screen_texture, uv - from_center * 0.004 * amount).rgb;
	smear += texture(screen_texture, uv - from_center * 0.009 * amount).rgb;
	smear += texture(screen_texture, uv - from_center * 0.015 * amount).rgb;
	smear /= 3.0;
	float edge = smoothstep(0.3, 0.85, length(from_center * vec2(1.5, 1.0)));
	color = mix(color, smear, edge * amount);
	float light = dot(color, vec3(0.299, 0.587, 0.114));
	vec3 green = vec3(light * 0.74, light * 1.08, light * 0.82) + vec3(0.0, 0.012, 0.004);
	color = mix(color, green, 0.55 * amount);
	color = mix(color, smoothstep(0.02, 0.95, color), 0.35 * amount);
	color *= 1.0 - 0.38 * amount * edge;
	COLOR = vec4(color, 1.0);
}
