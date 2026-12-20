shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords, fog_disabled;
uniform sampler2D flame : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D smoke : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D eddies : filter_linear_mipmap, repeat_enable;
varying flat vec4 burn;
varying flat vec2 ember;

void vertex() {
	float id=UV2.x;
	float t=INSTANCE_CUSTOM.x;
	float rest=INSTANCE_CUSTOM.y;
	float scale=INSTANCE_CUSTOM.z;
	float phase=INSTANCE_CUSTOM.w*6.283;
	float seed=fract(sin(phase*17.+id*13.347)*923.31);
	float elapsed=rest*(.95+.11*seed);
	float volume=smoothstep(.0,.145,t);
	float heat=1.-smoothstep(1.28+seed*.74,3.27+seed*.54,elapsed);
	float spread=smoothstep(0.,.37,rest);
	vec3 at=MODEL_MATRIX[3].xyz;
	vec3 axis=MODEL_MATRIX[0].xyz;
	vec3 side=MODEL_MATRIX[2].xyz;
	vec3 right=INV_VIEW_MATRIX[0].xyz;
	vec3 eye=INV_VIEW_MATRIX[2].xyz;
	vec3 up=vec3(0.,1.,0.);
	vec2 corner=vec2(UV.x-.5,.5-UV.y);
	float flutter=.94+.11*sin(t*8.7+phase)+.073*sin(t*13.8+seed*12.);
	float cell=0.;
	if(id<.5) {
		// Warm reflected light around the actual contact patch.
		volume*=spread*.35*flutter*(1.-smoothstep(.55,4.29,rest));
		at+=scale*(axis*corner.x*2.3+side*corner.y*1.74);
	} else if(id<2.5) {
		float p=fract(t*(.48+.11*seed)+phase+id*.497);
		cell=(p*.77+seed*.22)*63.;
		float width=scale*(.57+1.30*p);
		at+=axis*(.43*seed-.2)*scale+vec3(.34*p,.18+p*(1.58+.24*seed),.16*p);
		at+=width*(right*corner.x+INV_VIEW_MATRIX[1].xyz*corner.y)+eye*.13;
		volume*=.64*smoothstep(0.,.23,p)*(1.-smoothstep(.60,1.,p))*(1.-smoothstep(3.62,5.32,rest));
	} else if(id<5.5) {
		// A flame on the chest, one folded over the waist, one
		// on the near sleeve. Each loses height at its own rate.
		float n=id-4.;
		float pulse=sin(t*5.36+seed*18.+phase);
		float width=(1.18-.24*abs(n))*(.42+.58*heat)*scale*flutter;
		float height=(1.80-.26*abs(n))*(.21+.79*heat)*scale*(1.+.14*pulse);
		at+=axis*n*scale*(.105+.28*spread)+side*scale*(.16*sin(id*3.8)+.04*pulse);
		at+=eye*(.44*scale)+right*corner.x*width+up*(corner.y+.48)*height;
		at.x+=(1.-UV.y)*(.102+.08*pulse);
		cell=mod(seed*53.+t*(15.3+6.4*seed),64.);
		volume*=heat*(.93-.13*abs(n));
	} else {
		// Fine hot spots spread over the torso. The lighter
		// particles lift off and die before the coals do.
		float rise=step(12.5,id);
		float p=fract(t*(.81+seed*.66)+id*.624+phase);
		at+=scale*(axis*((seed-.5)*1.15*spread)+side*(sin(id*11.+phase)*.19));
		at+=eye*.46*scale+up*.058+rise*p*vec3(.24,.92+.42*seed,.14);
		float width=mix(.096+.08*seed,.034,rise)*scale*flutter;
		at+=width*(right*corner.x+INV_VIEW_MATRIX[1].xyz*corner.y*(.62+rise*1.4));
		volume*=mix(spread*(.55+.39*sin(t*6.+id))*(1.-smoothstep(2.73,4.7,elapsed)),sin(3.14159*p)*heat,rise);
	}
	VERTEX=at;
	if(volume<=.001)VERTEX=MODEL_MATRIX[3].xyz;
	burn=vec4(id,cell,volume,heat);
	ember=vec2(seed,t);
}

vec4 sample_atlas(sampler2D atlas,vec2 grid,float index,vec2 coord) {
	float a=floor(index);
	float b=mod(a+1.,64.);
	vec2 ca=vec2(mod(a,grid.x),floor(a/grid.x));
	vec2 cb=vec2(mod(b,grid.x),floor(b/grid.x));
	vec2 inner=clamp(coord,vec2(.018),vec2(.982));
	return mix(texture(atlas,(ca+inner)/grid),texture(atlas,(cb+inner)/grid),fract(index));
}

void fragment() {
	float id=burn.x;
	vec2 q=2.*UV-1.;
	float falloff=max(0.,1.-dot(q,q));
	float alpha=burn.z;
	vec3 tint;
	if(id<.5) {
		tint=vec3(1.,.256,.019);
		alpha*=falloff*falloff;
	} else if(id<2.5) {
		vec4 f=sample_atlas(smoke,vec2(8.),burn.y,UV);
		tint=mix(vec3(.45,.43,.4),vec3(.075,.061,.056),burn.w)+f.r*.15;
		alpha*=f.a*smoothstep(0.,.32,falloff);
	} else if(id<5.5) {
		vec2 p=UV;
		if(ember.x>.5)p.x=1.-p.x;
		// Two rising turbulence fields split the outer sheet into tongues.
		vec2 pos=p*vec2(.52,.59)+vec2(ember.x*13.,ember.y*.33);
		float curl=texture(eddies,pos).r-.5;
		float grain=texture(eddies,pos*2.34+vec2(ember.y*.05,0.)).r-.5;
		p.x+=sin(ember.y*4.+UV.y*7.+ember.x*15.)*.047*(1.-UV.y)+curl*.27;
		p.y+=grain*.13+curl*.21;
		vec4 f=sample_atlas(flame,vec2(16.,4.),burn.y,p);
		float temperature=.17+dot(f.rgb,vec3(.31,.29,.08))+curl*.86+grain*.5-.22*(1.-burn.w);
		tint=mix(vec3(.38,.039,.007),vec3(1.,.205,.009),smoothstep(.05,.40,temperature));
		tint=mix(tint,vec3(1.,.74,.042),smoothstep(.40,.72,temperature));
		tint=mix(tint,vec3(1.,.997,.75),smoothstep(.72,1.04,temperature));
		vec2 foot=vec2(q.x,(UV.y-.62)*2.33);
		float flame_alpha=clamp(f.a*1.42,0.,1.)*smoothstep(.025,.36,temperature+f.a*.31);
		alpha*=flame_alpha*(1.-smoothstep(.55,1.,dot(foot,foot)*smoothstep(.4,.93,UV.y)));
		alpha*=smoothstep(0.,.084,min(p.x,1.-p.x))*(1.-smoothstep(.84,1.,UV.y));
	} else {
		tint=mix(vec3(.74,.045,.002),vec3(1.,.57,.053),falloff*falloff);
		alpha*=falloff*falloff;
	}
	ALBEDO=tint;
	ALPHA=clamp(alpha,0.,1.);
}
