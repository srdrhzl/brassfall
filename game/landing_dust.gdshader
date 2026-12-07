shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
uniform float phase = 0.0;
float hash2(vec2 p){return fract(sin(dot(p,vec2(32.1,78.3)))*43758.5);}
float noise2(vec2 p){
	vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash2(i),hash2(i+vec2(1,0)),f.x),mix(hash2(i+vec2(0,1)),hash2(i+vec2(1)),f.x),f.y);
}
void fragment(){
	vec2 p=2.0*UV-1.0;
	float n=noise2(p*6.0)*0.65+noise2(p*15.0)*0.35;
	float radius=length(p)+(n-0.5)*0.20;
	float travel=0.12+0.65*(1.0-pow(1.0-phase,2.5));
	float dust=1.0-smoothstep(0.025,0.15+phase*0.15,abs(radius-travel));
	ALBEDO=mix(vec3(0.30,0.19,0.10),vec3(0.78,0.61,0.36),n);
	ALPHA=dust*(0.20+0.65*n)*(1.0-smoothstep(0.11,1.0,phase));
}
