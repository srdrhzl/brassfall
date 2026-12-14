shader_type spatial;
uniform sampler2D blades : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D blades_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D soil : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D soil_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D litter : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 ground;
void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX,1.)).xz;
}
float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031,.11369,.13787));
	q += dot(q,q.yzx+19.19);
	return fract((q.x+q.y)*q.z);
}
float field(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
		mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x), f.y);
}
void fragment() {
	vec2 p = ground;
	float wide = field(p * .18);
	float small = field(p * 1.14);
	float fine = field(p * 4.35);
	float fleck = small*.5 + fine*.24 + wide*.26;
	vec2 u = p*.41 + vec2(wide*.25, small*.05);
	vec2 v = p * mat2(vec2(.19,-.29),vec2(.29,.19));
	vec4 grass = texture(blades,u);
	vec4 earth = texture(soil,v);
	vec3 fall = texture(litter, u*.71+vec2(.40,.0)).rgb;
	float grit = dot(grass.rgb,vec3(.25,.62,.13));
	float depth = .45 * grass.a + .55 * grit;
	float x = p.y + 5.5;
	float track = abs(p.x-(11.-.78*x+.48*sin(x*.62)));
	float branch = abs(p.y-(6.0+2.0*sin(p.x*.31)+.82*sin(p.x*.59)));
	float path = min(track,branch*1.13+.84);
	float seam = path + (.52-fleck)*1.7 + (depth-.4)*1.45;
	float walk = (1.-smoothstep(.36,1.30,seam))*(1.-smoothstep(14.0,19.0,p.y));
	float bank = max(smoothstep(1.,14.,-p.y),smoothstep(14.,24.,p.y));
	float noise = field(p*.42+wide);
	float sun = smoothstep(.23,.74, noise*.4+wide*.35+small*.25);
	vec3 moss = mix(vec3(.19,.315,.155),vec3(.47,.61,.32),sun);
	moss *= clamp(grit*3.4,.53,1.32);
	moss = mix(moss,fall*.78,smoothstep(.51,.77,fleck+bank*.2)*.76);
	vec3 dust = mix(earth.rgb, vec3(.70,.635,.54)*earth.g*2.05,.65);
	dust *= .56 + small*.31 + fine*.29 + earth.a*.45;
	vec3 ground_color = mix(moss,dust*.82,walk);
	// Beneath overhangs the ground receives less sky light.
	float pool = 1.-smoothstep(.3,1.,length((p-vec2(0.,-12.))/vec2(8.6,7.2)));
	float tunnel = 1.-smoothstep(1.,4.,length(p-vec2(11.,-6.5)));
	float tree = field(p*.22 + vec2(11.,7.))*.68+field(p*.7)*.32;
	float canopy = mix(.48,1.07,smoothstep(.23,.73,tree));
	float west = 1.-smoothstep(.12,1.0,length((p-vec2(-13.3,-7.6))/vec2(5.0,4.35)));
	float shade = (1.-bank*.55+west*.60) * (1.-pool*.64) * (1.-tunnel*.72);
	shade *= 1.-.66*smoothstep(16.,24.,-p.x)*(1.-smoothstep(0.,7.,p.y));
	ALBEDO = max(ground_color*shade*canopy, vec3(.015));
	vec2 n = mix(texture(blades_n,u).rg, texture(soil_n,v).rg,walk);
	NORMAL_MAP = vec3(n,1.);
	NORMAL_MAP_DEPTH = .77;
	ROUGHNESS = .94;
	SPECULAR = .16;
}
