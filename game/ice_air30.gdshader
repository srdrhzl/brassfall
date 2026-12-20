shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform bool powder = false;
varying vec4 tint;
varying vec2 current;

float hash_air(vec2 cell) {
	vec3 q = fract(cell.xyx * vec3(.1031,.1030,.0973));
	q += dot(q,q.yzx + 33.33);
	return fract((q.x + q.y)*q.z);
}

float plume(vec2 p) {
	vec2 b = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(hash_air(b),hash_air(b+vec2(1.,0.)),f.x),
		mix(hash_air(b+vec2(0.,1.)),hash_air(b+vec2(1.)),f.x),f.y);
}

void vertex() {
	vec3 p = MODEL_MATRIX[3].xyz;
	vec4 seed = INSTANCE_CUSTOM;
	float phase = 6.283185*seed.z;
	// Wind fronts pass through the field. Grains in the same front catch
	// the light together but tumble and settle at different speeds.
	float wind = .5 + .26*sin(TIME*.91-p.x*.21-p.z*.46)
		+ .24*sin(TIME*1.36-p.x*.32+p.z*.18);
	float t = phase+TIME*(.87+.74*seed.y);
	current = vec2(0.);
	if (powder) {
		float age = fract(seed.x + TIME*(.153+.123*seed.w));
		float lift = sin(age*3.141593);
		float across = (seed.z-.65)*.26;
		vec2 shape = VERTEX.xy * vec2(7.8+seed.y*6.,1.6+seed.w*1.9);
		float travel = (age-.5)*(9.+seed.z*4.)+.63*wind;
		p.x += travel+shape.x;
		p.z += shape.y + across*(travel+shape.x) + .27*cos(t);
		p.y = .16 + lift*(.18 + .52*seed.z) + shape.x*.017;
		current = shape*vec2(.39,1.35) + seed.xy*53. + vec2(-age*1.3,age*.62);
		tint = vec4(.87,.945,1.,lift*lift*(.11+.19*wind));
		POSITION = PROJECTION_MATRIX*VIEW_MATRIX*vec4(p,1.);
	} else {
		float age = fract(seed.x+TIME*(.084+.063*seed.w));
		float drift = (age-.5)*(14.+9.*seed.y);
		p.x += drift+.38*sin(t)+.94*wind;
		p.z += .49*cos(t)-drift*.11;
		p.y = .08 + 13.2*(1.-age)+.16*sin(2.15*t);
		float fade = smoothstep(.0,.15,age)*(1.-smoothstep(.91,1.,age));
		float streak = smoothstep(.88,.992,seed.z);
		float pixel = 2./(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1].y));
		float breadth = clamp(.026+.038*seed.y*seed.y,1.08*pixel,3.5*pixel);
		vec2 extent = vec2(breadth*(1.12+.65*wind)+streak*(.042+.068*wind),breadth);
		vec2 axis = normalize(vec2(1.,-.4+.24*wind+.18*sin(t)));
		vec4 eye = VIEW_MATRIX*vec4(p,1.);
		eye.xy += mat2(axis,vec2(-axis.y,axis.x))*(VERTEX.xy*extent);
		POSITION = PROJECTION_MATRIX*eye;
		float flash = smoothstep(.82,1.,cos(t*3.4+phase));
		float density = (.18+.24*seed.y+.16*wind+.19*flash)*(.95-.42*streak);
		tint = vec4(mix(vec3(.76,.865,.96),vec3(1.,.986,.93),flash),fade*density);
	}
}

void fragment() {
	vec2 uv = UV*2.-1.;
	float opacity;
	if (powder) {
		// Shear each wisp into fraying filaments, feathering all four
		// borders before the drift recycles. Depth testing hides it behind rocks.
		float bend = plume(current*vec2(.88,1.37))-.5;
		vec2 q = current + vec2(.26,1.16)*bend;
		float bands = plume(q*vec2(1.75,4.7))*.61
			+ plume(q*vec2(3.7,10.3))*.25 + plume(q*vec2(9.2,23.))* .14;
		float rim = 1.-smoothstep(.36,1.,dot(uv,uv));
		float veil = uv.y + bend*.46;
		opacity = rim*exp(-3.8*veil*veil)*smoothstep(.23,.83,bands);
	} else {
		opacity = 1.-smoothstep(.055,1.,dot(uv,uv));
	}
	ALBEDO = tint.rgb;
	ALPHA = opacity*tint.a;
}
