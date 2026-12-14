shader_type spatial;
uniform sampler2D albedo_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lichen : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D strata : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 p;
varying vec3 axis;
void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	axis = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec3 a = texture(albedo_map,UV).rgb;
	vec2 b = texture(surface_map,UV).rg;
	vec2 st = p.xz + p.y*vec2(.53,.79);
	vec4 grass = texture(lichen,st*.68);
	vec4 crack = texture(strata,st*.46);
	vec4 dust = texture(strata,st*2.89);
	vec2 slope = texture(relief,st*1.71).rg-.5;
	float grain = dot(a,vec3(.29,.58,.13));
	vec3 rock = mix(COLOR.rgb,vec3(grain),.31) * vec3(.88,.96,1.);
	float chips = clamp(.89+1.20*(crack.r-.42)+.98*(dust.a-.54)+.5*(grain-.46),.35,1.45);
	float up = smoothstep(.44,.71, axis.y*.25 + grass.a*.43 + crack.a*.55 - grain*.16);
	vec3 moss = mix(vec3(.081,.134,.066),vec3(.33,.44,.19),clamp(grass.g*2.8-.38,0.,1.));
	float contact = .44+.56*smoothstep(.0,.73,p.y);
	ALBEDO = mix(rock,moss,up*.84)*chips*contact;
	NORMAL_MAP = vec3(clamp(b+slope*.66,vec2(.05),vec2(.95)),1.);
	ROUGHNESS = .92;
	SPECULAR = .16;
}
