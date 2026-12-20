shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx, diffuse_burley;
uniform sampler2D powder : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D powder_normal : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D crust : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D crust_normal : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D slate : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D slate_normal : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cracks : repeat_enable, filter_linear_mipmap_anisotropic;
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
	vec4 rime=texture(crust,rock_uv*.73,-.35);
	vec4 detail=texture(powder,snow_uv,-.21);
	vec4 rough=texture(slate,broken,-.32);
	vec4 strata=texture(slate,rock_uv+rough.ar*.063,-.27);
	float drift=texture(crust,u*.062+vec2(.47,.19)).a;
	float cave=clamp(UV2.x,.21,1.);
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
	float mask=exposure+.104*land+.68*(frost-.54)+.24*(rough.a-.44)+.17*(variation-.5);
	float cover=smoothstep(.42,.699,mask);
	if(kind>.5){
		cover*=smoothstep(.42,.85,UV.x);
	}
	float gouge=texture(slate,vec2(.68*pos.x+.46*pos.z,.103*pos.y)+rough.rg*.053).a;
	float firn=1.-smoothstep(-.1,1.,pos.y);
	float glacier=clamp(block+cut+firn*smoothstep(.43,.68,.67*gouge+.33*detail.a)*smoothstep(.1,1.3,bank)+step(.4,pos.y)*.5*smoothstep(.48,.71,ridges)*land,0.,1.);
	float wet=smoothstep(-.85,.61,bank+.81*(frost-.5)+.43*(detail.a-.56));
	float granular=frost*.45+.22*ridges+.18*detail.a+.15*rime.a;
	float blown=smoothstep(.484,.612,granular+(variation-.5)*.093+.18*wet);
	// A frozen stream exposed by scouring. Two separate planes of fractures
	// sit under the surface, interrupted where wind has blown in new snow.
	float clear_ice=piste*(1.-blown);
	cover=mix(cover,1.-clear_ice,piste);
	float mineral=clamp(1.+(rough.r-.33)*1.9+(strata.r-.33)*2.1+(strata.a-.49)*.67,.39,1.64);
	float vein=1.-smoothstep(.009,.042,abs(strata.a+.32*rough.a-.62));
	vec3 rock=mix(vec3(.209,.234,.261),vec3(.42,.398,.374),variation)*mineral;
	float bed=sin(dot(pos,vec3(.78,14.1,1.95))+.86*rough.a+1.99*drift+2.3*strata.a);
	rock*=.997+.24*vein+.062*bed;
	rock*=mix(.78,1.058,smoothstep(-.92,-.50,bed+variation*.42));
	rock*=mix(.64,1.04,smoothstep(.24,.56,.37*rough.a+.63*strata.a));
	vec3 white=vec3(.733,.756,.786)*(.89+.21*(detail.a-.48)+.17*(rime.a-.49)+.36*(detail.g-.79));
	vec2 frost_uv=pos.xz*.12+vec2(.17*sin(pos.z*.372),.08*cos(.46*pos.x+.35*pos.z));
	float shallow=texture(cracks,frost_uv,-.1).r;
	float deep=texture(cracks,mat2(vec2(.67,.68),vec2(-.68,.67))*frost_uv+vec2(.44,.61),.38).r;
	float fissure=texture(cracks,uv*vec2(.217,.152)+vec2(.07,.42),-.27).r;
	float ribbons=.5+.5*sin(dot(pos,vec3(.49,5.,.41))+.68*rough.a+4.1*drift+2.3*strata.a);
	float sediment=pow(ribbons,8.);
	float energy=clamp((.57*rime.a+.23*detail.a+.2*variation-.28)*2.24,.0,1.);
	vec3 blue=mix(vec3(.047,.225,.308),vec3(.328,.668,.768),energy);
	blue+=vec3(.19,.21,.22)*(sediment*.14+fissure*.96+crystal*.72);
	blue*=mix(.46,1.,smoothstep(.0,1.,.09+UV.x+.21*rime.a)+.27*crystal);
	vec3 polish=mix(vec3(.096,.207,.254),vec3(.43,.588,.66),smoothstep(.20,.569,granular));
	polish*=.92+.21*(strata.a-.41)+.38*(rime.a-.44);
	polish+=vec3(.63,.729,.773)*(shallow+.39*deep);
	blue=mix(blue,vec3(.367,.615,.70),smoothstep(.38,.81,gouge)*.54);
	blue*=.68+.81*gouge;
	vec3 beneath=mix(rock,blue,glacier);
	beneath=mix(beneath,polish,piste);
	vec3 base=mix(beneath,white,cover);
	float ice=max(clear_ice,glacier*(1.-cover));
	vec2 ridge_n=texture(slate_normal,rock_uv,-.3).xy-.5;
	vec2 frozen=texture(crust_normal,rock_uv*.73,-.32).xy-.5;
	vec2 dust=texture(powder_normal,snow_uv,-.36).xy-.5;
	vec2 slope=mix(ridge_n*1.75+frozen*.56,dust*.92+frozen*.63,cover);
	if(high){
		vec2 grain=texture(slate_normal,broken,-.27).xy-.5;
		slope+=grain*mix(.91,.12,cover);
		slope+=.39*cover*(texture(powder_normal,wind*2.28,-.39).rg-.5);
	}
	slope=mix(slope,(frozen+ridge_n)*.47,ice);
	vec3 bump=up?vec3(slope.x,0.,slope.y):(ab.x>ab.z?vec3(0.,slope.y,slope.x):vec3(slope,0.));
	vec3 nn=normalize(n+bump-dot(n,bump)*n);
	NORMAL=normalize(mat3(VIEW_MATRIX)*nn);
	vec2 trackUV=pos.xz*(24./1024.)+.5;
	float print=texture(impressions,trackUV).r*piste;
	base*=1.-print*.43;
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
	light+=vec3(.032,.126,.157)*ice*(.46+.45*exposure+sheen);
	light+=vec3(.17,.32,.405)*sheen*glacier+.05*iron*max(0.,nn.y);
	float gorge=1.-smoothstep(-7.3,-.21,pos.y);
	light+=vec3(.135,.183,.21)*gorge+vec3(.038,.06,.072)*cut;
	light+=vec3(.034,.072,.096)*(1.-cover)*glacier;
	light+=vec3(.098,.124,.15)*smoothstep(3.,9.,pos.y);
	ALBEDO=base*cave;
	EMISSION=light*cave+vec3(.12,.196,.259)*cut*(1.-cave);
	EMISSION+=vec3(.108,.171,.202)*gorge*mix(.47,1.,gouge);
	SPECULAR=.066+.37*ice;
	ROUGHNESS=mix(.79,.27+.19*(1.-rime.a),ice);
}

