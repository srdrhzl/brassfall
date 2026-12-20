shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords;

// Four resident sheets/fields. Packet centres are in world space, not locked
// to the player or camera. centres.w is age / travel time, headings.xyz is
// travel, headings.w is emission order. The radius follows real travel.
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D vapor : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D billow : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D eddies : filter_linear_mipmap, repeat_enable;
uniform vec4 centres[64];
uniform vec4 headings[64];
// Burst phase, elapsed time after cutoff, local cooling and spread.
uniform vec4 trails[64];
uniform vec3 axis = vec3(1.,0.,0.);
uniform float reach = 0.1;
uniform float burst = 0.;
uniform float timer = 0.;
uniform vec3 scroll = vec3(0.);
uniform float injecting = 0.;

varying flat vec4 layer;
varying flat vec3 packet;

void vertex() {
	float kind = UV2.x;
	float id = UV2.y;
	int slot = int(kind > 3.5 ? floor(id*0.5) : id);
	vec4 parcel = centres[slot];
	vec4 dir = headings[slot];
	vec4 trail = trails[slot];
	float phase = trail.x;
	float off = trail.y;
	float cold = trail.z;
	// Fluid on the outside rolls more slowly than the jet's leading edge.
	// Interpolate neighbouring samples of this burst. A lobe keeps its
	// texture and phase when it crosses from one sample to the next.
	float shift = kind < 0.5 ? scroll.x : (kind < 1.5 ? scroll.y : scroll.z);
	float serial = dir.w;
	if (kind < 2.5) {
		// When released, carry the original texture with the parcel instead
		// of continually injecting new atlas frames into the detached head.
		shift = mod(shift-off*74.*(kind < 0.5 ? .83 : (kind < 1.5 ? .67 : .46)),4096.);
		int neighbour = min(63,slot+1);
		vec4 next_dir = headings[neighbour];
		vec4 next_pos = centres[neighbour];
		if (parcel.w > 0. && next_pos.w > 0. && mod(next_dir.w-serial,4096.) == 1.) {
			float t=fract(shift);
			parcel=mix(parcel,next_pos,t);
			dir.xyz=mix(dir.xyz,next_dir.xyz,t);
			cold=mix(cold,trails[neighbour].z,t);
		}
		serial = mod(serial-floor(shift),4096.);
	}
	float age = parcel.w;
	float hash = fract(serial*0.1031);
	hash *= hash+33.33;
	float seed = fract(2.*hash*hash)*79.+phase*4.93;
	vec3 pos = parcel.xyz;
	float travel = length(dir.xyz);
	vec3 forward = dir.xyz/max(0.00001,travel);
	float opacity = smoothstep(0.,0.04,age)*(1.-smoothstep(0.90,1.15,age));
	float frame = 0.;
	float angle = 0.;
	float thermal = 0.;
	vec2 size = vec2(0.);
	float radius = trail.w*travel;
	// Two scales of moving vortices. Neighbouring parcels turn together,
	// while droplets and folds have independent spin and crosswind.
	float spin = (11.8+2.35*sin(phase))*age-3.04*timer+phase+off*3.2;
	float curl = sin(spin)+0.43*sin(21.5*age+timer*2.53+phase*2.12);
	float pulse = 0.98 + 0.19*cos(spin*1.87+phase) + 0.095*sin(3.23*spin+phase*.83);
	pulse *= 1.0+.095*sin(9.7*age+phase*1.64-timer*3.4);
	vec3 up = vec3(0.,1.,0.);
	vec3 across = cross(forward,up);
	pos += across*radius*(curl*.36+(.13+.28*cold)*sin(seed+age*4.));
	pos.y += radius*(.17+.24*age+.27*cos(spin)+(.13+.25*cold)*sin(seed*2.+age*5.));
	pos.y = max(pos.y,0.08);
	if (kind < 0.5) {
		// Soot rolls back from the leading edge and drifts above the flame.
		frame = mod(seed*4.+age*19.+off*9.,64.);
		angle = 0.62*sin(seed)+age;
		size = vec2(2.57,2.30)*radius*pulse;
		pos += up*radius*(0.46+0.35*cos(3.6*age+seed));
		pos += across*radius*0.45*sin(seed*4.);
		opacity *= (.70*smoothstep(.38,1.,age)+.34*smoothstep(.08,.57,cold))*(1.-smoothstep(.45,1.,cold));
		size *= 1.+cold*.31;
	} else if (kind < 1.5) {
		// The combustion fronts grow from folded fuel into rolling heads.
		frame = 2.4+5.65*age+1.45*sin(seed)+3.9*smoothstep(0.79,1.16,age)+cold*4.7;
		angle = 0.6*sin(seed)+age*sin(seed*15.)*1.22;
		size = vec2(1.05+radius*2.68,0.28+radius*2.44)*pulse;
		thermal = .84-.32*age+.09*sin(1.41*spin)-.50*cold;
		opacity *= .97*(1.-smoothstep(.16,.85,cold));
		size *= 1.-.47*cold;
	} else if (kind < 2.5) {
		// Strips of hot fuel peel off the rolling surface. The flame atlas
		// rises from its bottom edge, so its top faces downstream.
		frame = mod(seed*3.6+age*22.,64.);
		angle = 0.10*curl+age*0.58*sin(seed+age*3.6);
		size = vec2(1.54+radius*1.46,0.21+radius*1.03)*pulse;
		pos += across*radius*0.48*cos(seed*3.2+age*4.);
		pos.y += radius*0.27*cos(seed*8.+age*6.2);
		thermal = 1.03-0.30*age;
		opacity *= (0.84-0.46*age)*(1.-smoothstep(0.54,0.98,age));
	} else if (kind < 3.5) {
		// A short atomising spray anchors the moving parcels to the nozzle.
		seed = id*7.78+burst*3.41;
		forward = axis;
		age = id*0.023;
		float run = min(reach,1.73);
		pos = MODEL_MATRIX[3].xyz+axis*(run*(0.135+id*0.152));
		frame = mod(seed+timer*24.,64.);
		angle = .06*sin(id*1.42+timer*13.+burst);
		size = vec2(run*(0.41+id*0.19),min(1.,run*2.)*(0.109+0.082*id));
		opacity = injecting;
		thermal = 1.21-id*0.073;
	} else {
		seed += mod(id,2.)*13.1;
		pos += across*radius*1.28*cos(seed+2.9*age);
		pos.y += radius*(1.13*sin(seed*8.13+age*1.5)-0.23*age);
		angle = 0.27*sin(seed*2.)+0.14*curl;
		thermal = 0.86-0.35*age+0.23*sin(seed+age*4.);
		size = vec2(0.19+0.09*cos(seed),0.051+0.017*sin(seed));
		opacity *= smoothstep(0.08,0.43,age);
	}
	// Screen-space tangent works for the game's orthographic views in
	// both directions. The depth bias keeps the lower swirl off the floor.
	vec3 eye = INV_VIEW_MATRIX[2].xyz;
	vec3 side = normalize(cross(eye,forward)+INV_VIEW_MATRIX[1].xyz*0.0001);
	vec3 along = cross(side,eye);
	vec2 q = (UV-0.5)*size;
	q = vec2(q.x*cos(angle)-q.y*sin(angle),q.x*sin(angle)+q.y*cos(angle));
	VERTEX = pos + along*q.x + side*q.y + eye*(size.y*0.235);
	if (kind > 1.5 && kind < 2.5) opacity*=1.-smoothstep(.06,.65,cold);
	if (kind > 3.5) opacity*=1.-smoothstep(.25,.8,cold);
	if (kind < 2.5 || kind > 3.5) opacity *= smoothstep(0.,6.,float(slot));
	if (opacity < 0.001) { VERTEX = MODEL_MATRIX[3].xyz; }
	layer = vec4(kind,opacity,frame,thermal);
	packet = vec3(age,seed,spin);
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
		float backlight = (1.0-age*0.84)*(0.34+f.r);
		rgb = vec3(0.051,0.038,0.045)+vec3(0.61,0.24,0.061)*backlight+f.r*0.10;
		alpha *= f.a*(1.-smoothstep(0.75,1.,dot(q,q)));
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
			alpha *= f.a*(1.-smoothstep(0.80,1.0,dot(q,q)));
		} else {
			vec4 f = sheet(atlas,vec2(uv.y,1.-uv.x),vec2(16.,4.),layer.z);
			temp = layer.w+0.35*(f.g-0.65)+0.34*rough+0.33*fold;
			alpha *= f.a*smoothstep(0.,0.22,UV.x)*(1.-smoothstep(0.71,1.,abs(q.y)));
		}
		rgb = fire_color(temp);
	} else {
		rgb = fire_color(layer.w);
		alpha *= 1.-smoothstep(0.01,0.90,dot(q,q));
	}
	ALBEDO = rgb;
	ALPHA = clamp(alpha,0.,1.);
}
