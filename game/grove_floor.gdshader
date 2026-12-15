shader_type spatial;
uniform sampler2D blades : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D blades_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D soil : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D soil_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D litter : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D slab : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D slab_n : repeat_enable, filter_linear_mipmap_anisotropic;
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
	vec3 moss = mix(vec3(.133,.226,.115),vec3(.389,.478,.211),sun);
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
	// Weathered flagstones aligned with the abbey trail. Buried sections
	// expose the same soil and grass as the surrounding meadow.
	vec2 axis = mat2(vec2(.789,-.615),vec2(.615,.789)) * (p-vec2(11.,-5.5));
	vec2 blocks = axis * vec2(1.48,1.95) + .125*(earth.ag-.45) + .09*(fine-.5);
	blocks.x += .48*floor(blocks.y);
	float id = hash(floor(blocks));
	vec2 local = fract(blocks)-.5;
	vec2 rim = abs(local);
	float d = max(max(rim.x,rim.y),.72*(rim.x+rim.y)+.044);
	float slabMask = 1.-smoothstep(.422,.489,d+.055*(earth.a-.4));
	vec2 st = p*.68 + vec2(.36,.71)*id;
	vec4 chip = texture(slab,st,-.36);
	vec3 rockN = texture(slab_n,st,-.36).rgb;
	float exposed = smoothstep(.48,.68,.31*small+.23*wide+.39*id+.24*chip.a+.12*fine);
	float paving = exposed * (1.-smoothstep(.35,1.17,track+.28*(fine-.5))) * walk;
	float stone = paving*slabMask;
	float bevel = smoothstep(.31,.455,d);
	float mineral = clamp(.95+1.63*(chip.g-.34)+.77*(chip.a-.45),.42,1.47);
	vec3 face = mix(vec3(.205,.194,.157),vec3(.39,.37,.30),id)*mineral;
	face *= 1.-.22*bevel;
	float grassEdge = smoothstep(.31,.74,grass.a+.23*fine);
	face = mix(face,moss*.78,grassEdge*bevel*.56);
	float grit2 = texture(soil,v*2.18,-.28).g;
	ground_color *= clamp(.97+.84*(grit2-.42)+.57*(earth.a-.45),.62,1.26);
	ground_color *= 1.-.41*paving*(1.-slabMask);
	float undergrowth = smoothstep(.30,.78,small*.45+fine*.22+wide*.33);
	ground_color *= mix(.73+.24*undergrowth,1.,walk);
	ground_color = mix(ground_color,face,stone);
	// Rain remains in the low joints after the raised paving dries.
	// Share the broad passing light with the reed canopies.
	float soak = smoothstep(.43,.68,.49*wide+.31*small+.20*fine+.27*(.5-earth.a));
	float damp = clamp(soak*(.33+.67*walk)*(1.-stone*.53)+paving*(1.-slabMask)*.46,0.,1.);
	float phase = dot(p,vec2(.91,.57))-TIME*1.76;
	float moving = .55+.45*sin(phase*.57+.67*sin(p.y*.58-TIME*.84));
	ground_color *= mix(vec3(.90,.94,.99),vec3(1.08,1.045,.96),moving);
	ground_color *= mix(vec3(1.),vec3(.59,.65,.69),damp);
	ALBEDO = max(ground_color*shade*canopy, vec3(.015));
	vec2 detail = texture(soil_n,v*2.18,-.28).rg-.5;
	vec2 dirtN = texture(soil_n,v).rg-.5;
	vec2 slope = mat2(vec2(.548,-.837),vec2(.837,.548))*(dirtN+.52*detail);
	vec2 normal = mix((texture(blades_n,u).rg-.5)*1.08,slope,walk);
	vec2 lip = mat2(vec2(.789,.615),vec2(-.615,.789))*(sign(local)*smoothstep(vec2(.31),vec2(.46),rim));
	normal = mix(normal,(rockN.rg-.5)*1.28+lip*.22,stone);
	NORMAL_MAP = vec3(.5+normal*vec2(1.,-1.),1.);
	NORMAL_MAP_DEPTH = .94;
	ROUGHNESS = mix(mix(.92-.15*walk,clamp(rockN.b,.47,.88),stone),.32,damp);
	SPECULAR = .15+.14*stone+.29*damp;
}
