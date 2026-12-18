shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled, fog_disabled;

uniform sampler2D alps:source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D powder:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D grain:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D impressions:hint_default_black,filter_linear,repeat_disable;
uniform vec3 mean_snow;
uniform bool high;
uniform bool windy;
varying vec3 world;

void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	vec2 p=world.xz;
	vec2 uv=UV;
	// Continue the outer scree at ultra-wide aspect ratios, outside the survey.
	float apron=max(max(-uv.x,uv.x-1.),max(-uv.y,uv.y-1.));
	uv=1.-abs(fract(uv*.5)*2.-1.);
	vec2 hill=vec2(.69,.065)+uv.yx*vec2(.21,.44);
	uv=mix(uv,hill,smoothstep(.0,.021,apron));
	vec3 ink=texture(alps,uv).rgb;
	vec2 st=p*.162+vec2(.32,.41);
	vec4 drift=texture(powder,st);
	vec2 n=texture(grain,st).rg-.5;
	float ice=1.-smoothstep(-.37,.64,UV2.x+n.x*.47+(drift.a-.5)*.36);
	vec3 detail=clamp(drift.rgb/max(mean_snow,vec3(.03)),vec3(.50),vec3(1.48));
	// Cold hard ice in the trough and a rim of windblown fresh snow.
	vec3 bowl=mix(ink,vec3(.23,.385,.499),.18+drift.a*.145);
	bowl+=vec3(.037,.049,.058)*(smoothstep(.54,.97,drift.a)+.22);
	float bank=1.-smoothstep(.0,.51,abs(UV2.x+.06+n.y*.28));
	ink=mix(ink,bowl,ice);
	ink=mix(ink,vec3(.85,.91,.97),bank*(.044+.164*drift.a));
	ink*=mix(vec3(1.),detail,.36+.48*ice);
	if(high){
		vec2 micro=texture(grain,mat2(vec2(.74,.67),vec2(-.67,.74))*p*.58).rg-.5;
		ink*=1.+dot(n,vec2(-.26,.19))+dot(micro,vec2(-.235,.155));
		if(windy){
			vec2 wind=vec2(p.x-p.y*.54,p.y+p.x*.17);
			float dust=texture(powder,wind*vec2(.038,.19)-vec2(TIME*.084,.0)).a;
			float fine=texture(powder,wind*vec2(.13,.82)-vec2(TIME*.44,.0)).a;
			ink=mix(ink,vec3(.89,.95,1.),smoothstep(.55,.91,dust*.62+fine*.38)*.22);
			float shine=dot(n+micro*.32,vec2(-.86,.51));
			ink+=vec3(.49,.66,.80)*ice*smoothstep(.235,.37,shine+.037*sin(p.x*1.4+TIME*1.06));
		}
	}
	vec2 q=p*(24./1024.)+.5;
	float track=texture(impressions,q).r;
	ink*=1.-.38*track;
	ALBEDO=ink*.58;
	EMISSION=ink*.42;
}
void light(){
	if(LIGHT_IS_DIRECTIONAL) DIFFUSE_LIGHT+=vec3(ATTENUATION);
	else DIFFUSE_LIGHT+=LIGHT_COLOR*ATTENUATION*.55;
}

