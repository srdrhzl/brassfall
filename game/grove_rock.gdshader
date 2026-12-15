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
	// Blend all three projections to avoid stretched strata on vertical outcrops.
	vec3 w = pow(abs(normalize(axis)),vec3(4.));
	w /= max(.001,w.x+w.y+w.z);
	vec3 q = p*.43;
	vec4 crack = texture(strata,q.zy,-.35)*w.x + texture(strata,q.xz,-.35)*w.y + texture(strata,q.xy,-.35)*w.z;
	vec2 cross_cut = mat2(vec2(.85,.67),vec2(-.67,.85))*p.xz + p.y*vec2(-.72,.24);
	vec4 dust = texture(strata,cross_cut,-.46);
	vec4 grass = texture(lichen,p.xz*.56+p.y*.28);
	vec3 detail = texture(relief,cross_cut,-.46).rgb;
	float grain = dot(a,vec3(.29,.58,.13));
	vec3 rock = mix(COLOR.rgb,vec3(grain),.42) * vec3(.82,.88,.89);
	float chips = clamp(.98+1.66*(crack.r-.33)+.81*(dust.a-.44)+.57*(grain-.46),.48,1.54);
	float up = smoothstep(.49,.74,axis.y*.26+grass.a*.54+crack.a*.54-grain*.16);
	vec3 moss = mix(vec3(.081,.134,.066),vec3(.33,.44,.19),clamp(grass.g*2.8-.38,0.,1.));
	float contact = .49+.51*smoothstep(.0,.73,p.y);
	// Mineral seams and worn ridges share a height field with the lichen.
	float bed = dot(vec3(crack.a,dust.a,grain),vec3(.51,.31,.18));
	float ridge = smoothstep(.46,.59,bed)*smoothstep(.26,.8,axis.y-.56*axis.x);
	float seam = smoothstep(.27,.43,bed);
	rock *= mix(.58,1.,seam);
	rock += vec3(.18,.168,.125) * ridge;
	float growth = clamp(up*.83+.29*(1.-seam)*grass.a,0.,1.);
	// Runoff follows vertical mineral joints. Exposed ridges stay dry
	// and catch a warmer edge from the sky.
	float runoff = texture(strata,vec2(p.x*.97+p.z*1.26,p.y*.137+crack.a*.13)).a;
	float wet = smoothstep(.38,.62,runoff*.52+(.89-bed)*.48)*(.3+.7*(1.-ridge))*(1.-growth);
	rock *= mix(vec3(1.),vec3(.55,.63,.70),wet);
	rock += vec3(.12,.10,.07)*ridge*smoothstep(.36,.64,dust.a);
	ALBEDO = mix(rock,moss,growth)*chips*contact;
	NORMAL_MAP = vec3(clamp(b+(detail.rg-.5)*.69,vec2(.05),vec2(.95)),1.);
	ROUGHNESS = mix(mix(clamp(.73+.48*(detail.b-.68),.52,.92),.92,up),.29,wet);
	SPECULAR = .22 + .16*ridge*(1.-growth)+wet*.28;
}
