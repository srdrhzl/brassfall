shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx, diffuse_burley;
uniform sampler2D powder : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D powder_normal : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D crust : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D crust_normal : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D slate : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D slate_normal : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cracks : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D lake : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sastrugi : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D horizon : repeat_disable, filter_linear_mipmap;
uniform vec2 track_origin;
uniform sampler2D impressions: hint_default_black, repeat_disable, filter_linear;
uniform bool high = true;
uniform vec2 lights[5];
varying vec3 pos;
varying vec3 face;

void vertex(){
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	face=MODEL_NORMAL_MATRIX*NORMAL;
}
void fragment(){
	vec3 n=normalize(face);
	vec3 ab=abs(n);
	bool up=ab.y>max(ab.x,ab.z);
	vec2 uv=up?pos.xz:(ab.x>ab.z?pos.zy:pos.xy);
	vec2 rock_uv=uv*vec2(.251,.31)+vec2(.08,.095)*pos.y;
	vec2 u=pos.xz+pos.y*vec2(.36,.51);
	vec2 snow_uv=mat2(vec2(.19,.071),vec2(-.071,.19))*u;
	vec2 broken=mat2(vec2(.57,.51),vec2(-.51,.57))*uv;
	// Orient downwind, independent of rock and ice strata.
	mat2 turn=mat2(vec2(.907,.421),vec2(-.421,.907));
	vec4 flutes=texture(sastrugi,turn*u*.139,-.25);
	vec4 veil=texture(sastrugi,u*.060+vec2(.461,.055),-.22);
	vec4 bedrock=texture(sastrugi,(uv+vec2(.13,.031)*pos.y)*vec2(.259,.264),-.23);
	vec4 rime=texture(crust,rock_uv*.73,-.35);
	vec4 detail=texture(powder,snow_uv,-.21);
	vec4 rough=texture(slate,broken,-.32);
	vec4 strata=texture(slate,rock_uv+rough.ar*.063,-.27);
	float drift=texture(crust,u*.062+vec2(.47,.19)).a;
	float cave=clamp(UV2.x,.21,1.);
	// Same projection as the gameplay camera, 2.08 cm per texel.
	vec2 screen_plane=vec2(pos.x+48.,.8*pos.z-.6*pos.y+50.)*.01;
	float ao=texture(horizon,screen_plane,-.1).r;
	cave*=1.-.553*ao;
	float variation=clamp(UV2.y,0.,1.);
	float exposure=clamp(n.y,0.,1.);
	float kind=UV.y;
	float land=1.-step(.5,kind);
	float bank=mix(2.,UV.x,land);
	float piste=(1.-smoothstep(.0,1.37,bank))*land;
	float block=step(1.5,kind);
	float crystal=step(2.5,kind);
	float cut=smoothstep(-.02,2.15,-pos.y);
	vec2 t=pos.xz+vec2(.47,.23)*pos.y;
	vec2 wind=vec2(.102*t.x+.078*t.y,.30*t.y-.141*t.x+.112*rime.a);
	float patches=texture(powder,wind,-.3).a;
	float ridges=texture(slate,u*.092+vec2(.19,.61)).a;
	float frost=.29*rime.a+.21*detail.a+.32*drift+.18*patches;
	float mask=exposure+.104*land+.55*(frost-.54)+.266*(rough.a-.44)+.295*(flutes.a-.5)+.17*(variation-.5);
	float cover=smoothstep(.42,.699,mask);
	if(kind>.5){
		cover*=smoothstep(.42,.85,UV.x);
	}
	float gouge=texture(slate,vec2(.68*pos.x+.46*pos.z,.103*pos.y)+rough.rg*.053).a;
	float firn=1.-smoothstep(-.1,1.,pos.y);
	float glacier=clamp(block+cut+firn*smoothstep(.43,.68,.67*gouge+.33*detail.a)*smoothstep(.1,1.3,bank)+step(.4,pos.y)*.5*smoothstep(.48,.71,ridges)*land,0.,1.);
	float wet=smoothstep(-.85,.61,bank+.81*(frost-.5)+.43*(detail.a-.56));
	// Wind has swept loose snow out of the windward reach of the stream.
	float granular=frost*.34+.13*ridges+.10*detail.a+.09*rime.a+.22*veil.a+.12*flutes.a;
	float snowline=granular+(variation-.5)*.074+.218*wet-.136*(1.-smoothstep(.42,2.16,length(pos.xz*vec2(.68,1.05))));
	float leeward = texture(sastrugi,turn*u*.018+vec2(.12,.61)).a;
	snowline+=.168*(leeward-.49)+.071*(ridges-.50);
	// Long gusts scour the broad sheets and pile snow in sheltered streaks.
	vec2 flow=turn*u;
	float plume_field=texture(sastrugi,flow*vec2(.009,.027)+vec2(.33,.72)+.035*veil.aa).a;
	float shelter=smoothstep(.316,.72,.61*plume_field+.39*leeward);
	float stretch=sin(.34*flow.y+.054*flow.x+.63*sin(.24*flow.x)+1.27*leeward);
	float fetch=(shelter-.46)*.228+stretch*.041;
	snowline+=fetch;
	float blown=smoothstep(.515,.621,snowline);
	float clear_ice=piste*(1.-blown);
	cover=mix(cover,1.-clear_ice,piste);
	float mineral=clamp(1.+(rough.r-.33)*2.3+(strata.r-.33)*1.91+(strata.a-.49)*.58,.36,1.64);
	vec3 rock=mix(vec3(.156,.185,.222),vec3(.444,.398,.36),variation)*mineral;
	float mica=bedrock.b;
	float shelf=texture(sastrugi,(uv+vec2(0.,.31*pos.x-.113*pos.z))*vec2(.071,.112)).b;
	rock*=mix(.63,1.22,smoothstep(.21,.66,.37*rough.a+.63*strata.a));
	rock*=clamp(.97+(mica-.5)*1.35+(shelf-.5)*.98,.43,1.53);
	rock+=vec3(.17,.169,.15)*smoothstep(.68,.95,mica);
	// Wind-packed tops, blue hollows and hard refrozen powder.
	float sugar=.85+.20*(detail.a-.48)+.21*(rime.a-.49)+.26*(detail.g-.79)+.20*flutes.a-.10;
	vec3 white=vec3(.722,.754,.787)*sugar;
	white+=vec3(.077,.044,.014)*(veil.a-.49);
	vec2 fissureUV=uv*vec2(.141,.126)+vec2(.07,.42)+.027*flutes.aa;
	float fissure=texture(cracks,fissureUV,-.23).r;
	float column=texture(sastrugi,vec2(.27*pos.x+.193*pos.z,.053*pos.y)+.028*rough.ra).a;
	float energy=clamp((.31*rime.a+.14*detail.a+.19*variation+.36*column-.28)*2.37,.0,1.);
	vec3 blue=mix(vec3(.022,.122,.191),vec3(.363,.685,.721),energy);
	blue+=vec3(.48,.48,.44)*(fissure*.67+crystal*.485+smoothstep(.59,.94,mica)*.48);
	blue*=mix(.42,1.,smoothstep(.0,1.,.09+UV.x+.21*rime.a)+.27*crystal);
	blue=mix(blue,vec3(.44,.69,.749),smoothstep(.38,.81,gouge)*.42);
	blue*=.59+.71*gouge+.29*column;
	// A buried pressure plane, a layer of air bubbles, and a broken upper crust.
	// The two sides of a fault have opposite values and a soft blue cast at depth.
	vec2 waviness=.005*flutes.aa+.011*vec2(drift,veil.a)+.007*sin(u*.44);
	vec2 sheet=pos.xz*.0625+waviness+.049*sin(vec2(.19,.24)*flow)+.061*vec2(plume_field,leeward);
	vec2 trap=texture(lake,sheet,-.21).rg;
	vec2 low=texture(lake,turn*sheet*.824+vec2(.474,.632),.38).rg;
	float edge=texture(lake,sheet+vec2(-.0017,.0024),.48).r;
	float haze=smoothstep(.292,.589,granular+.074*(flutes.b-.48)+.63*fetch);
	vec3 polish=mix(vec3(.025,.109,.149),vec3(.35,.528,.582),haze);
	polish+=vec3(.032,.071,.062)*(veil.a-.42);
	polish*=.95+.23*(strata.a-.41)+.34*(rime.a-.44);
	polish*=1.-.67*edge;
	float plume=smoothstep(.473,.567,snowline)+.16*smoothstep(.52,.69,flutes.a);
	polish+=vec3(.088,.086,.087)*plume;
	polish+=vec3(.209,.493,.535)*(.66*low.r+.34*low.g);
	polish+=vec3(.727,.796,.815)*(1.045*trap.r+.62*trap.g);
	vec3 beneath=mix(rock,blue,glacier);
	beneath=mix(beneath,polish,piste);
	vec3 base=mix(beneath,white,cover);
	float ice=max(clear_ice,glacier*(1.-cover));
	vec2 ridge_n=texture(slate_normal,rock_uv,-.3).xy-.5;
	vec2 frozen=texture(crust_normal,rock_uv*.73,-.32).xy-.5;
	vec2 dust=texture(powder_normal,snow_uv,-.36).xy-.5;
	vec2 stone=ridge_n*1.69+frozen*.62+(bedrock.rg-.5)*.58;
	vec2 soft=dust*.97+frozen*.64+transpose(turn)*(flutes.rg-.5)*1.15+(veil.rg-.5)*.68;
	if(high){
		stone+=(texture(slate_normal,broken,-.26).xy-.5)*1.07;
		soft+=.49*(texture(powder_normal,wind*2.28,-.29).rg-.5);
	}
	vec2 slope=mix(stone,soft,cover);
	slope=mix(slope,(frozen+ridge_n)*.56+(bedrock.rg-.5)*.47,glacier*(1.-cover));
	slope=mix(slope,(frozen+ridge_n)*.137+(flutes.rg-.5)*.107+vec2(.085,-.13)*(edge-trap.r),clear_ice);
	vec2 trackUV=(pos.xz-track_origin)*(24./1024.)+.5;
	float mark=texture(impressions,trackUV).r*piste;
	if(high && piste>.05){
		float left=texture(impressions,trackUV-vec2(.001,0.)).r*piste;
		float back=texture(impressions,trackUV-vec2(0.,.001)).r*piste;
		float lip=max(0.,max(left,back)-mark);
		slope+=vec2(mark-left,mark-back)*.56*cover;
		base+=vec3(.23,.23,.21)*lip*cover;
	}
	base*=1.-mark*.456*cover;
	base+=vec3(.22,.21,.19)*mark*clear_ice;
	vec3 bump=up?vec3(slope.x,0.,slope.y):(ab.x>ab.z?vec3(0.,slope.y,slope.x):vec3(slope,0.));
	vec3 nn=normalize(n+bump-dot(n,bump)*n);
	NORMAL=normalize(mat3(VIEW_MATRIX)*nn);
	float glow=0.;
	for(int i=0;i<5;i++){
		vec2 s=pos.xz-lights[i];
		float sq=dot(s,s);
		if(sq<5.){
			glow+=exp(-sq*1.52)*max(0.,1.-abs(pos.y)*.45);
			base*=1.-.48*exp(-sq*7.);
		}
	}
	vec3 light=glow*vec3(.468,.187,.035);
	float iron=1.-max(ice,cover);
	float sheen=pow(1.-clamp(dot(nn,INV_VIEW_MATRIX[2].xyz),0.,1.),3.);
	light+=vec3(.008,.094,.102)*ice*(.46+.45*exposure+sheen);
	light+=vec3(.17,.32,.405)*sheen*glacier+.05*iron*max(0.,nn.y);
	float gorge=1.-smoothstep(-7.3,-.21,pos.y);
	light+=vec3(.135,.183,.21)*gorge+vec3(.038,.06,.072)*cut;
	light+=vec3(.034,.072,.096)*(1.-cover)*glacier;
	light+=vec3(.098,.124,.15)*smoothstep(3.,9.,pos.y);
	ALBEDO=base*cave;
	EMISSION=light*cave+vec3(.12,.196,.259)*cut*(1.-cave);
	EMISSION+=vec3(.108,.171,.202)*gorge*mix(.47,1.,gouge);
	// Refract shallow light in the hairlines, leaving a small number of glints.
	EMISSION+=vec3(.035,.122,.139)*clear_ice*(trap.r+low.r*.89+trap.g*.92);
	float sunlight=smoothstep(.3,.83,dot(nn,vec3(-.65,.69,-.30)));
	float glitter=smoothstep(.79,.96,flutes.r)*smoothstep(.64,.91,flutes.g);
	EMISSION+=vec3(.41,.37,.283)*glitter*sunlight*cover;
	SPECULAR=.098+.37*ice;
	ROUGHNESS=mix(.79,.217+.27*(1.-rime.a)+.18*mark,ice);
}

