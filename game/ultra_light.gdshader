shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

// Orthographic gameplay cameras only. Draw before sparks, rain, UI and film.
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
uniform bool winter = false;
uniform bool glacier = false;
uniform bool weather = true;
uniform vec3 light_origin;
uniform vec3 light_end;
uniform float light_power = 0.;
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
	if (u>7. || ramp<=0.) return 0.;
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
	// This projected height field already includes baked self-occlusion.
	float recess = 0.;
	if(!glacier){
	recess = horizon(SCREEN_UV,unit*vec2(.09,0.),d,span,.09)
		+ horizon(SCREEN_UV,unit*vec2(.045,.078),d,span,.09)
		+ horizon(SCREEN_UV,unit*vec2(-.045,.078),d,span,.09);
	recess += .72 * (horizon(SCREEN_UV,unit*vec2(0.,.27),d,span,.27)
		+ horizon(SCREEN_UV,unit*vec2(.234,.135),d,span,.27)
		+ horizon(SCREEN_UV,unit*vec2(-.234,.135),d,span,.27));
	}
	float shadow = min(.37, recess*.111);
	float mist = 0.;
	float z = mix(CLIP_SPACE_FAR,1.,d);
	vec3 point = (INV_VIEW_MATRIX * INV_PROJECTION_MATRIX * vec4(SCREEN_UV*2.-1.,z,1.)).xyz;
	vec3 eye = INV_VIEW_MATRIX[2].xyz;
	float clock = weather ? TIME : 0.;
	vec3 fog_color = vec3(1.,.823,.49);
	float distance_fog = 0.;
	vec3 air_color=vec3(.44,.60,.64);
	if (woodland) {
		vec2 ground = point.xz + vec2(.798,-.246)*point.y;
		float breeze = .25*sin(clock*.91+ground.y*.8);
		float canopy = sin(ground.x*1.33+sin(ground.y*1.5)+breeze)
			+ .57*sin(dot(ground,vec2(2.31,-2.77))+breeze*2.)
			+ .34*sin(dot(ground,vec2(5.13,4.2))+.9*sin(ground.x*7.3)+breeze*3.);
		float shade = smoothstep(-.45,1.15,canopy);
		float cloud = sin(ground.x*.44 + ground.y*.36+clock*.27)+.59*cos(ground.y*.68-clock*.19);
		shadow += .18*shade+.086*smoothstep(.12,1.61,cloud);
		mist = .34*shaft(point,eye,vec2(12.57,-5.09),1.69)
			+ .12*shaft(point,eye,vec2(9.86,-4.37),.71)
			+ .34*shaft(point,eye,vec2(-7.2,-8.35),2.38)
			+ .165*shaft(point,eye,vec2(-10.36,-8.28),1.12)
			+ .19*shaft(point,eye,vec2(1.01,-10.36),1.38)
			+ .235*shaft(point,eye,vec2(5.23,1.71),1.18)
			+ .13*shaft(point,eye,vec2(3.67,1.11),.52)
			+ .26*shaft(point,eye,vec2(-.53,3.64),1.59)
			+ .12*shaft(point,eye,vec2(1.24,3.04),.53)
			+ .24*shaft(point,eye,vec2(7.66,-12.91),2.1)
			+ .14*shaft(point,eye,vec2(18.19,2.06),1.51);
		float dust = sin(point.z*.73+clock*.42+point.x*.81);
		mist *= (1.15-.48*shade)*(.97+.085*dust+.053*cloud);
		distance_fog=.197*smoothstep(3.,23.,-point.z)+.036*smoothstep(3.,11.,point.y);
		air_color=vec3(.40,.58,.61);
	}else if(winter){
		vec2 ground = point.xz+vec2(-.828,.319)*point.y;
		float waves = .5+.25*sin(ground.x*.41+ground.y*.319-clock*.76)+.25*sin(ground.x*.28-ground.y*.83-clock*.54);
		shadow+=.14*smoothstep(.30,.96,waves);
		float gorge=1.-smoothstep(-20.,-.8,point.y);
		distance_fog= (.19+.23*waves)*gorge+.20*smoothstep(4.,22.,-point.z);
		air_color=vec3(.51,.688,.842);
		float drift=sin(point.x*.86+sin(point.z*1.29)-clock*2.4)+.45*sin(point.z*6.26+point.x*1.48-clock*3.2);
		mist=.076*smoothstep(.31,1.41,drift)*smoothstep(.1,2.7,abs(point.z))*(1.-smoothstep(.3,1.83,abs(point.y)));
		if (!weather) mist=0.;
		float ridge=ground.x+.62*ground.y+.26*sin(ground.y*.64)+.09*clock;
		float slot=sin(ridge*.47+.27*sin(ground.y*.75));
		float sunlight=.133*smoothstep(.08,1.,slot)+.039*smoothstep(.79,.99,cos(2.2*ridge));
		sunlight*=.63+.37*smoothstep(-11.,.12,point.y);
		fog_color=mix(vec3(.83,.927,1.),vec3(1.,.774,.493),sunlight/(sunlight+mist+.0001));
		mist+=sunlight;
	}
	float opacity = mist + shadow*(1.-mist);
	vec3 tint = vec3(.011,.021,.038)*shadow*(1.-mist)+fog_color*mist;
	tint=mix(tint,air_color,distance_fog);
	opacity=mix(opacity,1.,distance_fog);
	// Reproject onto visible geometry, including actor clothing, weeds and walls.
	if(light_power>.001){
		vec3 ab=light_end-light_origin;
		vec3 ap=point-light_origin;
		float f=clamp(dot(ap,ab)/max(.001,dot(ab,ab)),0.,1.);
		vec3 radial=ap-ab*f;
		float dist2=dot(radial,radial);
		float power=light_power*exp(-dist2*.40)*(.32+.26*exp(-f*f*11.));
		tint=mix(tint,vec3(1.,.616,.207),power);
		opacity=mix(opacity,1.,power);
	}
	ALBEDO = tint/max(.0001,opacity);
	ALPHA = clamp(opacity,0.,1.);
}
