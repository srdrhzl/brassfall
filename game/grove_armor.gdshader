shader_type spatial;
render_mode cull_disabled;
uniform sampler2D stone : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D moss : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool scanned = false;
varying vec3 p;
varying vec3 n;

void vertex() {
	p = VERTEX;
	n = NORMAL;
}

void fragment() {
	vec3 normal = normalize(n);
	vec3 a = pow(abs(normal),vec3(3.));
	a /= max(.001,a.x+a.y+a.z);
	vec4 m = vec4(.33,.29,.27,.44);
	vec4 detail = m;
	vec3 grit = vec3(.5,.5,.67);
	vec4 cover = vec4(.27,.39,.14,.29);
	if(scanned){
		// Cross-grain projection keeps corrosion continuous on the curved plates.
		vec2 uv = p.xy*vec2(.156,.197)+p.z*vec2(.095,-.128);
		vec2 jitter = texture(stone,uv*.69).ra-.4;
		m = a.x*texture(stone,p.yz*.23)+a.y*texture(stone,p.xz*.23)+a.z*texture(stone,p.xy*.23);
		vec2 w = .021*jitter;
		detail = a.x*texture(stone,p.yz*.72+w)+a.y*texture(stone,p.xz*.72+w)+a.z*texture(stone,p.xy*.72+w);
		grit = texture(grain,uv*3.1+w).rgb;
		cover = texture(moss,uv*2.67+w).rgba;
		m.r += jitter.r*.6;
		m.a += jitter.g*.27;
	}
	float rim = COLOR.b;
	float wear = clamp(.35+.69*(m.a-.44)+.41*(m.r-.33)+.51*(detail.r-.335)+.65*(detail.a-.44),0.,1.);
	float patina = smoothstep(.45,.61, m.r*.35 + detail.a*.56 + .04*normal.y);
	float green = smoothstep(.51,.66,.16*normal.y+.27*cover.g+.46*m.a+.14*detail.a-.06*rim+.046*max(0.,2.4-p.y));
	float base = COLOR.r;
	vec3 metal = mix(vec3(.402,.456,.459),vec3(.49,.39,.29),COLOR.g);
	metal = mix(metal, vec3(.38,.244,.153), .86*patina);
	metal *= base*(.61+.95*wear+.34*rim);
	metal = mix(metal,cover.rgb*vec3(.76,.81,.61)*base,green);
	// Soften ambient light at the soil line, under the helm and within the elbow.
	float shade = .43+.57*smoothstep(-.15,2.6,p.y);
	shade *= 1.-.61*(1.-smoothstep(1.68,3.37,length(p-vec3(.41,7.94,2.01))))*(1.-smoothstep(5.72,6.63,p.y));
	shade *= 1.-.46*(1.-smoothstep(.18,1.25,length(p-vec3(4.27,2.10,1.61))));
	// Leaf shadows break the highlights on the slumped upper armour.
	float bough = smoothstep(.34,.64,.56*detail.r + .44*m.a + .12*sin(p.x*1.35+p.y));
	shade *= 1.0 - (.23 + .37*bough)*smoothstep(2.0,8.0,p.y);
	ALBEDO = metal*shade;
	ROUGHNESS = clamp(.41+.27*patina+.25*green-.10*rim+.45*(grit.b-.68)+.12*(1.-base),.31,.93);
	METALLIC = .40*(1.-.72*patina)*(1.-green);
	SPECULAR = .44*base;
	vec2 slopes = (grit.xy-.5)*(.85+.63*patina);
	vec3 b = normalize(NORMAL + normalize(dFdx(VERTEX))*slopes.x+normalize(dFdy(VERTEX))*slopes.y);
	NORMAL = b;
	float edge = pow(1.-clamp(dot(b,VIEW),0.,1.),3.);
	vec3 sky = vec3(.48,.58,.63)*smoothstep(.19,.76,reflect(-VIEW,b).y);
	EMISSION = (1.-green)*(1.-patina*.67)*base*shade*(sky*(.064+.10*wear)+vec3(.12,.16,.16)*edge);
}

