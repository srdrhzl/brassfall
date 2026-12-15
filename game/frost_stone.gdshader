shader_type spatial;
render_mode cull_disabled;
uniform sampler2D rock : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D powder : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D powder_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D ice : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D ice_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D impressions : hint_default_black, repeat_disable, filter_linear;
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
	vec2 stone_uv = uv * vec2(.29,.30) + vec2(.49, .32)*seed;
	// Cross-cut the bedding with rotated mineral grain. Sample the same
	// projection on each carved face, independently of the camera.
	vec2 vein_uv = mat2(vec2(.52, .69), vec2(-.69, .52)) * uv + seed * vec2(.78, -.33);
	vec4 grain = texture(rock, vein_uv, -.48);
	stone_uv += .075 * (grain.ra - vec2(.33, .44));
	vec4 r = texture(rock, stone_uv, -.34);
	vec3 bumps = texture(rock_n,stone_uv, -.32).rgb;
	vec3 micro = texture(rock_n,vein_uv, -.48).rgb;
	vec4 scuff = texture(powder,uv*.235);
	vec4 drift = texture(ice,mat2(vec2(.114,.057),vec2(-.057,.114))*uv);
	float grit = texture(rock,uv*.104).a;
	float relief = .60 * r.a + .40 * grain.a;
	float mineral = clamp(.95 + (r.r-.33)*1.48 + (grain.r-.33)*2.1 + (relief-.44)*.87, .55, 1.40);
	float pits = smoothstep(.22, .38, relief + .15 * (grit-.43));
	vec3 basalt = mix(vec3(.342,.378,.408), vec3(.470,.457,.436), seed);
	basalt *= COLOR.r * mineral * mix(.67, 1., pits);
	float cover = COLOR.g + scuff.a*.63+drift.a*.37+grit*.18-.71 + .19*(grain.a-.44);
	float worn = smoothstep(.06, .57, n.y) * (1.-smoothstep(.64, .96, n.y));
	basalt *= 1. + worn * (.07 + .44 * grain.a);
	vec2 pave_slope = vec2(0.);
	if(COLOR.g > .97) {
		float road = smoothstep(.22,2.98,abs(p.z)+sin(p.x*.9)*.3);
		vec2 setts = p.xz*vec2(.91,1.46) + .189*vec2(r.a,grit);
		setts.x += floor(setts.y)*.5;
		vec2 edge = abs(fract(setts)-.5);
		vec2 cell = floor(setts);
		vec3 h = fract(cell.xyx * vec3(.1031,.11369,.13787));
		h += dot(h,h.yzx+19.19);
		float id = fract((h.x+h.y)*h.z);
		float span = max(max(edge.x,edge.y),.73*(edge.x+edge.y)+.044) + .069*(grain.a-.45);
		float worn_face = smoothstep(.12,.86,id);
		basalt *= mix(vec3(.66,.71,.79),vec3(1.09,1.06,1.02),worn_face);
		float seam = smoothstep(.393,.488,span);
		vec2 bevel = sign(fract(setts)-.5) * smoothstep(vec2(.345),vec2(.476),edge);
		pave_slope = bevel * (1.-seam*.68) * .38;
		float patch = texture(rock,p.xz*.051+vec2(.25,.41)).a;
		float fault = 1.-smoothstep(.006,.033,abs(.71*patch+.23*grit+.06*r.a-.478));
		float scar = fault*smoothstep(.42,.64,r.a+.24*scuff.a);
		basalt *= (1.-.61*seam)*(.99-.52*scar);
		cover = .35*scuff.a + .37*drift.a + .31*patch + .11*r.a + .118*road + .024 - scar*.13;
		// Wind deposits snow on one side of the joints; foot traffic
		// polishes the stones in the middle of the causeway.
		vec2 wind = vec2(p.x*.13+p.z*.08,p.z*.81+.18*patch);
		vec4 flurry = texture(powder,wind,-.25);
		float bank = smoothstep(.31,.65,patch*.43+drift.a*.39+flurry.a*.18);
		float packed = (1.-road)*smoothstep(.21,.64,scuff.a+.13*id);
		cover += .21*(flurry.a-.49)+.12*(id-.5)+.082*road-.069*packed;
		cover += seam*(.107*bank-.035);
		basalt *= 1.+.23*(grain.a-.47)+.14*packed;
		pave_slope += .18*(texture(ice_n,wind).rg-.5)*bank;
	}
	float snow = smoothstep(.455,.80,cover)*smoothstep(.09,.77,n.y);
	vec3 white = mix(vec3(.40,.441,.50),vec3(.613,.663,.738),clamp(scuff.a*.6+.42*drift.r,0.,1.));
	if(COLOR.g>.97) {
		white *= mix(vec3(.79,.86,.95),vec3(1.07),smoothstep(.25,.73,.64*scuff.a+.36*grain.a));
	}
	float dark = smoothstep(-9.4,0.,p.y);
	float joint = abs(fract((p.y+.011+.054*(grain.a-.44))/.591)-.5);
	float ao = 1. - .32*smoothstep(.36,.50,joint);
	if(n.z>.70 && p.y<0.) {
		ao *= .80+.38*grit+.21*(r.r-.5);
		float pilaster = min(min(abs(p.x-3.2), abs(p.x-13.3)),min(abs(p.x+9.),abs(p.x-32.1)));
		ao *= .39+.61*smoothstep(.55,1.86,pilaster+max(0.,p.z-3.18)*2.8);
		ao *= .87+.13*smoothstep(.0,.96,mod(-p.y+.022,2.355));
		ao *= .81+.19*smoothstep(.05,.65,abs(p.z-2.71));
		ao *= 1.-.36*smoothstep(3.1,3.26,p.z)*(1.-smoothstep(3.48,3.8,p.z))*(1.-smoothstep(3.35,3.95,abs(p.x-8.22)));
	} else {ao = 1.;}
	// Soot and the contact shadow behind the buried guardian. Apply across
	// all adjoining bevels to avoid revealing bright outlines in the shadow.
	vec2 at = (p.xy - vec2(23.1,-4.1))*vec2(.17,.18);
	ao *= 1.0-.63*exp(-dot(at,at))*smoothstep(-.14,.12,-p.y);
	float edge = smoothstep(1.56,2.63,abs(p.z))*(1.-smoothstep(2.72,3.0,abs(p.z)));
	if (COLOR.g>.97) white *= 1.0-.43*edge;
	if(p.z>13.) {
		white *= vec3(.32,.40,.51);
		basalt *= .83;
	}
	ALBEDO = mix(basalt*(.73+.27*dark)*ao,white,snow);
	// Skylight grazes the worn lip; the mortar between the blocks stays dark.
	vec2 cross_slope = mat2(vec2(.60, -.80), vec2(.80, .60)) * (micro.xy-.5);
	vec2 slope = (bumps.xy-.5)*1.57 + cross_slope*1.05 + pave_slope;
	vec2 frost = (texture(powder_n,uv*.34).xy-.5)+.36*(texture(ice_n,uv*.118).xy-.5);
	slope = mix(slope, frost + .41*pave_slope, snow);
	vec3 perturb = a.y > max(a.x,a.z) ? vec3(slope.x,0.,slope.y) :
			(a.x > a.z ? vec3(0.,slope.y,slope.x) : vec3(slope,0.));
	vec3 base = normalize(NORMAL * (FRONT_FACING ? 1. : -1.));
	vec3 view_detail = mat3(VIEW_MATRIX) * perturb;
	NORMAL = normalize(base + view_detail - base*dot(base,view_detail));
	vec3 rough_face = normalize(n+perturb);
	float sky = clamp(dot(rough_face,vec3(-.59,.64,.66)),0.,1.);
	EMISSION = basalt * (.38*sky + .12*sky*sky + .047*worn) * ao * (1.-snow);
	ROUGHNESS = mix(clamp(.74+.57*(micro.b-.68)-.13*worn,.44,.96),.67,snow);
	SPECULAR = mix(.25,.16,snow);
	// Thin rime on exposed lips. Streaks follow gravity on the wall face,
	// while the causeway keeps its own footprint and paving masks.
	float lip = (1.-step(.97,COLOR.g)) * smoothstep(.56,.81,COLOR.g) * smoothstep(.02,.50,n.y);
	float glaze = smoothstep(.41,.61,drift.a*.35 + scuff.a*.42 + grain.a*.23);
	float crust = lip * smoothstep(.28,.74,cover+.21*glaze) * (1.-snow);
	float wet = smoothstep(.33,.61,grit*.51+drift.a*.49) * (1.-snow);
	vec3 shelf = vec3(.44,.56,.67) * (.53+.58*grain.a);
	ALBEDO = mix(ALBEDO, shelf, crust*.67);
	// Side light catches the crystalline grain without filling dark mortar.
	float bevel = smoothstep(.28,.65,relief+.24*(micro.r-.5));
	EMISSION += vec3(.13,.177,.23) * ao * bevel * (.20+.80*sky) * (.42+.58*dark) * (1.-snow) * (1.-step(.97,COLOR.g));
	ROUGHNESS = max(.36, ROUGHNESS-.20*wet);
	SPECULAR += .10 * wet;
	if (abs(p.y)<.035 && n.y>.75 && abs(p.z)<2.83 && abs(p.x)<47.9) {
		// Damp, compressed snow reveals the underlying stone. The raised
		// lip and hollow read correctly from either end of the causeway.
		vec2 stride_uv = p.xz/vec2(96.,6.) + .5;
		float sole = texture(impressions,stride_uv).r;
		float imprint = sole * (.65+.35*snow);
		float rim = 4.*sole*(1.-sole);
		ALBEDO = mix(ALBEDO,basalt*vec3(.44,.57,.71),imprint*.91);
		ALBEDO += vec3(.106,.127,.156)*rim*(.6+.4*snow);
		EMISSION *= 1.-.63*imprint;
		// A low glaze runs through the joints and wind-polished patches.
		float ice_skin = smoothstep(.37,.65,.51*drift.a+.49*grain.a) * (1.-.78*snow);
		float gloss = max(imprint,ice_skin*.67);
		ROUGHNESS = mix(ROUGHNESS,.26,gloss);
		SPECULAR = mix(SPECULAR,.52,gloss);
		vec3 slope_view = vec3(dFdx(sole),-dFdy(sole),0.);
		NORMAL = normalize(NORMAL+slope_view*.38);
	}
	// Scattered facets catching the low winter sun.
	float flake=smoothstep(.78,.92,micro.x*.74+bumps.y*.26);
	float glimmer=flake*pow(max(0.,dot(normalize(NORMAL),normalize(vec3(.32,.12,1.)))),8.);
	EMISSION+=vec3(.87,.88,1.)*.6*glimmer*snow;
	if (COLOR.a < .75) {
		// Translucent impression in the opaque pass, with a pale grazing rim.
		float fresnel = pow(1.-clamp(dot(base,VIEW),0.,1.), 2.);
		float band = texture(ice,vec2(p.x*2.8+p.z*.8,p.y*.24)).a;
		vec3 crystal = mix(vec3(.24,.32,.39),vec3(.71,.82,.87),band*.76+fresnel*.24);
		ALBEDO = crystal * (.68+.48*sky);
		NORMAL = normalize(mix(base,NORMAL,.21));
		EMISSION = crystal * (.42 + .77*fresnel + .22*sky);
		SPECULAR = .58;
		ROUGHNESS = .24;
	}
}
