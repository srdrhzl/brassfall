shader_type spatial;
// The body maps are neutral in all three characters. Masks follow bind-space
// landmarks passed through UV2 and COLOR so the outfit stays put in every pose.
uniform sampler2D base_map : source_color,filter_linear_mipmap_anisotropic;
uniform sampler2D relief_map : filter_linear_mipmap_anisotropic;
uniform sampler2D orm : filter_linear_mipmap_anisotropic;
uniform int style;
uniform int giant_fit = 0;
uniform float variation;
uniform bool ember37 = false;
instance uniform float scorch38 = 0.0;
varying vec3 rest;

void vertex(){
	rest=vec3(UV2,COLOR.a-.58);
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
	vec3 raw=texture(base_map,UV,-.47).rgb;
	vec3 nm=texture(relief_map,UV,-.33).rgb;
	vec3 masks=texture(orm,UV).rgb;
	float y=rest.y;
	float x=abs(rest.x);
	float level=dot(raw,vec3(.26,.59,.15));
	// Low-frequency fields remain legible in the overhead camera. Fade
	// close-range fibers and cracks before they can shimmer on the crowd.
	float scale=max(length(dFdx(rest)),length(dFdy(rest)));
	float near_detail=1.-smoothstep(.0018,.010,scale);
	vec2 p=rest.xy+rest.z*vec2(.54,-.37)+variation*7.8;
	float pools=noise(8.*p);
	float grain=noise(p*37.);
	float flecks=mix(.5,noise(p*133.),near_detail);
	float mottled=pools*.46+grain*.36+flecks*.18;
	float trail=noise(p*vec2(114.,8.)+pools*.4);
	float irregular=(grain-.5)*.036+(flecks-.5)*.016;
	float front=smoothstep(-.05,.048,rest.z+(style==0?.087:(style==1?-.019:.147)));
	float arm=0.;
	float collar=0.;
	float belly=0.;
	float inner=0.;
	float hem=0.;
	float top=0.;
	vec3 dye;
	vec3 pants;
	// Preserve exposed skin inside the blouse, vest, open shirt and torn knees.
	if(style==0){
		float neck=1.39+min(.139,x*1.38)+(1.-front)*.114;
		collar=smoothstep(neck-.024,neck+.01,y);
		arm=smoothstep(.202,.239,x)*(1.-smoothstep(1.125,1.184,y-.19*(x-.25)));
		hem=.986+.22*max(rest.x,0.)+.07*(1.-smoothstep(.0,.04,x))*front;
		dye=variation<.2?vec3(.38,.85,.87):(variation<.5?vec3(.76,.45,.43):vec3(.50,.65,.83));
		pants=variation<.5?vec3(.47,.54,.60):vec3(.53,.46,.38);
	}else if(style==1){
		float neck=1.39+min(.127,11.2*x*x)+(1.-front)*.088;
		collar=smoothstep(neck-.017,neck+.016,y);
		arm=smoothstep(.151,.188,x+.105*(y-1.34));
		hem=1.06+clamp(rest.x*1.04,-.075,.070)*front;
		dye=variation<.2?vec3(.85,.79,.65):(variation<.5?vec3(.52,.64,.65):vec3(.65,.70,.44));
		pants=variation<.2?vec3(.51,.57,.65):(variation<.5?vec3(.74,.38,.33):vec3(.55,.48,.37));
	}else{
		float neck=1.40+min(.132,x*1.47)+(1.-front)*.114;
		collar=smoothstep(neck-.016,neck+.013,y);
		arm=smoothstep(.267,.302,x)*(1.-smoothstep(1.17,1.225,y+.23*(x-.34)));
		float open=front*(1.-smoothstep(.081,.115,x+.075*(y-1.18)+.005*(grain-.5)));
		belly=open*band(y,.942,1.239,.019)*smoothstep(.009,.049,rest.z);
		inner=open*smoothstep(1.145,1.235,y);
		hem=.85+.12*open+.045*smoothstep(.14,.23,x);
		dye=variation<.2?vec3(.78,.39,.29):(variation<.5?vec3(.41,.52,.63):vec3(.55,.59,.43));
		pants=variation<.2?vec3(.48,.54,.60):vec3(.38,.39,.38);
	}
	arm*=smoothstep(.685,.775,y);
	float torn_knee=band(y,.522,.64,.023)*smoothstep(.02,.054,rest.z+(style==0?.017:(style==1?-.024:.083)));
	torn_knee*=smoothstep(.025,.06,raw.r-raw.g)*smoothstep(.047,.082,x);
	float hair=style==0?smoothstep(1.737,1.76,y+.007*grain-.24*rest.z)+(1.-front)*smoothstep(1.615,1.71,y):0.;
	hair=clamp(hair,0.,1.);
	float skin=max(max(arm,collar),max(belly,torn_knee))*(1.-hair);
	top=smoothstep(hem-.035,hem+.019,y+irregular)*(1.-skin)*(1.-hair);
	float boots=1.-smoothstep(.20,.255,y+irregular);
	if(giant_fit==1){
		dye=mix(vec3(.40,.39,.36),dye,.17);
		pants=vec3(.285,.39,.51);
	}
	dye=mix(dye,giant_fit==1?vec3(.64,.61,.55):vec3(.97,.93,.82),inner);
	vec3 textile=mix(vec3(level),raw,.19);
	vec3 cloth=textile*mix(mix(pants,vec3(.27,.243,.217),boots),dye,top);
	// Bleached seams and abraded edges pick up more light than recesses.
	float worn=clamp((masks.r-.65)*1.45+.33*grain,0.,1.);
	cloth=mix(cloth,vec3(level)*vec3(.91,.82,.70),worn*.17);
	vec3 pallor=mix(vec3(.72,.53,.56),vec3(.78,.86,.73),smoothstep(.25,.76,mottled));
	pallor*=mix(vec3(1.,1.,1.),vec3(.90,.98,1.11),variation);
	vec3 flesh=mix(vec3(level),raw,.26)*pallor;
	float veins=1.-smoothstep(.009,.047,abs(noise(p*20.+mottled*.63)-.47));
	flesh*=1.-veins*.33*smoothstep(.4,.65,mottled)*near_detail;
	vec3 color=mix(cloth,flesh,skin);
	color=mix(color,raw*vec3(.47,.43,.42),hair);
	// In the three original sculpts the mouth, nose and socket centers differ.
	// In particular the lean head faces slightly to the side at rest.
	float dx=style==0?-.001:(style==1?.021:.002);
	float eyeY=style==0?1.652:(style==1?1.683:1.682);
	float mouthY=style==0?1.575:(style==1?1.605:1.598);
	float face=front*smoothstep(1.525,1.576,y)*(1.-smoothstep(.055,.089,x));
	float sx=rest.x-dx;
	float ex=abs(sx)-(style==0?.027:.033);
	float ey=y-eyeY-.10*ex;
	vec2 eye=vec2(ex,ey)/vec2(.031,.020);
	float socket=face*(1.-smoothstep(.39,1.62,length(eye)+irregular*9.));
	float orbit=face*(1.-smoothstep(.61,1.95,length(eye)));
	color=mix(color,color*vec3(.57,.35,.39),orbit);
	color*=1.-socket*.47;
	float lid=face*(1.-smoothstep(.44,1.09,length(vec2(ex,ey)/vec2(.0108,.0051))));
	lid*=1.-smoothstep(.003,.013,scale);
	vec3 cornea=mix(vec3(.32,.29,.24),vec3(.73,.71,.61),smoothstep(.2,.72,grain));
	float iris=length(vec2(ex-.0014,ey+.0006));
	cornea*=.66+.34*smoothstep(.001,.0042,iris);
	cornea*=mix(.73,1.,smoothstep(-.001,.002,-ey));
	color=mix(color,cornea,lid*.90);
	float mouth=length(vec2(sx,y-mouthY+.10*abs(sx))/vec2(.030,style==0?.010:.018));
	float lips=face*(1.-smoothstep(.7,1.48,mouth+irregular*8.));
	color=mix(color,vec3(.16,.042,.038)*(.43+level),lips*.82);
	// Asymmetric impact, wicked collar, palm transfer and narrow runs beneath
	// the jaw have separate roughness responses for old and wet blood.
	float side=(variation<.2?1.:-1.)*(style==1?-1.:1.);
	vec2 impact=vec2(rest.x*side-(style==2?.18:.126),y-(variation<.5?1.408:1.288))/vec2(.131,.159);
	float shoulder=1.-smoothstep(.20,1.24,length(impact)+2.*(.48-mottled));
	float bib=front*(1.-smoothstep(.04,.154,x+irregular))*band(y,1.251,1.562,.12);
	float run=front*(1.-smoothstep(.009,.049,abs(sx+.017*side+(pools-.5)*.034)))*band(y,1.36,mouthY,.027);
	float palm=arm*(1.-smoothstep(.835,1.102,y+(.5-pools)*.21));
	float base=max(max(shoulder,.78*bib),max(run,.84*palm));
	float fluid=.48*mottled+.27*trail+.25*base;
	float soaked=smoothstep(.44,.67,fluid)*smoothstep(.03,.43,base);
	float split=shoulder*smoothstep(.61,.765,fluid);
	float damp=soaked*.57+split*.21+lips*.18;
	vec3 dried=vec3(.207,.055,.046)*(.43+level);
	vec3 fresh=vec3(.374,.022,.019)*(.41+level);
	color=mix(color,mix(dried,fresh,split),soaked*.88);
	float mud=(1.-smoothstep(.07,.41,y+.31*(mottled-.5)))*smoothstep(.35,.69,mottled);
	color=mix(color,vec3(.135,.092,.057)*(.49+flecks),mud*.68);
	float fiber=(1.-skin)*(1.-hair)*near_detail*(1.-smoothstep(.001,.005,length(fwidth(UV))));
	vec2 weave=sin(UV*vec2(3810.,3960.));
	color*=.906+.18*mottled+.087*fiber*weave.x*weave.y;
	ALBEDO=clamp(color*mix(.64,1.08,masks.r),vec3(.001),vec3(.96));
	NORMAL_MAP=vec3(clamp(nm.xy+.04*fiber*weave,vec2(.02),vec2(.98)),nm.z);
	NORMAL_MAP_DEPTH=mix(1.23,1.06,skin)+split*.26;
	ROUGHNESS=clamp(.38+.57*masks.g-.105*skin-.42*damp-.39*lid,.235,.95);
	SPECULAR=.235+.088*skin+.24*damp+.14*lid;
	float rim=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	vec3 wn=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	float sky=smoothstep(-.24,.71,wn.y);
	float edge=smoothstep(.05,.93,dot(wn,normalize(vec3(-.76,.51,-.48))));
	vec3 glint=rim*(vec3(.045,.073,.102)*sky+vec3(.173,.141,.11)*edge);
	glint+=vec3(.043,.058,.067)*sky*(.38+.62*masks.r)*(.35+.65*skin);
	EMISSION=glint+color*(.095+.042*skin)+vec3(.037,.035,.03)*lid;
	// Ember leapers. Fractures in bind space remain anchored as the spine bends.
	if(ember37) {
		vec2 ash=rest.xy+vec2(.48,-.29)*rest.z+variation;
		float graft=noise(ash*16.+vec2(.6,2.));
		float torn=noise(ash*42.+graft*.56);
		float carbon=noise(ash*102.+vec2(torn*.77));
		float yoke=length((rest.xy-vec2(-.071,1.449))*vec2(.92,1.24));
		float coat=1.-smoothstep(.105,.344,yoke+.077*(torn-.5)+.081*(graft-.5));
		float schism=abs(graft+.21*(torn-.5)+.087*(carbon-.5)-.51);
		float seams=1.-smoothstep(.009,.088,schism);
		float heat=seams*coat*clamp((.26+1.33*carbon)*(.8+.25*noise(ash*7.2)),.0,1.);
		heat+=.49*coat*(1.-smoothstep(.015,.069,abs(torn-.51)))*smoothstep(.34,.7,graft);
		float lower=band(y,.117,.938,.032)*(1.-smoothstep(.194,.273,x));
		float stripe=band(x,.209,.009,.012)*smoothstep(-.025,.081,rest.z);
		vec3 track=mix(vec3(.59,.073,.057),vec3(.67,.56,.45),stripe);
		ALBEDO=mix(ALBEDO,track*(level*.61+.136)*(.8+carbon*.31),lower*.91);
		ALBEDO=mix(ALBEDO,vec3(.073,.048,.045)*(.42+1.58*torn)*(.79+carbon*.36),coat*.87);
		ALBEDO+=vec3(.24,.049,.003)*heat;
		EMISSION=EMISSION*(1.-.57*coat)+vec3(1.,.241,.018)*heat*(1.12+.166*sin(TIME*2.86+graft*3.))+vec3(1.,.273,.043)*lid*.75;
		ROUGHNESS=mix(ROUGHNESS,.68+.14*torn,coat);
		NORMAL_MAP_DEPTH+=coat*.41;
	}
	// Cut faces of the waist and limb meshes use their own UV island.
	if(UV.x>2.) {
		vec3 fabric=mix(pants,dye,top)*.31;
		ALBEDO=mix(fabric,vec3(.16,.037,.033),skin)*(.8+.34*mottled);
		NORMAL_MAP=vec3(.5,.5,1.);
		NORMAL_MAP_DEPTH=0.;
		ROUGHNESS=.85;
		SPECULAR=.18;
		EMISSION=fabric*.17+glint*.33;
	}
	if(scorch38>0.) {
		// The incandescent boundary advances from the chest into the limbs.
		float phase=1.33*scorch38-.36*abs(y-1.1)-.62*mottled-.09;
		float burnt=smoothstep(-.19,.11,phase);
		float seam=1.-smoothstep(.012,.089,abs(phase));
		float fissures=burnt*(1.-smoothstep(.02,.064,abs(grain-.54)))*pools;
		// Preserve fabric, features and volume under uneven dry soot.
		float soot=burnt*(.36+.44*smoothstep(.15,.82,mottled));
		vec3 ash=ALBEDO*vec3(.40,.31,.28)+vec3(.025,.017,.013)*grain;
		ALBEDO=mix(ALBEDO,ash,soot);
		ROUGHNESS=mix(ROUGHNESS,.94,burnt);
		float hot=1.-smoothstep(.79,1.,scorch38);
		EMISSION=EMISSION*(1.-soot*.72)+vec3(1.,.145,.009)*(seam*1.32+fissures*1.45)*hot;
	}
}

