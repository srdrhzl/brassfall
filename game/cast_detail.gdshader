shader_type spatial;
uniform sampler2D base_map : source_color,filter_linear_mipmap_anisotropic;
uniform sampler2D relief_map : filter_linear_mipmap_anisotropic;
uniform sampler2D orm : filter_linear_mipmap_anisotropic;
uniform int style;
uniform float variation;
varying vec3 rest;
void vertex(){
	rest=vec3(UV2,COLOR.a-.58);
	// Skinning is local to the 1.82 m wardrobe mesh. The actor's size and
	// position are applied later. Keep a corrupt sample within the outfit.
	float radius2=dot(VERTEX,VERTEX);
	if(isnan(radius2) || isinf(radius2) || radius2>16.0){
		VERTEX=dot(rest,rest)<=4.0 ? rest : vec3(0.0);
	}
}
float hash(vec2 p){
	vec3 v=fract(p.xyx*vec3(.1031,.11369,.13787));
	v+=dot(v,v.yzx+19.19);
	return fract((v.x+v.y)*v.z);
}
float noise(vec2 p){
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
float band(float x,float a,float b,float feather){
	return smoothstep(a-feather,a,x)*(1.-smoothstep(b,b+feather,x));
}
void fragment(){
	vec3 raw=texture(base_map,UV,-.58).rgb;
	vec3 nm=texture(relief_map,UV,-.38).rgb;
	vec3 masks=texture(orm,UV).rgb;
	float y=rest.y;
	float x=abs(rest.x);
	vec2 p=rest.xy+rest.z*vec2(.61,-.37)+variation*11.;
	float mottled=noise(11.*p)*.43+noise(p*32.)*.33+noise(p*91.)*.24;
	float flecks=noise(p*185.);
	float level=dot(raw,vec3(.26,.59,.15));
	float skin=0.;
	
	float damp=0.;
	float trim=0.;
	vec3 color=raw;
	float skinH=smoothstep(1.515,1.59,y);
	float mud=(1.-smoothstep(.085,.46,y+.37*(mottled-.5)))*smoothstep(.29,.67,mottled);
	float rim=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	vec3 glint=vec3(0.);
	if(style==3){
		skin=skinH*(1.-smoothstep(1.677,1.695,y)) * smoothstep(-.155,-.09,rest.z);
		float jacket=band(y,.925,1.514,.022)*smoothstep(-.31,-.24,rest.z)*smoothstep(.014,.16,raw.r-raw.b);
		color=mix(color,raw*vec3(1.24,.82,.53),jacket);
		float sleeve=band(x,.177,.334,.011)*jacket;
		float stripe=band(y,1.265,1.301,.004)+band(y,1.313,1.321,.003);
		trim=sleeve*stripe;
		color=mix(color,vec3(.83,.67,.38)*(.49+level),trim*.88);
		float pack=1.-smoothstep(-.354,-.29,rest.z);
		color=mix(color,raw*vec3(.49,.65,.69),pack);
		float web=pack*band(x,.088,.117,.004);
		color=mix(color,vec3(.018,.022,.021)+raw*.104,web);
		float thread=band(abs(x-.103),.010,.012,.001)*web*step(.52,fract(y*89.));
		color+=vec3(.21,.16,.098)*thread;
		float pants=1.-smoothstep(.89,.95,y);
		color=mix(color,raw*vec3(.63,.78,.9),pants);
		float pad=band(y,.422,.60,.035)*smoothstep(-.12,-.071,rest.z)*pants;
		color=mix(color,raw*.32+vec3(.014,.016,.015),pad*.83);
		float jaw=skin*(1.-smoothstep(1.58,1.638,y+.014*(flecks-.5)));
		color=mix(color,raw*vec3(.42,.45,.47),jaw*.86);
		color*=mix(vec3(1.),vec3(1.16,.93,.84),skin);
		float cap=smoothstep(1.68,1.7,y);
		color*=mix(vec3(1.),vec3(.66,.82,1.04),cap);
		glint=vec3(.27,.18,.10)*rim*(.23+.77*skin);
	}else{
		float arm=smoothstep(.19,.279,x)*band(y,.736,style==1?1.47:1.19,.05);
		skin=max(skinH,arm);
		if(style==2)skin=max(skin,band(y,.94,1.21,.016)*(1.-smoothstep(.089,.123,x))*smoothstep(-.02,.055,rest.z));
		float top=band(y,.94,1.52,.056)*(1.-skin);
		vec3 dye=style==0?vec3(.28,.85,.88):(style==1?vec3(1.09,.76,.46):vec3(.72,.39,.32));
		if(variation>.5)dye=mix(dye,vec3(.45,.66,.89),.66);
		else if(variation>.24)dye=mix(dye,vec3(.68,.67,.42),.33);
		color=mix(color,raw*dye*1.24,top*.89);
		color*=mix(vec3(.57,.66,.78),vec3(1.),smoothstep(.86,1.,y));
		float hue=smoothstep(.28,.71,mottled);
		vec3 pallor=mix(vec3(.63,.48,.55),vec3(.72,.90,.73),hue);
		color=mix(color,mix(raw,vec3(level),.39)*pallor,skin*.87);
		float veins=1.-smoothstep(.009,.041,abs(noise(p*24.+mottled*.63)-.48));
		color*=1.-skin*veins*.33*smoothstep(.43,.64,mottled);
		float trail=noise(p*vec2(129.,8.));
		float stain=smoothstep(.57,.72,mottled*.74+.26*trail+.12*band(y,1.29,1.56,.12));
		stain*=smoothstep(.8,1.38,y)*(.76+.24*flecks);
		color=mix(color,vec3(.112,.016,.011)*(.32+level),stain*.72);
		damp=stain*.72+skin*.16;
		float eyeY=style==0?1.662:(style==1?1.695:1.697);
		float front=smoothstep(style==0?-.006:(style==1?.095:-.095),style==0?.026:(style==1?.136:-.048),rest.z);
		vec2 eye=(vec2(x,y)-vec2(.036,eyeY))/vec2(.033,.022);
		float socket=front*(1.-smoothstep(.46,1.47,length(eye)));
		color*=1.-.49*socket;
		glint=vec3(.11,.16,.18)*rim*.62;
		glint+=vec3(.021,.023,.021)*skin+vec3(.008,.009,.011);
		color*=1.16;
	}
	color=mix(color,vec3(.097,.064,.036)*(.45+flecks),mud*.61);
	float fade=1.-smoothstep(.001,.005,length(fwidth(UV)));
	vec2 weave=sin(UV*vec2(3840.,3920.)+vec2(.7,1.2));
	float fiber=(1.-skin)*fade;
	color*=.89+.22*mottled+.085*fiber*weave.x*weave.y;
	ALBEDO=clamp(color*mix(.74,1.04,masks.r),vec3(.001),vec3(.97));
	NORMAL_MAP=vec3(clamp(nm.xy+.038*fiber*weave,vec2(.02),vec2(.98)),nm.z);
	NORMAL_MAP_DEPTH=mix(1.23,.91,skin);
	ROUGHNESS=clamp(.36+.59*masks.g-.12*skin-.32*damp-.14*trim,.29,.94);
	SPECULAR=.24+.11*skin+.19*damp;
	// Soft sky bounce on the upper silhouette, with a directional satin edge.
	vec3 wn=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	float sky=smoothstep(-.24,.71,wn.y);
	float edge_light=smoothstep(.05,.93,dot(wn,normalize(vec3(-.76,.51,-.48))));
	vec3 rim_light=vec3(1.,.79,.48)*(.11+.19*skin+.14*trim)*edge_light;
	glint+=rim*(rim_light+vec3(.055,.082,.106)*sky);
	glint+=vec3(.048,.062,.073)*sky*(.38+.62*masks.r)*(.32+.68*skin);
	EMISSION=glint+color*(.082+.065*skin);
	// Seam faces have their own UV island. Never interpolate another
	// garment's atlas across the gap when an elbow or hip bends.
	if (UV.x>2.) {
		vec3 fabric=vec3(.047,.056,.058);
		if(style==3){
			fabric=mix(vec3(.184,.192,.198),vec3(.49,.245,.110),smoothstep(.964,1.017,y));
		}else{
			fabric=mix(vec3(.17,.165,.15),vec3(.31,.205,.143),smoothstep(.89,1.07,y));
		}
		vec2 grain=vec2(rest.x+rest.z*.49,y+rest.x*.31);
		vec2 cloth=sin(grain*vec2(1670.,1520.));
		float stitch=1.-smoothstep(.001,.006,length(fwidth(grain)));
		float thread=cloth.x*cloth.y*stitch;
		ALBEDO=fabric*(.81+.34*mottled+.11*thread);
		NORMAL_MAP=vec3(.5,.5,1.);
		NORMAL_MAP_DEPTH=0.;
		ROUGHNESS=.85;
		SPECULAR=.18;
		EMISSION=fabric*(.227+.047*thread)+glint*.38;
	}
}
