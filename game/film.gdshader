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
uniform bool soft_light = false;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 src = texture(scene, uv).rgb;
	vec3 c = src;
	if (soft_light) {
		// A small, normalized diffusion lobe around sunlit leaves and metal edges.
		// Keep this below the HUD. The other scenes use the existing grade.
		vec2 d = SCREEN_PIXEL_SIZE * 0.85;
		vec3 halo = texture(scene, uv+d).rgb + texture(scene, uv-d).rgb;
		d.y = -d.y;
		halo += texture(scene, uv+d).rgb + texture(scene, uv-d).rgb;
		c = mix(src, halo * 0.25, 0.055);
		d = vec2(d.x * 3.8, 0.);
		vec3 outer = texture(scene, uv+d).rgb + texture(scene, uv-d).rgb;
		outer += texture(scene, uv+d.yx).rgb + texture(scene, uv-d.yx).rgb;
		c += max(0.125 * (outer + halo) - vec3(0.39), vec3(0.0)) * 0.16;
	}
	if (clarity) {
		vec2 offset = SCREEN_PIXEL_SIZE * 1.35;
		vec3 near_color = texture(scene, uv + offset).rgb + texture(scene, uv - offset).rgb;
		offset.x = -offset.x;
		near_color += texture(scene, uv + offset).rgb + texture(scene, uv - offset).rgb;
		// A bounded high pass for seams, faces and fabrics. Protect fine rain and highlights.
		vec3 detail = src - near_color * 0.25;
		float edge_strength = max(max(abs(detail.r), abs(detail.g)), abs(detail.b));
		float amount = mix(0.56, 0.12, smoothstep(0.045, 0.21, edge_strength));
		c += clamp(detail, vec3(-0.09), vec3(0.09)) * amount;
	}
	float y = dot(src, vec3(0.2126, 0.7152, 0.0722));
	// Keep a gentle toe in cool shade, and a warm shoulder on sunlit materials.
	// Grade by luminance so the existing map palettes and emissive effects survive.
	float shade = 1.0 - smoothstep(0.055, 0.40, y);
	float sun = smoothstep(0.45, 0.93, y);
	c *= mix(vec3(1.0), vec3(0.92, 0.992, 1.035), shade);
	c += vec3(0.013, 0.010, 0.003) * sun - max(c - 0.81, vec3(0.0)) * 0.21;
	c = mix(vec3(y), c, saturation);
	c += (y - 0.34) * contrast * (1.0 - abs(y - 0.5) * 1.72);
	c += (low * (1.0 - y) + high * y * 3.4) * (1.0 - y);
	// Directional scattering opposite the shadow line. Keep the centre neutral.
	vec2 rel = (uv - vec2(0.5)) * vec2(1.14, 1.0);
	float edge = smoothstep(0.06, 0.63, dot(rel, rel));
	// Frame the lit centre without obscuring enemies entering from the sides.
	c *= 1.0 - edge * (0.30 + 0.28 * closeup) * (1.0 - sun * 0.36);
	float haze = max(0.0, 1.0 - uv.y * 0.8 - uv.x * 0.57);
	c += air * haze * haze * haze * (1.0 - y);
	float matte = smoothstep(0.0, 0.002, min(uv.y, 1.0 - uv.y) - closeup * 0.084);
	COLOR = vec4(max(c, vec3(0.0)) * matte, 1.0);
}
