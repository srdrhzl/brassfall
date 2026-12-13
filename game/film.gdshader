shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform vec3 low;
uniform vec3 high;
uniform vec3 air;
uniform float contrast;
uniform float saturation;
uniform float closeup = 0.0;
uniform bool clarity = false;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 src = texture(scene, uv).rgb;
	vec3 c = src;
	if (clarity) {
		vec2 offset = SCREEN_PIXEL_SIZE * 1.35;
		vec3 near_color = texture(scene, uv + offset).rgb + texture(scene, uv - offset).rgb;
		offset.x = -offset.x;
		near_color += texture(scene, uv + offset).rgb + texture(scene, uv - offset).rgb;
		// A bounded high pass for seams, faces and fabrics. Protect fine rain and highlights.
		c += clamp(src - near_color * 0.25, vec3(-0.072), vec3(0.072)) * 0.32;
	}
	float y = dot(src, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(y), c, saturation);
	c += (y - 0.34) * contrast * (1.0 - abs(y - 0.5) * 1.72);
	c += (low * (1.0 - y) + high * y * 3.4) * (1.0 - y);
	// Directional scattering opposite the shadow line. Keep the centre neutral.
	vec2 rel = (uv - vec2(0.5)) * vec2(1.14, 1.0);
	float edge = smoothstep(0.06, 0.63, dot(rel, rel));
	c *= 1.0 - edge * (0.28 + 0.30 * closeup);
	float haze = max(0.0, 1.0 - uv.y * 0.8 - uv.x * 0.57);
	c += air * haze * haze * haze * (1.0 - y);
	float matte = smoothstep(0.0, 0.002, min(uv.y, 1.0 - uv.y) - closeup * 0.084);
	COLOR = vec4(max(c, vec3(0.0)) * matte, 1.0);
}
