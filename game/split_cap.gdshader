shader_type spatial;
render_mode cull_disabled;
// UV stores the posed cut point and ring. Only the inset is in VERTEX.y.
uniform sampler2D points : filter_nearest;
uniform bool upper;
varying vec3 tint;

void vertex() {
	ivec2 dims = max(textureSize(points,0),ivec2(1));
	int index = clamp(int(UV.x + 0.5),0,dims.x*dims.y-1);
	float level = VERTEX.y;
	float ring = UV.y;
	vec3 p = texelFetch(points, ivec2(index % dims.x, index / dims.x), 0).xyz;
	if (any(isnan(p)) || any(isinf(p)) || dot(p,p)>9.0) p=vec3(0.0);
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
