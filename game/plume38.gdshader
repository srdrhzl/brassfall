shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords;

// Four resident sheets/fields. Packet centres are in world space, not locked
// to the player or camera. centres.w is fraction of range, headings.xyz is
// travel, headings.w is emission order. The radius follows real travel.
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D vapor : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D billow : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D eddies : filter_linear_mipmap, repeat_enable;
uniform vec4 centres[128];
uniform vec4 headings[128];
// Independent phase, time at rest, local cooling and spread.
uniform vec4 trails[128];
uniform vec3 axis = vec3(1.,0.,0.);
uniform float reach = 0.1;
uniform float burst = 0.;
uniform float timer = 0.;
uniform float injecting = 0.;

varying flat vec4 layer;
varying flat vec4 packet;

void vertex() {
	float kind = UV2.x;
	float id = UV2.y;
	// A second, slower layer shares only the immutable launch ray. Alternate
	// these two speeds at each sample so older fuel stays behind the front.
	bool inner = kind > .5 && kind < 1.5 && mod(id,2.) > .5;
	int slot = int(kind > 3.5 || (kind > .5 && kind < 1.5) ? floor(id*.5) : id);
	vec4 parcel = centres[slot];
	vec4 dir = headings[slot];
	vec4 trail = trails[slot];
	float phase = trail.x;
	float off = trail.y;
	float cold = trail.z;
	// Separate heat loss from smoke opacity. The short nozzle uses no
	// parcel state, even when its vertex index coincides with a dying ray.
	float cool = kind>2.5 && kind<3.5 ? 0. : cold;
	// The same texture travels with one world-space eddy until burnout.
	// Only the short nozzle spray below consults the current weapon pose.
	float serial = dir.w;
	float age = parcel.w;
	float hash = fract(serial*0.1031);
	hash *= hash+33.33;
	float seed = fract(2.*hash*hash)*79.+phase*4.93;
	vec3 pos = parcel.xyz;
	float roll = sin(phase + serial*.194);
	if (inner) {
		// Constant fraction for the whole lifetime, including lift-off.
		// Drift is radial, never a pull towards a moving gun.
		float speed = .752+.072*roll+.127*sin(seed);
		pos -= dir.xyz*(1.-speed);
		age *= speed;
		seed += 15.74;
	}
	float travel = length(dir.xyz);
	vec3 forward = dir.xyz/max(0.00001,travel);
	float opacity = smoothstep(0.,0.04,age);
	float frame = 0.;
	float angle = 0.;
	float thermal = 0.;
	vec2 size = vec2(0.);
	float radius = trail.w*travel*(.91+.093*sin(seed));
	// Turbulence distorts a lobe around its own ray.
	float spin = (11.8+2.35*sin(phase))*age-3.04*timer+phase+off*3.2;
	float curl = sin(spin)+0.43*sin(21.5*age+timer*2.53+phase*2.12);
	float pulse = 0.98 + 0.105*cos(spin*1.87+phase) + 0.054*sin(3.23*spin+phase*.83);
	pulse *= 1.0+.055*sin(9.7*age+phase*1.64-timer*3.4);
	pulse *= 1.+.107*roll;
	if (kind > .5 && kind < 1.5 && !inner) pulse=max(.92,pulse);
	vec3 up = vec3(0.,1.,0.);
	vec3 across = cross(forward,up);
	pos += across*radius*(.16*sin(seed*2.1)+.087*sin(age*4.+seed)+.107*curl);
	pos.y += radius*(.12+.21*age+.11*cos(spin)+.16*sin(seed*2.+age*5.));
	pos.y = max(pos.y,0.08);
	if (kind < 0.5) {
		// Soot rolls back from the leading edge and drifts above the flame.
		frame = mod(seed*4.+age*19.+off*9.,64.);
		angle = 0.62*sin(seed)+age;
		size = vec2(2.57,2.30)*radius*pulse;
		pos += up*radius*(0.46+0.35*cos(3.6*age+seed));
		pos += across*radius*0.45*sin(seed*4.);
		opacity *= (.12*smoothstep(.61,.97,age)+.18*smoothstep(.016,.35,cold))*(1.-smoothstep(.25,.98,cold));
		size *= 1.+cold*.54;
		pos.y += cold*radius*.43;
		pos += across*radius*.28*cold*sin(seed);
	} else if (kind < 1.5) {
		// The combustion fronts grow from folded fuel into rolling heads.
		frame = 2.4+5.65*age+1.45*sin(seed)+3.9*smoothstep(0.79,1.16,age)+cold*4.7;
		angle = 0.42*sin(seed)+age*sin(seed*15.)*1.10;
		size = vec2(.83+radius*2.28,.32+radius*2.17)*pulse;
		if (inner) {
			angle += .48*cos(seed);
			frame += 1.56;
			size *= vec2(1.08,.79);
			pos.y += radius*(.09+.26*sin(seed+age));
		}
		thermal = .83-.245*age+.077*sin(1.41*spin)+.064*roll-.52*cold;
		opacity *= (inner ? .36 : .68)*(1.-smoothstep(.085,.52,cold));
		if (inner) {
			opacity *= smoothstep(.0,.14,age)*(1.-smoothstep(.065,.39,cold));
			thermal += .013;
		}
		size *= 1.+.13*sin(3.14*cold)-.26*cold;
	} else if (kind < 2.5) {
		// Strips of hot fuel peel off the rolling surface. The flame atlas
		// rises from its bottom edge, so its top faces downstream.
		frame = mod(seed*3.6+age*22.,64.);
		float wake = travel*(.26+.076*sin(seed*2.));
		angle = 0.043*curl+age*0.12*sin(seed+age*3.6);
		// This filament stretches behind its own moving front. It never
		// points back at a displaced nozzle or towards a newer flame.
		pos -= forward * (.5*wake);
		size = vec2(.72+radius*1.22+wake,.21+radius*1.46)*pulse;
		pos += across*radius*0.22*cos(seed*3.2+age*4.);
		pos.y += radius*0.14*cos(seed*8.+age*6.2);
		thermal = .97-0.32*age;
		opacity *= (.41-.22*age)*(1.-smoothstep(.21,.83,age));
	} else if (kind < 3.5) {
		// A short atomising spray anchors the moving parcels to the nozzle.
		seed = id*7.78+burst*3.41;
		forward = axis;
		age = id*0.023;
		float run = min(reach,.76);
		pos = MODEL_MATRIX[3].xyz+axis*(run*(0.135+id*0.152));
		frame = mod(seed+timer*24.,64.);
		angle = .06*sin(id*1.42+timer*13.+burst);
		size = vec2(run*(0.50+id*0.17),min(1.,run*2.)*(0.097+0.046*id));
		opacity = injecting;
		thermal = 1.21-id*0.073;
	} else {
		seed += mod(id,2.)*13.1;
		pos += across*radius*1.28*cos(seed+2.9*age);
		pos.y += radius*(1.13*sin(seed*8.13+age*1.5)-0.23*age);
		angle = 0.27*sin(seed*2.)+0.14*curl;
		thermal = 0.86-0.35*age+0.23*sin(seed+age*4.);
		size = vec2(0.19+0.09*cos(seed),0.051+0.017*sin(seed));
		opacity *= .57*smoothstep(0.08,0.43,age);
	}
	// Screen-space tangent works for the game's orthographic views in
	// both directions. The depth bias keeps the lower swirl off the floor.
	vec3 eye = INV_VIEW_MATRIX[2].xyz;
	vec3 side = normalize(cross(eye,forward)+INV_VIEW_MATRIX[1].xyz*0.0001);
	vec3 along = cross(side,eye);
	vec2 q = (UV-0.5)*size;
	q = vec2(q.x*cos(angle)-q.y*sin(angle),q.x*sin(angle)+q.y*cos(angle));
	VERTEX = pos + along*q.x + side*q.y + eye*(size.y*0.235);
	if (kind > 1.5 && kind < 2.5) opacity*=1.-smoothstep(.035,.37,cold);
	if (kind > 3.5) opacity*=1.-smoothstep(.075,.53,cold);
	if (opacity < 0.001) { VERTEX = MODEL_MATRIX[3].xyz; }
	layer = vec4(kind,opacity,frame,thermal);
	packet = vec4(age,seed,parcel.w,cool);
}

