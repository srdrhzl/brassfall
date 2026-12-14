shader_type spatial;
uniform sampler2D albedo_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lichen : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 p;
varying vec3 axis;
void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	axis = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec3 a = texture(albedo_map,UV).rgb;
	vec2 b = texture(surface_map,UV).rg;
	vec4 grass = texture(lichen,p.xz*.42 + p.y * .18);
	float grain = dot(a,vec3(.29,.58,.13));
	vec3 rock = mix(COLOR.rgb,vec3(grain),.50) * (.54 + .75*grain);
	float up = smoothstep(.27,.72, axis.y*.34 + grass.a*.71 + grain*.08);
	vec3 moss = mix(vec3(.17,.235,.106),vec3(.386,.46,.27),grass.g*1.47);
	ALBEDO = mix(rock,moss,up*.8)*(.61+.39*smoothstep(.0,.56,p.y));
	NORMAL_MAP = vec3(b,1.);
	ROUGHNESS = .92;
	SPECULAR = .16;
}