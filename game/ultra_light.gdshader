shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

// Orthographic gameplay cameras only. Draw before sparks, rain, UI and film.
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
uniform bool woodland = false;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1., 1.);
}

// Opposing horizon angles cancel on planar surfaces. Reject silhouettes
// whose neighbours actually belong to a distant surface behind the object.
float horizon(vec2 uv, vec2 offset, float depth, float span, float r) {
	vec2 h = (vec2(textureLod(depth_map,uv+offset,0.).r,
		textureLod(depth_map,uv-offset,0.).r) - depth) * span;
	vec2 s = h * inversesqrt(h*h + vec2(r*r));
	float far_gap = max(abs(h.x),abs(h.y));
	return max(0., s.x+s.y-.078) * (1.-smoothstep(r*3.7,r*7.2,far_gap));
}

// Integrate a soft shaft along the visible segment of the view ray.
// The sun travels towards (0.91,-1.14,-0.28) in the grove. Project the
// ray onto the ground along that axis so the gaps stay over the same stones.
float shaft(vec3 p, vec3 eye, vec2 gap, float width) {
	vec2 sun = vec2(.798,-.246);
	vec2 delta = gap - (p.xz + sun*p.y);
	vec2 ray = eye.xz + sun*eye.y;
	float along = dot(delta,ray)/max(dot(ray,ray),.001);
	float altitude = p.y + along*eye.y;
	float ramp = smoothstep(-width,width,along) * smoothstep(-.1,2.1,altitude);
	ramp *= 1.-smoothstep(9.,17.,altitude);
	vec2 x = delta - ray*along;
	float u = dot(x,x)/(width*width);
	// Softer envelope and two narrow streaks left by the broken canopy.
	float streak = dot(x,vec2(1.,-.45))/width;
	float penumbra = exp(-u*1.45);
	float core = exp(-u*17.) + .6*exp(-46.*(streak+.57)*(streak+.57));
	return ramp * penumbra * (.49+.51*core);
}

void fragment() {
	float d = textureLod(depth_map,SCREEN_UV,0.).r;
	vec2 unit = .5 * abs(vec2(PROJECTION_MATRIX[0].x,PROJECTION_MATRIX[1].y));
	float span = abs(INV_PROJECTION_MATRIX[2].z) * (1.-CLIP_SPACE_FAR);
	float recess = horizon(SCREEN_UV,unit*vec2(.09,0.),d,span,.09)
		+ horizon(SCREEN_UV,unit*vec2(.045,.078),d,span,.09)
		+ horizon(SCREEN_UV,unit*vec2(-.045,.078),d,span,.09);
	recess += .72 * (horizon(SCREEN_UV,unit*vec2(0.,.27),d,span,.27)
		+ horizon(SCREEN_UV,unit*vec2(.234,.135),d,span,.27)
		+ horizon(SCREEN_UV,unit*vec2(-.234,.135),d,span,.27));
	float shadow = min(.37, recess*.111);
	float mist = 0.;
	if (woodland) {
		float z = mix(CLIP_SPACE_FAR,1.,d);
		vec3 point = (INV_VIEW_MATRIX * INV_PROJECTION_MATRIX * vec4(SCREEN_UV*2.-1.,z,1.)).xyz;
		vec3 eye = INV_VIEW_MATRIX[2].xyz;
		vec2 ground = point.xz + vec2(.798,-.246)*point.y;
		float breeze = .17*sin(TIME*.91+ground.y*.8);
		float canopy = sin(ground.x*1.33+sin(ground.y*1.5)+breeze)
			+ .57*sin(dot(ground,vec2(2.31,-2.77))+breeze*2.)
			+ .34*sin(dot(ground,vec2(5.13,4.2))+.9*sin(ground.x*7.3)+breeze*3.);
		float shade = smoothstep(-.45,1.15,canopy);
		shadow += .16*shade;
		mist = .26*shaft(point,eye,vec2(12.57,-5.09),1.69)
			+ .072*shaft(point,eye,vec2(9.86,-4.37),.71)
			+ .171*shaft(point,eye,vec2(-7.2,-8.35),2.38)
			+ .078*shaft(point,eye,vec2(-10.36,-8.28),1.12)
			+ .11*shaft(point,eye,vec2(1.01,-10.36),1.38)
			+ .14*shaft(point,eye,vec2(5.23,1.71),1.18)
			+ .085*shaft(point,eye,vec2(3.67,1.11),.52);
		mist *= (1.12-.52*shade);
	}
	float opacity = mist + shadow*(1.-mist);
	vec3 tint = vec3(.009,.015,.022);
	ALBEDO = mix(tint,vec3(1.,.887,.603),mist/max(.0001,opacity));
	ALPHA = opacity;
}
