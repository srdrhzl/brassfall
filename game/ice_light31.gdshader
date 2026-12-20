shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

// Orthographic gameplay cameras only. Draw before sparks, rain, UI and film.
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D opaque_scene : hint_screen_texture, repeat_disable, filter_linear;
uniform bool weather = true;
uniform vec3 light_origin;
uniform vec3 light_end;
uniform float light_power = 0.;
void vertex(){POSITION=vec4(VERTEX.xy,1.,1.);}

// Orthographic reflection about the level playing surface. Orthographic eye
// (0,.8,.6) reflects to (0,.8,-.6). At height h the sample is 1.2h above
// the current fragment in camera space and 0.35h closer to the lens.
vec4 reflect_ice(vec2 at,vec3 p,float d,vec2 unit,float span) {
	if(abs(p.y+.008)>.004) return vec4(0.);
	vec3 ground=textureLod(opaque_scene,at,0.).rgb;
	float mask=smoothstep(.048,.194,ground.b-ground.r)*(1.-smoothstep(.48,.765,ground.r));
	if(mask<.02) return vec4(0.);
	vec2 fracture=vec2(sin(147.*p.z+11.*p.x)+.79*sin(96.*p.z-24.1*p.x),sin(p.z*51.+p.x*19.2));
	vec2 ray=(vec2(0.,-1.2)+.012*fracture)*unit;
	float seed=fract(52.982*fract(dot(floor(88.*p.xz),vec2(.06711,.00583))));
	float h=.046+.106*seed;
	for(int i=0;i<16;++i){
		vec2 uv=at+ray*h;
		if(uv.y<.001) break;
		float gap=(textureLod(depth_map,uv,0.).r-d)*span-.35*h;
		if(gap>-.018 && gap<1.27){
			vec3 object=textureLod(opaque_scene,uv,0.).rgb;
			float fade=(1.-smoothstep(.52,2.10,h))*(1.-smoothstep(.67,1.24,gap));
			vec3 tint=object*vec3(.85,.935,.975)+vec3(.014,.046,.059);
			return vec4(tint,mask*fade*.47);
		}
		h+=.131;
	}
	return vec4(0.);
}
void fragment() {
	float d = textureLod(depth_map,SCREEN_UV,0.).r;
	vec2 unit = .5 * abs(vec2(PROJECTION_MATRIX[0].x,PROJECTION_MATRIX[1].y));
	float span = abs(INV_PROJECTION_MATRIX[2].z) * (1.-CLIP_SPACE_FAR);
	// This projected height field already includes baked self-occlusion.
	float shadow=0.;
	float mist = 0.;
	float z = mix(CLIP_SPACE_FAR,1.,d);
	vec3 point = (INV_VIEW_MATRIX * INV_PROJECTION_MATRIX * vec4(SCREEN_UV*2.-1.,z,1.)).xyz;
	float clock = weather ? TIME : 0.;
	vec3 fog_color = vec3(1.,.823,.49);
	float distance_fog = 0.;
	vec3 air_color=vec3(.44,.60,.64);
	{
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
	vec4 mirror=reflect_ice(SCREEN_UV,point,d,unit,span);
	tint+=mirror.rgb*mirror.a*(1.-opacity);
	opacity+=mirror.a*(1.-opacity);
	ALBEDO = tint/max(.0001,opacity);
	ALPHA = clamp(opacity,0.,1.);
}
