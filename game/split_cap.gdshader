shader_type spatial;
render_mode cull_disabled;
// Torn waist surface of a split body. VERTEX.x names the posed cut point, VERTEX.y is the
// inset level towards the middle and VERTEX.z the ring, which darkens the outer flesh.
uniform sampler2D points : filter_nearest;
uniform bool upper;
varying vec3 tint;

void vertex() {
	int index = int(VERTEX.x + 0.5);
	float level = VERTEX.y;
	float ring = VERTEX.z;
	vec3 p = texelFetch(points, ivec2(index % 256, index / 256), 0).xyz;
	float sign_y = upper ? 1.0 : -1.0;
	float fold = sin(p.x * 54.0 + p.z * 33.0) * 0.023;
	vec3 v = vec3(p.x * (1.0 - level), p.y + (0.048 + fold) * sign_y * level, p.z * (1.0 - level));
	float variation = 0.5 + 0.5 * sin(45.0 * v.x + 29.0 * v.z + 34.0 * v.y);
	tint = mix(vec3(0.085, 0.021, 0.023), vec3(0.29, 0.072, 0.054), variation * (1.0 - 0.23 * ring));
	NORMAL = normalize(vec3(v.x * 1.5, -sign_y, v.z * 1.5));
	VERTEX = v;
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 0.65;
}
