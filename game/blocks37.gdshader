shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D aggregate : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : filter_linear_mipmap, repeat_enable;
varying vec3 pos;
varying vec3 axis;
void vertex(){
	pos=VERTEX;
	axis=NORMAL;
}
float hash(vec2 p){
	vec3 v=fract(vec3(p.xyx)*vec3(.1031,.103,.0973));
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float noise1d(vec2 p){
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+vec2(1.)),f.x),f.y);
}
void fragment(){
	if (!FRONT_FACING) NORMAL=-NORMAL;
	float k=floor(UV.x+.5);
	vec3 a=abs(axis);
	vec2 p=(a.y>.68)?pos.xz:vec2((a.x>a.z)?pos.z:pos.x,pos.y);
	vec3 col=COLOR.rgb;
	vec2 uv=p*.326;
	float grit=texture(aggregate,uv).r;
	vec2 bumps=texture(relief,uv).rg-.5;
	float f=noise1d(p*1.93)*.5+noise1d(p*7.36)*.27+.23*grit;
	float stain=noise1d(p*vec2(3.1,.44)+14.*grit*.018);
	float rough=.84;
	float spec=.24;
	float irregular=.28;
	vec3 light=vec3(0.);
	if (k<.5 || k==4.){
		float footing=1.-smoothstep(.01,1.02,pos.y+f*.42);
		float leaking=smoothstep(.51,.95,stain*.72+f*.28);
		float salt=smoothstep(.65,.84,grit*.27+f*.73);
		col*=clamp(.56+grit*.73+f*.29,.46,1.26);
		col*=1.-.32*leaking-.28*footing;
		col=mix(col,vec3(.41,.36,.31),salt*.45);
		if(k==4.){
			float line=fract(pos.y*12.);
			col*=.64+.43*smoothstep(.08,.41,line);
			rough=.5;
		}
	}else if(k<4. || k==9.){
		irregular=.025;
		rough=.2;
		spec=.52;
		float city=hash(vec2(floor(p.x*1.22),0.));
		float horizon=smoothstep(.22,.26,p.y*.41+city-.7);
		float sky=.15+.33*city+horizon*.5;
		if(k==2.){
			float curtain=smoothstep(-.78,.36,sin(26.*p.x));
			light=col*(.51+.31*curtain+.28*grit);
			col*=.72;
		}else if(k==3.){
			col*=.52+.37*f;
			rough=.76;
		}else{
			col*=.51+.65*sky+.31*grit;
			light=vec3(.045,.065,.079)*sky;
			if(k==9.){
				vec2 delta=pos.xy-vec2(-.29,1.22);
				float radius=length(delta);
				float crack=abs(sin(atan(delta.y,delta.x)*6.+grit*.8));
				col+=.28*(1.-smoothstep(.014,.042,crack*radius))*(1.-smoothstep(.03,.24,radius));
			}
		}
	}else if(k<9.){
		if(abs(pos.x)>.67 && length(vec2(abs(pos.z)-1.33,pos.y-.34))<.357)discard;
		rough=.39;
		irregular=.093;
		spec=.41;
		if(k==6. && abs(pos.x)>.8 && abs(pos.z)<1.89 && abs(pos.y-.595)<.107) col=vec3(.085,.24,.45);
		if(k==7. && abs(pos.x)>.8 && abs(pos.y-.618)<.091 && mod(floor(pos.z*11.)+floor((pos.y-.618)*11.),2.)>.5)col*=.16;
		float wear=smoothstep(.52,.76,stain*.26+grit*.28+f*.46);
		float rust=smoothstep(.54,.74,noise1d(p*2.7)+.65*grit-.36);
		col=mix(col,vec3(.29,.185,.118),wear*rust);
		col*=.69+.37*grit+.17*f;
		col*=.61+.39*smoothstep(.18,.73,pos.y);
		if(k==5.){
			float charred=smoothstep(.12,.74,f*.59+stain*.36+grit*.23+.08*pos.z);
			col=mix(vec3(.46,.259,.135),vec3(.075,.069,.065),charred);
			col*=.42+grit*.95;
			rough=.91;
			irregular=.32;
		}
	}else{
		light=col*.48;
		rough=.24;
	}
	NORMAL=normalize(NORMAL+vec3(bumps,0.)*irregular);
	ALBEDO=OUTPUT_IS_SRGB?col:pow(max(col,vec3(0.)),vec3(2.2));
	EMISSION=OUTPUT_IS_SRGB?light:pow(max(light,vec3(0.)),vec3(2.2));
	ROUGHNESS=rough;
	SPECULAR=spec;
}
