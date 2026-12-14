shader_type spatial;
render_mode cull_disabled;
uniform sampler2D rock : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D powder : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D powder_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D ice : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D ice_n : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 p;
varying vec3 n;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	n = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 a = abs(n);
	vec2 uv = a.y > max(a.x,a.z) ? p.xz : (a.x > a.z ? p.zy : p.xy);
	float seed = COLOR.b;
	vec2 stone_uv = uv * vec2(.21,.27) + vec2(.49, .32)*seed;
	vec4 r = texture(rock,stone_uv);
	vec3 bumps = texture(rock_n,stone_uv).rgb;
	vec4 scuff = texture(powder,uv*.22);
	vec4 drift = texture(ice,uv*.118);
	float grit = texture(rock,uv*.083).a;
	float mottling = clamp((r.r*.78+r.a*.72 + grit*.69 - .831),-.32,.53);
	vec3 basalt = vec3(.47,.49,.51)*COLOR.r*(.72 + 1.45*mottling);
	float cover = COLOR.g + scuff.a*.63+drift.a*.37+grit*.18-.71;
	if(COLOR.g > .97) {
		float road = smoothstep(.22,2.98,abs(p.z)+sin(p.x*.9)*.3);
		vec2 setts = p.xz*vec2(.85,1.31);
		setts.x += floor(setts.y)*.5;
		vec2 edge = abs(fract(setts)-.5);
		float seam = smoothstep(.438,.5,max(edge.x,edge.y));
		basalt *= 1.02-seam*.49;
		cover = .78*scuff.a + .35*drift.a + .32*r.a + .20*road - .292 + seam*.035;
	}
	float snow = smoothstep(.455,.80,cover)*smoothstep(.09,.77,n.y);
	vec3 white = mix(vec3(.42,.48,.61),vec3(.61,.671,.765),clamp(scuff.a*.6+.42*drift.r,0.,1.));
	float dark = smoothstep(-9.4,0.,p.y);
	float ao = .71+.29*(1.-smoothstep(.30,.50,abs(fract((p.y+.011)/.591)-.5)));
	if(n.z>.70 && p.y<0.) {
		ao *= .84+.42*grit;
		float pilaster = min(min(abs(p.x-3.2), abs(p.x-13.3)),min(abs(p.x+9.),abs(p.x-32.1)));
		ao *= .39+.61*smoothstep(.55,1.86,pilaster+max(0.,p.z-3.18)*2.8);
		ao *= .77+.23*smoothstep(.0,.96,mod(-p.y+.022,2.355));
		ao *= .81+.19*smoothstep(.05,.65,abs(p.z-2.71));
		ao *= 1.-.50*smoothstep(3.1,3.26,p.z)*(1.-smoothstep(3.48,3.8,p.z))*(1.-smoothstep(3.35,3.95,abs(p.x-8.22)));
	} else {ao = 1.;}
	float edge = smoothstep(1.56,2.63,abs(p.z))*(1.-smoothstep(2.72,3.0,abs(p.z)));
	if (COLOR.g>.97) white *= 1.0-.32*edge;
	if(p.z>13.) {
		white *= vec3(.49,.57,.71);
		basalt *= .83;
	}
	ALBEDO = mix(basalt*(.73+.27*dark)*ao,white,snow);
	EMISSION = basalt * .33 * ao * clamp(n.z*.84-n.x*.66,0.,1.) * (1.-snow);
	ROUGHNESS = mix(.84,.63,snow);
	SPECULAR = .18;
	vec2 slope = mix(bumps.xy-.5,(texture(powder_n,uv*.34).xy-.5)+.36*(texture(ice_n,uv*.118).xy-.5),snow);
	vec3 tangent = normalize(dFdx(VERTEX));
	vec3 binormal = normalize(dFdy(VERTEX));
	NORMAL = normalize(NORMAL*(FRONT_FACING ? 1. : -1.) + (tangent*slope.x+binormal*slope.y)*1.07);
}
