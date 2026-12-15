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
	float wear = clamp(.33+1.07*(m.a-.44)+.61*(m.r-.33)+.79*(detail.r-.335)+.83*(detail.a-.44),0.,1.);
	float patina = smoothstep(.47,.58, m.r*.35 + detail.a*.56 + .04*normal.y);
	float knee = (1.-smoothstep(-5.6,-3.9,p.x))*smoothstep(2.,4.7,p.z);
	float growth = .17*normal.y+.29*cover.g+.50*m.a+.19*detail.a-.06*rim;
	growth += .051*max(0.,3.1-p.y) + .22*COLOR.a;
	float green = smoothstep(.64,.758,growth + .12*(detail.a-.44));
	float base = COLOR.r;
	vec3 metal = mix(vec3(.343,.399,.431),vec3(.48,.39,.31),COLOR.g);
	metal = mix(metal, vec3(.42,.28,.19), .92*patina);
	metal *= base*(.49+1.17*wear+.48*rim);
	vec3 lichen = mix(vec3(.096,.15,.06),vec3(.52,.63,.27),clamp(cover.g*2.7-.38,0.,1.));
	metal = mix(metal,lichen * (.40+1.23*wear)*base,green);
	// Soften ambient light at the soil line, under the helm and within the elbow.
	float shade = .71+.29*smoothstep(-.15,2.6,p.y);
	float head = length(p-vec3(.41,7.94,2.01));
	shade *= 1.-.78*(1.-smoothstep(1.68,3.97,head))*(1.-smoothstep(5.72,6.63,p.y));
	shade *= 1.-.46*(1.-smoothstep(.18,1.25,length(p-vec3(4.27,2.10,1.61))));
	// Tree canopy shadows the left shoulder and breastplate. A separate shaft
	// of warm light reaches the hand and the forward rim of the helmet.
	float back = (1.-smoothstep(1.1,4.2,p.z))*(1.-smoothstep(2.2,4.4,p.x));
	shade *= 1.-.72*back*smoothstep(2.17,2.84,head);
	float palm = 1.-smoothstep(1.3,2.75,length(p-vec3(-2.88,5.41,4.62)));
	float seam = 1.-smoothstep(.10,.94,abs(p.y-4.19));
	shade *= 1.-.64*seam*palm;
	// Shade under the layered cuff and the second hand resting in its shadow.
	float forearm = (1.-smoothstep(2.45,4.21,p.y))*smoothstep(-2.48,.28,p.x);
	shade *= 1.-.46*forearm;
	float slab = 1.-smoothstep(.13,.16,COLOR.a);
	shade *= 1.-slab*(.12+.61*smoothstep(3.15,4.55,p.y));
	shade *= 1.-.15*knee;
	// Leaf shadows break the highlights on the slumped upper armour.
	float bough = smoothstep(.34,.64,.56*detail.r + .44*m.a + .12*sin(p.x*1.35+p.y));
	shade *= 1.0 - (.09 + .44*bough)*smoothstep(2.0,8.0,p.y);
	float sun = smoothstep(.03,.90,dot(normal,normalize(vec3(-.45,.79,.38))));
	float shine = smoothstep(.33,.72,wear+rim*.21)*sun;
	float exposed = (.63+.37*normal.y)*(1.-.59*back*smoothstep(2.17,2.84,head));
	float glint = shine * exposed * (1.-green) * (1.-patina*.63);
	// Broken, stippled patches of lichen collect on the upward-facing plates.
	float bloom = smoothstep(.44,.58,.53*m.a+.47*cover.a+.08*normal.y);
	float flecks = smoothstep(.39,.55,detail.r*.68+detail.a*.32);
	metal = mix(metal, vec3(.42,.48,.24)*base, bloom*flecks*.73);
	ALBEDO = metal*shade;
	ROUGHNESS = clamp(.46+.27*patina+.31*green-.11*rim+.45*(grit.b-.68)+.12*(1.-base),.33,.94);
	METALLIC = .58*(1.-.72*patina)*(1.-green);
	SPECULAR = .44*base;
	vec2 slopes = (grit.xy-.5)*(1.42+.63*patina);
	vec3 b = normalize(NORMAL + normalize(dFdx(VERTEX))*slopes.x+normalize(dFdy(VERTEX))*slopes.y);
	NORMAL = b;
	float edge = pow(1.-clamp(dot(b,VIEW),0.,1.),3.);
	vec3 sky = vec3(.48,.58,.63)*smoothstep(.19,.76,reflect(-VIEW,b).y);
	EMISSION = (1.-green)*(1.-patina*.67)*base*shade*(sky*(.046+.14*wear)+vec3(.12,.16,.16)*edge);
	// A narrow sky reflection catches raised knuckles and the bevels of the helm.
	vec3 sky_dir = normalize(vec3(-.31,.76,.63));
	float catchlight = max(0.,dot(normalize(normal+vec3(slopes.x,.0,slopes.y)),sky_dir));
	float streak = pow(catchlight,15.)*(.29+.81*wear+.39*rim);
	EMISSION += vec3(.89,.85,.76)*base*shade*(.56*glint+streak*exposed*(1.-green))*(1.-.52*slab);
}