vec4 sheet(sampler2D tex, vec2 uv, vec2 grid, float frame) {
	float cell = floor(frame);
	float next_cell = mod(cell+1.,grid.x*grid.y);
	vec2 a = vec2(mod(cell,grid.x),floor(cell/grid.x));
	vec2 b = vec2(mod(next_cell,grid.x),floor(next_cell/grid.x));
	vec2 local = clamp(uv,vec2(0.021),vec2(0.979));
	return mix(texture(tex,(a+local)/grid),texture(tex,(b+local)/grid),fract(frame));
}

vec3 fire_color(float t) {
	vec3 rgb = mix(vec3(0.049,0.035,0.043),vec3(0.53,0.106,0.013),smoothstep(0.09,0.41,t));
	rgb = mix(rgb,vec3(1.0,0.36,0.004),smoothstep(0.38,0.62,t));
	rgb = mix(rgb,vec3(1.,0.78,0.045),smoothstep(0.62,0.89,t));
	return mix(rgb,vec3(1.,0.99,0.84),smoothstep(0.86,1.10,t));
}

void fragment() {
	float kind = layer.x;
	float age = packet.x;
	float seed = packet.y;
	float alpha = layer.y;
	vec3 rgb;
	vec2 q = 2.*UV-1.;
	if (kind < 0.5) {
		vec4 f = sheet(vapor,UV,vec2(8.),layer.z);
		float backlight = (1.-smoothstep(0.,.17,packet.w))*(1.-smoothstep(.58,1.,age));
		vec3 ash = mix(vec3(.061,.069,.073),vec3(.42,.431,.44),clamp(f.r*1.04+packet.w*.34,0.,1.));
		rgb = ash + vec3(.28,.081,.009)*backlight*(.32+f.r);
		float wisps=texture(eddies,UV*.62+vec2(seed*.23,seed*.42-timer*.09)).r;
		alpha *= f.a*(1.-smoothstep(.52,1.,dot(q,q)))*smoothstep(.23,.62,wisps);
	} else if (kind < 3.5) {
		vec2 drift = vec2(seed*0.317-timer*0.11,age*0.23+seed*0.47);
		float rough = texture(eddies,UV*0.63+drift).r-0.5;
		float fold = texture(eddies,UV*0.32+drift.yx+vec2(0.,timer*0.16)).r-0.5;
		vec2 uv = UV+vec2(fold,rough)*0.19;
		float temp;
		if (kind < 1.5) {
			vec4 f = sheet(billow,uv,vec2(5.),layer.z);
			float brightness = dot(f.rgb,vec3(0.45,0.42,0.13));
			temp = layer.w + 0.53*(brightness-0.51) + rough*0.62 + fold*0.52;
			// A soft interior stays luminous even between atlas tongues.
			// This density is local to the same eddy, never a strip to the muzzle.
			float core = .715*(1.-smoothstep(.13,.61,dot(q,q)));
			float heat = 1.-smoothstep(.012,.136,packet.w);
			float belly = .604+.193*rough+.17*fold+.255*(brightness-.44);
			temp = mix(temp,max(temp,belly),heat);
			alpha *= max(core, f.a)*(1.-smoothstep(.67,1.0,dot(q,q)));
		} else {
			vec4 f = sheet(atlas,vec2(uv.y,1.-uv.x),vec2(16.,4.),layer.z);
			temp = layer.w+0.35*(f.g-0.65)+0.34*rough+0.33*fold;
			alpha *= f.a*smoothstep(0.,0.22,UV.x)*(1.-smoothstep(0.71,1.,abs(q.y)));
		}
		// A cold plume must not turn orange again where many layers overlap.
		// Cool each fragment before blending and break the edges into ash.
		float rim = smoothstep(.84,1.,packet.z);
		float quench = packet.w+rim*mix(.016,.082,smoothstep(0.,.078,packet.w));
		float eddy = (.151*rough+.116*fold)*smoothstep(.0,.074,quench);
		float loss = smoothstep(.025,.216,quench+eddy);
		float soot = smoothstep(.096,.269,quench+eddy);
		vec3 coal = mix(vec3(.29,.056,.021),vec3(.157,.166,.173),soot);
		rgb = mix(fire_color(temp),coal,loss);
		// The fuel that is still travelling can ignite targets. A few warm
		// flecks in the turbulent core mark its path until impact.
		float ember = smoothstep(.028,.084,packet.w)*(1.-smoothstep(.19,.265,packet.w));
		float islands = smoothstep(.094,.245,rough*.86-fold*.54);
		rgb = mix(rgb,vec3(.96,.19,.042),.84*ember*islands);
		// Fading areas open small windows in the plume where its cooler
		// smoke is already rising. Hot tongues burn through for a moment.
		alpha *= 1.-.81*smoothstep(.087,.297,quench+eddy*1.42)*(1.-.6*islands*ember);
		alpha *= 1.-smoothstep(.185,.41,quench+eddy);
	} else {
		rgb = mix(fire_color(layer.w),vec3(.23,.048,.019),smoothstep(.016,.17,packet.w+.072*smoothstep(.66,1.,packet.z)));
		alpha *= 1.-smoothstep(0.01,0.90,dot(q,q));
	}
	ALBEDO = rgb;
	ALPHA = clamp(alpha,0.,1.);
}
