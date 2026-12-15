shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled, fog_disabled;

uniform sampler2D stone:source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D impressions:hint_default_black, filter_linear, repeat_disable;
uniform bool winter;
uniform bool moving;
uniform float origin_z;
uniform vec2 history_scale;
varying vec3 world;

void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	vec3 ink=texture(stone,UV).rgb;
	// Keep the stone lip still. Only turquoise water carries two independent
	// wave trains and sharp little patches of specular light.
	if(!winter && moving && (UV.y>.77 || UV.y<.42)){
		float water=smoothstep(.021,.11,ink.g-ink.r)*smoothstep(.0,.06,ink.b-ink.r);
		if(water>.005){
			vec2 p=world.xz;
			float a=dot(p,vec2(3.31,6.42))+TIME*2.16;
			float b=dot(p,vec2(-6.3,4.21))-TIME*1.41;
			vec2 drift=vec2(sin(a)+.7*sin(2.07*b),cos(b)+.65*cos(2.3*a));
			vec3 rim=texture(stone,UV+drift*vec2(.00047,.00083)).rgb;
			float glint=smoothstep(1.71,1.99,sin(a+cos(b*1.37))+sin(2.85*b+.3*sin(a)));
			ink=mix(ink,rim*(1.+.038*cos(a)*sin(b))+vec3(.36,.5,.51)*glint,water*.88);
		}
	}
	vec2 q=(world.xz-vec2(0.,origin_z))*history_scale+.5;
	float trail=texture(impressions,q).r;
	ink*=1.-trail*(winter?.237:.175);
	if(winter && moving){
		// Light leaking from the two small wall braziers.
		vec2 v=(vec2(abs(UV.x-.5),UV.y)-vec2(.0659,.299))*vec2(105.,59.);
		ink+=vec3(.39,.159,.035)*exp(-dot(v,v))*(.79+.175*sin(TIME*15.+UV.x*31.));
	}
	ALBEDO=ink*.52;
	EMISSION=ink*.48;
}
void light(){
	if(LIGHT_IS_DIRECTIONAL){
		DIFFUSE_LIGHT+=vec3(ATTENUATION);
	}else{
		DIFFUSE_LIGHT+=LIGHT_COLOR*ATTENUATION*.53;
	}
}
